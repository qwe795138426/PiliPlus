import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/app_sign.dart';
import 'package:dio/dio.dart' show Options;

abstract final class RefreshHttp {
  // Startup can precede Request.setCookie(). Set the transport policy here
  // as well as binding the account for the installed cookie interceptor.
  static Options _options(LoginAccount account) => Options(
    followRedirects: false,
    extra: {
      'account': account,
      'noRetry': true,
      'deferSessionCookies': true,
    },
  );

  static Future<LoadingState<Map>> oauthInfo(LoginAccount account) async {
    final params = {
      'access_key': account.accessKey,
    };
    AppSign.appSign(params);
    final res = await Request().get(
      Api.oauthInfo,
      queryParameters: params,
      options: _options(account),
    );
    if (res.data['code'] == 0) {
      final Map map = res.data['data'];
      return Success(map);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<Map>> refreshToken(LoginAccount account) async {
    final params = {
      'access_key': account.accessKey,
      'refresh_token': account.refresh,
    };
    AppSign.appSign(params);
    final res = await Request().post(
      Api.refreshToken,
      queryParameters: params,
      options: _options(account),
    );
    if (res.data['code'] == 0) {
      final Map map = res.data['data'];
      return Success(map);
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<void>> confirmRefresh(
    LoginAccount account, {
    required String session,
  }) async {
    final params = {
      'access_key': account.accessKey,
      'refresh_token': account.refresh,
      'mid': account.mid,
      'session': session,
    };
    AppSign.appSign(params);
    final res = await Request().post(
      Api.confirmRefresh,
      queryParameters: params,
      options: _options(account),
    );
    if (res.data['code'] == 0) {
      return const Success(null);
    } else {
      return Error(res.data['message']);
    }
  }
}
