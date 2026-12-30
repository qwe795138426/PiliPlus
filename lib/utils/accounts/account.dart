// ignore_for_file: non_constant_identifier_names

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/refresh.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/grpc_headers.dart';
import 'package:PiliPlus/utils/accounts/session_rotation.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart' show Options;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:hive_ce/hive.dart';

sealed class Account {
  Map<String, dynamic>? toJson() => null;

  Future<void>? onChange() => null;

  Set<AccountType> get type => const {};

  bool get activated => false;

  set activated(bool value) => throw UnimplementedError();

  String? get accessKey => throw UnimplementedError();

  DefaultCookieJar get cookieJar => throw UnimplementedError();

  String get csrf => throw UnimplementedError();

  Future<void> delete() => throw UnimplementedError();

  Map<String, String> get headers => throw UnimplementedError();

  Map<String, String> get grpcHeaders => throw UnimplementedError();

  bool get isLogin => throw UnimplementedError();

  int get mid => throw UnimplementedError();

  String? get refresh => throw UnimplementedError();

  set buvid(String value) => throw UnimplementedError();
  String get buvid => throw UnimplementedError();

  int? get _expiresIn => null;
  int? get expiresIn => _expiresIn;

  const Account();
}

@HiveType(typeId: 9)
class LoginAccount extends Account {
  @override
  final bool isLogin = true;
  @override
  @HiveField(0)
  final DefaultCookieJar cookieJar;
  String? _accessKey;
  @override
  @HiveField(1)
  String? get accessKey => _accessKey;
  String? _refresh;
  @override
  @HiveField(2)
  String? get refresh => _refresh;
  @override
  @HiveField(3)
  final Set<AccountType> type;

  late String _buvid = AnonymousAccount()._buvid;
  @override
  @HiveField(4)
  String get buvid => _buvid;
  @override
  set buvid(String value) {
    if (_buvid == value) return;
    _buvid = value;
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
    onChange();
  }

  @override
  @HiveField(5)
  int? _expiresIn;

  @override
  bool activated = false;

  @override
  late final int mid = int.parse(_midStr);

  @override
  late final Map<String, String> headers = {
    ...Constants.baseHeaders,
    'x-bili-mid': _midStr,
    'x-bili-aurora-eid': IdUtils.genAuroraEid(mid),
  };

  Map<String, String>? _grpcHeaders;
  @override
  Map<String, String> get grpcHeaders =>
      _grpcHeaders ??= GrpcHeaders.newHeaders(this);

  // Refresh and Set-Cookie both replace entries in this jar.
  @override
  String get csrf => _hasDelete
      ? ''
      : cookieJar
            .domainCookies['bilibili.com']!['/']!['bili_jct']!
            .cookie
            .value;

  bool _hasDelete = false;
  bool get isDeleted => _hasDelete;

  // Identity matters: account equality only compares numeric IDs.
  bool get ownsSession => !_hasDelete && identical(_box.get(_midStr), this);

  // Revoke before Hive yields (clear waits for its backend before dropping
  // the in-memory keys). A failed write can roll the old value back.
  static Future<void> retireDuring(
    Iterable<LoginAccount> accounts,
    Future<void> Function() write,
  ) async {
    final retired = accounts.where((a) => a.ownsSession).toList();
    for (final a in retired) {
      a._hasDelete = true;
    }
    try {
      await write();
    } catch (_) {
      for (final a in retired) {
        if (identical(a._box.get(a._midStr), a)) a._hasDelete = false;
      }
      rethrow;
    }
  }

  @override
  Future<void> delete() async {
    if (!ownsSession) return;
    _hasDelete = true;
    await Future.wait([cookieJar.deleteAll(), _box.delete(_midStr)]);
  }

  @override
  Future<void>? onChange() {
    if (_hasDelete) return null;
    final old = _box.get(_midStr);
    if (old == null || identical(old, this)) return _box.put(_midStr, this);
    // All three login paths save the new instance through onChange().
    type.addAll(old.type);
    return Accounts.replaceLogins({_midStr: this});
  }

  @override
  Map<String, dynamic> toJson() => {
    'cookies': cookieJar.toJson(),
    'accessKey': accessKey,
    'refresh': refresh,
    'buvid': buvid,
    'type': type.map((i) => i.index).toList(),
    'expires_in': ?expiresIn,
  };

  late final String _midStr = cookieJar
      .domainCookies['bilibili.com']!['/']!['DedeUserID']!
      .cookie
      .value;

  late final Box<LoginAccount> _box = Accounts.account;

  LoginAccount({
    required this.cookieJar,
    this._accessKey,
    this._refresh,
    Set<AccountType>? type,
    String? buvid,
    this._expiresIn,
  }) : type = type ?? {} {
    if (buvid != null) _buvid = buvid;
  }

  factory LoginAccount.fromJson(Map json) => LoginAccount(
    cookieJar: BiliCookieJar.fromJson(json['cookies']),
    accessKey: json['accessKey'],
    refresh: json['refresh'],
    type: (json['type'] as Iterable?)
        ?.map((i) => AccountType.values[i])
        .toSet(),
    buvid: json['buvid'],
    expiresIn: json['expires_in'],
  );

  static int get _nowInSeconds => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  Future<void>? _refreshing;

  Future<void> refreshTokenIfNeeded([_]) =>
      _refreshing ??= _refreshIfNeeded().whenComplete(() {
        _refreshing = null;
      });

