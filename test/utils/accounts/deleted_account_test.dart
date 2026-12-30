import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

LoginAccount _account() => LoginAccount(
  cookieJar: BiliCookieJar.fromJson({
    'DedeUserID': '123',
    'bili_jct': 'csrf',
  }),
  buvid: 'test-buvid',
  accessKey: 'access-key',
  refresh: 'refresh-token',
);

// No socket fallback. Run the real interceptor on a non-passport Web route.
class _WebAdapter implements HttpClientAdapter {
  late RequestOptions sent;
  int calls = 0;
  bool failFirst = false;
  Future<void> Function()? beforeResponse;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    sent = options;
    if (++calls == 1) {
      await beforeResponse?.call();
      if (failFirst) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        );
      }
    }
    return ResponseBody.fromString(
      'ok',
      200,
      headers: {
        HttpHeaders.setCookieHeader: [
          'bili_jct=web-rotated; Domain=.bilibili.com; Path=/',
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

// Anonymous SPI and account activation during reset/import stay offline.
class _BootstrapAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async => ResponseBody.fromString(
    '{"code":0,"data":{"b_3":"fixture","b_4":"fixture"}}',
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-account-test-');
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    await GStorage.setting.put(SettingBoxKey.buvid, 'test-buvid');
    Accounts.account = await Hive.openBox<LoginAccount>('account');
    Request();
    Request.dio.httpClientAdapter = _BootstrapAdapter();
    Request.installAccountManager();
  });

  setUp(Accounts.clear);

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  for (final delete in [false, true]) {
    test('bound Web Set-Cookie after dispatch (delete: $delete)', () async {
      final account = _account();
      await account.onChange();
      expect(account.csrf, 'csrf');
      final adapter = _WebAdapter();
      if (delete) adapter.beforeResponse = account.delete;
      final client = Dio()..httpClientAdapter = adapter;
      addTearDown(client.close);
      client.interceptors.add(AccountManager());

      final response = await client.get<String>(
        'https://api.bilibili.com/x/web-interface/nav',
        options: Options(
          responseType: ResponseType.plain,
          extra: {'account': account},
        ),
      );

      expect(response.data, 'ok');
      expect(adapter.sent.extra['account'], same(account));
      expect(
        adapter.sent.headers[HttpHeaders.cookieHeader],
        contains('bili_jct=csrf'),
      );
      expect(account.isDeleted, delete);
      if (delete) {
        expect(account.cookieJar.toJson(), isEmpty);
        expect(account.csrf, isEmpty);
        expect(Accounts.account.containsKey('123'), isFalse);
      } else {
        expect(account.csrf, 'web-rotated');
        expect(Accounts.account.get('123'), same(account));
      }
    });
  }

  for (final retry in [false, true]) {
    for (final op in ['clear', 'import', 'login', 'current']) {
      test('bound Web owner: $op, transient failure: $retry', () async {
        final old = _account()..activated = true;
        await old.onChange();
        await Accounts.set(AccountType.video, old);
        expect(Accounts.video, same(old));
        final entered = Completer<void>();
        final release = Completer<void>();
        final adapter = _WebAdapter()
          ..failFirst = retry
          ..beforeResponse = () {
            entered.complete();
            return release.future;
          };
        final client = Dio()..httpClientAdapter = adapter;
        addTearDown(client.close);
        client.interceptors
          ..add(RetryInterceptor(client, 1, 0))
          ..add(AccountManager());
        final pending = client.get<String>(
          'https://api.bilibili.com/x/web-interface/nav',
          options: Options(
            responseType: ResponseType.plain,
            extra: {'account': old},
          ),
        );
        await entered.future;
        final fresh = LoginAccount(
          cookieJar: BiliCookieJar.fromJson({
            'DedeUserID': '123',
            'bili_jct': 'replacement',
          }),
          buvid: 'replacement-device',
        );
        if (op == 'clear') {
          final clearing = Accounts.clear();
          expect(old.isDeleted, isTrue);
          await old.onChange();
          await clearing;
        } else if (op == 'import') {
          await Accounts.importJsonAccount({'123': fresh.toJson()});
        } else if (op == 'login') {
          await fresh.onChange();
        }
        final owner = Accounts.account.get('123');
        release.complete();
        if (retry && op != 'current') {
          await expectLater(
            pending,
            throwsA(
              isA<DioException>().having(
                (e) => e.type,
                'type',
                DioExceptionType.cancel,
              ),
            ),
          );
        } else {
          expect((await pending).data, 'ok');
        }
        expect(adapter.sent.extra['account'], same(old));
        expect(adapter.calls, retry && op == 'current' ? 2 : 1);
        if (op == 'current') {
          expect(old.csrf, 'web-rotated');
          expect(Accounts.account.get('123'), same(old));
          return;
        }
        expect(old.isDeleted, isTrue);
        expect(old.cookieJar.toJson()['bili_jct'], 'csrf');
        await old.onChange();
        await Accounts.deleteAll({old});
        if (op == 'clear') {
          expect(Accounts.account.isEmpty, isTrue);
          expect(Accounts.video, isA<AnonymousAccount>());
        } else {
          expect(Accounts.account.get('123'), same(owner));
          expect(owner!.csrf, 'replacement');
          expect(owner.buvid, 'replacement-device');
          if (op == 'login') {
            expect(Accounts.video, same(fresh));
            expect(fresh.type, contains(AccountType.video));
          } else {
            expect(Accounts.video, isA<AnonymousAccount>());
          }
        }
      });
    }
  }

  test('late account changes cannot recreate a deleted account', () async {
    final account = _account();
    await account.onChange();
    expect(Accounts.account.containsKey('123'), isTrue);

    final lateResponse = Completer<void>();
    final persistLateResponse = lateResponse.future.then((_) {
      account.cookieJar.saveFromResponse(
        Uri.parse('https://www.bilibili.com'),
        [Cookie('SESSDATA', 'late-cookie')..setBiliDomain()],
      );
      return account.onChange();
    });

    await account.delete();
    lateResponse.complete();
    await persistLateResponse;

    expect(Accounts.account.containsKey('123'), isFalse);
  });

  test(
    'delete tombstone is active before asynchronous deletion completes',
    () async {
      final account = _account();
      await account.onChange();

      final deletion = account.delete();
      await account.onChange();
      await deletion;

      expect(Accounts.account.containsKey('123'), isFalse);
    },
  );
}
