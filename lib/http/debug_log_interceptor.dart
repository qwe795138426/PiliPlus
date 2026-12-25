import 'package:dio/dio.dart';

/// Suppress diagnostics that could contain account credentials, including on retries.
const privateRequest = 'privateRequest';

class DebugLogInterceptor extends LogInterceptor {
  DebugLogInterceptor()
    : super(request: false, requestHeader: false, responseHeader: false);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.extra[privateRequest] == true) return handler.next(options);
    super.onRequest(options, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.requestOptions.extra[privateRequest] == true) {
      return handler.next(response);
    }
    super.onResponse(response, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.requestOptions.extra[privateRequest] == true) {
      return handler.next(err);
    }
    super.onError(err, handler);
  }
}