  Future<void> _refreshIfNeeded() async {
    try {
      if (!ownsSession) return;
      var expiresIn = _expiresIn;
      if (expiresIn == null) {
        final oauthInfo = await RefreshHttp.oauthInfo(this);
        if (!ownsSession) return;
        if (oauthInfo case Success(:final response)) {
          _expiresIn = expiresIn =
              _nowInSeconds + (response['expires_in'] as int);
          await onChange();
        }
      }
      if (!ownsSession || expiresIn == null) return;

      final expiresInDays =
          (expiresIn - _nowInSeconds) / Duration.secondsPerDay;
      if (expiresInDays < 5) {
        final refreshToken = await RefreshHttp.refreshToken(this);
        if (!ownsSession) return;

        if (refreshToken case Success(:final response)) {
          final rotation = SessionRotation.parse(response, mid);
          if (rotation == null) return;
          final confirm = await RefreshHttp.confirmRefresh(
            this,
            session: rotation.cookies['SESSDATA']!.value,
          );
          if (ownsSession && confirm.isSuccess) {
            final now = _nowInSeconds;
            final domain = cookieJar.domainCookies['bilibili.com'] ??= {};
            final cookies = domain['/'] ??= {};
            rotation.cookies['b_nut'] = Cookie('b_nut', now.toString());
            for (final entry in rotation.cookies.entries) {
              cookies[entry.key] = SerializableCookie(
                entry.value..setBiliDomain(),
              );
            }
            _accessKey = rotation.access;
            _refresh = rotation.refresh;
            _expiresIn = now + rotation.lifetime;
            _grpcHeaders = null;

            await onChange();

            if (ownsSession && type.contains(AccountType.main)) {
              await LoginUtils.setWebCookie(this);
            }
          }
        }
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
  }

  @override
  int get hashCode => mid.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is LoginAccount && mid == other.mid);
}

class AnonymousAccount extends Account {
  @override
  final bool isLogin = false;
  @override
  final DefaultCookieJar cookieJar = DefaultCookieJar();
  @override
  final String? accessKey = null;
  @override
  final String? refresh = null;
  @override
  final Set<AccountType> type = {};
  @override
  final int mid = 0;
  @override
  final String csrf = '';
  @override
  final Map<String, String> headers = Constants.baseHeaders;

  @override
  late final Map<String, String> grpcHeaders = GrpcHeaders.newHeaders(this);

  @override
  bool activated = true;

  late String _buvid = Pref.buvid;
  @override
  String get buvid => _buvid;
  @override
  set buvid(String value) {
    if (_buvid == value) return;
    _buvid = value;
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
    GStorage.setting.put(SettingBoxKey.buvid, value);
  }

  @override
  Future<void> delete() {
    grpcHeaders['x-bili-fawkes-req-bin'] = GrpcHeaders.fawkes;
    return cookieJar.deleteAll().whenComplete(_getBuvid);
  }

  static final _instance = AnonymousAccount._();

  AnonymousAccount._() {
    _getBuvid();
  }

  Future<void> _getBuvid() async {
    try {
      final res = await Request().get(
        '/x/frontend/finger/spi',
        options: Options(extra: {'account': const NoAccount()}),
      );
      final resData = res.data;
      if (resData['code'] == 0) {
        final data = resData['data'];
        final String b3 = data['b_3'];
        final String b4 = data['b_4'];
        final bnut = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
        (cookieJar.domainCookies['bilibili.com'] ??= {
            '/': {},
          })['/']!
          ..['buvid3'] = SerializableCookie(
            Cookie('buvid3', b3)..setBiliDomain(),
          )
          ..['b_nut'] = SerializableCookie(
            Cookie('b_nut', bnut)..setBiliDomain(),
          )
          ..['buvid4'] = SerializableCookie(
            Cookie('buvid4', b4)..setBiliDomain(),
          );
      } else {
        throw resData;
      }
    } catch (_) {
      cookieJar.setBuvid3();
    }
  }

  factory AnonymousAccount() => _instance;

  @override
  int get hashCode => cookieJar.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnonymousAccount && cookieJar == other.cookieJar);
}

extension BiliCookie on Cookie {
  void setBiliDomain([String domain = '.bilibili.com']) {
    this.domain = domain;
    httpOnly = false;
    path = '/';
  }
}

extension BiliCookieJar on DefaultCookieJar {
  Map<String, String> toJson() {
    final cookies = domainCookies['bilibili.com']?['/'] ?? const {};
    return {for (final i in cookies.values) i.cookie.name: i.cookie.value};
  }

  List<Cookie> toList() =>
      domainCookies['bilibili.com']?['/']?.entries
          .map((i) => i.value.cookie)
          .toList() ??
      [];

  void setBuvid3() {
    (domainCookies['bilibili.com'] ??= {
      '/': {},
    })['/']!['buvid3'] ??= SerializableCookie(
      Cookie('buvid3', IdUtils.genBuvid3())..setBiliDomain(),
    );
  }

  static DefaultCookieJar fromJson(Map json) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in json.entries)
              i.key: SerializableCookie(
                Cookie(i.key, i.value)..setBiliDomain(),
              ),
          },
        };

  static DefaultCookieJar fromList(List cookies) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in cookies)
              i['name']!: SerializableCookie(
                Cookie(i['name']!, i['value']!)..setBiliDomain(),
              ),
          },
        };
}

final class NoAccount extends Account {
  const NoAccount();
}
