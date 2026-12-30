import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

// Only synthetic data reaches the production refresh client. No fallback.
class _RefreshAdapter implements dio.HttpClientAdapter {
  final calls = <String>[];
  final accounts = <Object?>[];
  bool confirm = true;
  bool wrongAccount = false;
  bool disconnect = false;
  bool protected = true;
  Future<void> Function()? beforeConfirm;

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    // Clearing roles resets the anonymous device; keep its SPI offline and
    // separate from the refresh/confirmation request sequence.
    if (options.path == '/x/frontend/finger/spi' &&
        options.extra['account'] is NoAccount) {
      return dio.ResponseBody.fromString(
        '{"code":0,"data":{"b_3":"fixture","b_4":"fixture"}}',
        200,
        headers: {
          dio.Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    calls.add(options.path);
    accounts.add(options.extra['account']);
    protected &= !options.followRedirects && options.extra['noRetry'] == true;
    if (disconnect && options.path == Api.refreshToken) {
      throw dio.DioException.connectionError(
        requestOptions: options,
        reason: 'fixture-network-failure',
      );
    }
    if (options.path == Api.confirmRefresh) await beforeConfirm?.call();
    final body = switch (options.path) {
      Api.oauthInfo => {
        'code': 0,
        'data': {'expires_in': 60},
      },
      Api.refreshToken => {
        'code': 0,
        'data': {
          'status': 0,
          'cookie_info': {
            'cookies': [
              {'name': 'DedeUserID', 'value': wrongAccount ? '999' : '123'},
              {'name': 'SESSDATA', 'value': 'fixture-session'},
              {'name': 'bili_jct', 'value': 'fixture-new-csrf'},
            ],
          },
          'token_info': {
            'access_token': 'fixture-new-access',
            'refresh_token': 'fixture-new-refresh',
            'expires_in': 864000,
          },
        },
      },
      Api.confirmRefresh => {
        'code': confirm ? 0 : -1,
        'message': 'not confirmed',
      },
      _ => throw StateError('unexpected refresh request'),
    };
    return dio.ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        dio.Headers.contentTypeHeader: ['application/json'],
        if (options.path == Api.refreshToken ||
            options.path == Api.confirmRefresh)
          HttpHeaders.setCookieHeader: [
            'bili_jct=late; Domain=.bilibili.com; Path=/',
          ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late LoginAccount account;
  late _RefreshAdapter http;
  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('pili-refresh-');
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'fixture-buvid');
    Accounts.account = await Hive.openBox<LoginAccount>('account');
    Request();
    Request.installAccountManager();
    expect(Request.dio.interceptors.whereType<AccountManager>(), [
      same(Request.accountManager),
    ]);
  });
  setUp(() async {
    http = _RefreshAdapter();
    Request.dio.httpClientAdapter = http;
    await Accounts.account.clear();
    account = LoginAccount(
      cookieJar: BiliCookieJar.fromJson({
        'DedeUserID': '123',
        'bili_jct': 'fixture-old-csrf',
      }),
      buvid: 'fixture-buvid',
      accessKey: 'fixture-old-access',
      refresh: 'fixture-old-refresh',
    );
    await account.onChange();
    // Force the old lazy getter to initialize before the refresh.
    expect(account.csrf, 'fixture-old-csrf');
  });
  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test(
    'confirmed rotation updates the same account without logging secrets',
    () async {
      final previous = account.grpcHeaders;
      final log = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => log.add(message ?? '');
      try {
        await Future.wait([
          account.refreshTokenIfNeeded(),
          account.refreshTokenIfNeeded(),
        ]);
        await account.refreshTokenIfNeeded();
      } finally {
        debugPrint = original;
      }
      expect(http.calls, [Api.oauthInfo, Api.refreshToken, Api.confirmRefresh]);
      expect(http.accounts, everyElement(same(account)));
      expect(http.protected, isTrue);
      expect(previous['authorization'], 'identify_v1 fixture-old-access');
      expect(
        account.grpcHeaders['authorization'],
        'identify_v1 fixture-new-access',
      );
      expect(
        account.grpcHeaders['x-bili-metadata-bin'],
        isNot(previous['x-bili-metadata-bin']),
      );
      expect(account.csrf, 'fixture-new-csrf');
      expect(account.accessKey, 'fixture-new-access');
      expect(account.refresh, 'fixture-new-refresh');
      expect(log.join(), isNot(contains('fixture-')));
    },
  );

  test('another account in the response cannot be confirmed', () async {
    http.wrongAccount = true;
    await account.refreshTokenIfNeeded();
    expect(http.calls, [Api.oauthInfo, Api.refreshToken]);
    expect(account.csrf, 'fixture-old-csrf');
    expect(account.cookieJar.toJson()['DedeUserID'], '123');
    expect(account.accessKey, 'fixture-old-access');
  });

  test('failed write is not replayed; an explicit retry can recover', () async {
    http.disconnect = true;
    await account.refreshTokenIfNeeded();
    expect(http.calls, [Api.oauthInfo, Api.refreshToken]);
    expect(account.csrf, 'fixture-old-csrf');
    http.disconnect = false;
    await account.refreshTokenIfNeeded();
    expect(http.calls, [
      Api.oauthInfo,
      Api.refreshToken,
      Api.refreshToken,
      Api.confirmRefresh,
    ]);
    expect(account.csrf, 'fixture-new-csrf');
  });

  test('rejected confirmation leaves current credentials alone', () async {
    http.confirm = false;
    await account.refreshTokenIfNeeded();
    expect(http.calls.last, Api.confirmRefresh);
    expect(account.csrf, 'fixture-old-csrf');
    expect(account.accessKey, 'fixture-old-access');
    expect(account.refresh, 'fixture-old-refresh');
  });

  test('same-ID replacement during confirmation owns the box', () async {
    final replacement = LoginAccount(
      cookieJar: BiliCookieJar.fromJson({
        'DedeUserID': '123',
        'bili_jct': 'fixture-replacement',
      }),
      buvid: 'fixture-new-device',
    );
    http.beforeConfirm = () async {
      await replacement.onChange();
    };
    await account.refreshTokenIfNeeded();
    expect(http.calls.last, Api.confirmRefresh);
    expect(Accounts.account.get('123'), same(replacement));
    expect(replacement.csrf, 'fixture-replacement');
    expect(account.isDeleted, isTrue);
    expect(account.csrf, isEmpty);
    expect(account.cookieJar.toJson()['bili_jct'], 'fixture-old-csrf');
    expect(account.accessKey, 'fixture-old-access');
  });

  test('clear-all during confirmation leaves Hive empty', () async {
    http.beforeConfirm = Accounts.clear;
    await account.refreshTokenIfNeeded();
    expect(http.calls, [Api.oauthInfo, Api.refreshToken, Api.confirmRefresh]);
    expect(account.isDeleted, isTrue);
    expect(account.cookieJar.toJson()['bili_jct'], 'fixture-old-csrf');
    expect(account.accessKey, 'fixture-old-access');
    expect(Accounts.account.isEmpty, isTrue);
  });

  test(
    'deletion during confirmation does not repopulate cookies or Hive',
    () async {
      http.beforeConfirm = account.delete;
      await account.refreshTokenIfNeeded();
      expect(http.calls.last, Api.confirmRefresh);
      expect(account.cookieJar.toJson(), isEmpty);
      expect(account.csrf, isEmpty);
      expect(Accounts.account.containsKey('123'), isFalse);
      expect(account.accessKey, 'fixture-old-access');
    },
  );
}
