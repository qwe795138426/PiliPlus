import 'dart:io';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/debug_log_interceptor.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/refresh.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'refresh requests keep credentials out of diagnostics and clipboard',
    () async {
      final dir = await Directory.systemTemp.createTemp('refresh-privacy-');
      Hive.init(dir.path);
      GStorage.regAdapter();
      Accounts.account = await Hive.openBox<LoginAccount>('account');
      GStorage.setting = await Hive.openBox('setting');
      await GStorage.setting.put(SettingBoxKey.retryCount, 0);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });

      final account = LoginAccount(
        cookieJar: BiliCookieJar.fromJson({'DedeUserID': '123'}),
        accessKey: 'fixture-access',
        refresh: 'fixture-refresh',
        buvid: 'fixture-device',
      );
      final main = LoginAccount(
        cookieJar: BiliCookieJar.fromJson({
          'DedeUserID': '456',
          'SESSDATA': 'fixture-main',
        }),
        accessKey: 'fixture-main-access',
        refresh: 'fixture-main-refresh',
        buvid: 'fixture-main-device',
      );
      final clipboard = <Object?>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboard.add(call.arguments);
              }
              return null;
            });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final messages = <Object?>[];
      final oldPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => messages.add(message);
      addTearDown(() => debugPrint = oldPrint);

      Request();
      final dio = Request.dio;
      // Initializing the default account also requests an anonymous device ID.
      dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/x/frontend/finger/spi') {
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {
                    'code': 0,
                    'data': {'b_3': 'fixture-b3', 'b_4': 'fixture-b4'},
                  },
                ),
              );
            } else {
              handler.next(options);
            }
          },
        ),
      );
      Accounts.accountMode[AccountType.main.index] = main;
      dio.interceptors.whereType<DebugLogInterceptor>().single.logPrint =
          messages.add;
      dio.interceptors.add(AccountManager());
      final paths = <String>[];
      var fail = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            paths.add(options.path);
            expect(options.extra[privateRequest], isTrue);
            expect(options.extra['account'], same(account));
            expect(options.headers['cookie'], contains('DedeUserID=123'));
            expect(options.headers['cookie'], isNot(contains('fixture-main')));
            if (fail) {
              handler.reject(
                DioException(requestOptions: options, error: 'fixture-error'),
                true,
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {
                    'code': 0,
                    'data': switch (options.path) {
                      Api.oauthInfo => {'expires_in': 60},
                      Api.refreshToken => {
                        'status': 0,
                        'token_info': {
                          'access_token': 'fixture-new-access',
                          'refresh_token': 'fixture-new-refresh',
                          'expires_in': 2592000,
                        },
                        'cookie_info': {
                          'cookies': [
                            {'name': 'SESSDATA', 'value': 'fixture-session'},
                          ],
                        },
                      },
                      Api.confirmRefresh => null,
                      _ => throw StateError('Unexpected endpoint'),
                    },
                  },
                  headers: Headers.fromMap({
                    if (options.path == Api.confirmRefresh)
                      'set-cookie': [
                        'confirm=fixture-confirm; Domain=.bilibili.com; Path=/',
                      ],
                  }),
                  statusCode: 200,
                ),
                true,
              );
            }
          },
        ),
      );
      for (final simulateError in [false, true]) {
        fail = simulateError;
        expect((await RefreshHttp.oauthInfo(account)).isSuccess, !fail);
        expect((await RefreshHttp.refreshToken(account)).isSuccess, !fail);
        expect(
          (await RefreshHttp.confirmRefresh(
            account,
            session: 'fixture-session',
          )).isSuccess,
          !fail,
        );
      }
      const endpoints = [Api.oauthInfo, Api.refreshToken, Api.confirmRefresh];
      expect(paths, [...endpoints, ...endpoints]);
      expect(messages, isEmpty);
      fail = false;
      paths.clear();
      await account.refreshTokenIfNeeded();
      expect(paths, endpoints);
      expect(account.accessKey, 'fixture-new-access');
      expect(account.refresh, 'fixture-new-refresh');
      expect(account.cookieJar.toJson()['SESSDATA'], 'fixture-session');
      expect(account.cookieJar.toJson()['confirm'], 'fixture-confirm');
      expect(main.cookieJar.toJson()['confirm'], isNull);
      expect(main.cookieJar.toJson()['SESSDATA'], 'fixture-main');
      expect(main.accessKey, 'fixture-main-access');
      expect(Accounts.account.containsKey('123'), isTrue);
      expect(messages.join(), isNot(contains('fixture-')));
      expect(clipboard, isEmpty);
    },
  );
}
