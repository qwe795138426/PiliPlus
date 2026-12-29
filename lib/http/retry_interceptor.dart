import 'package:dio/dio.dart';
import 'package:http2/http2.dart';

class RetryInterceptor extends Interceptor {
  final Dio _client;
  final int _count;
  final int _delay;

  RetryInterceptor(this._client, this._count, this._delay);

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    // Redirects belong to the adapter. Never dispatch another request with
    // the previous URL's query parameters, cookies or authorization headers.
    // A connection failure does not prove that the server missed a write.
    if (err.response != null ||
        request.responseType == ResponseType.stream ||
        request.data != null ||
        (request.method != 'GET' && request.method != 'HEAD') ||
        request.extra['noRetry'] == true ||
        err.error is TransportConnectionException ||
        (err.type != DioExceptionType.connectionError &&
            err.type != DioExceptionType.connectionTimeout &&
            err.type != DioExceptionType.sendTimeout &&
            err.type != DioExceptionType.receiveTimeout)) {
      handler.next(err);
      return;
    }
    final attempt = (request.extra['_rt'] as int? ?? 0) + 1;
    if (attempt > _count) {
      handler.next(err);
      return;
    }
    await Future<void>.delayed(Duration(milliseconds: attempt * _delay));
    if (request.cancelToken?.cancelError case final cancelled?) {
      handler.reject(cancelled);
      return;
    }
    // Keep the original account binding. The account interceptor rebuilds
    // cookies from its jar, not from the previous attempt's wire headers.
    final next = request.copyWith()..extra['_rt'] = attempt;
    try {
      handler.resolve(await _client.fetch<dynamic>(next));
    } on DioException catch (error) {
      handler.reject(error);
    }
  }

  RetryInterceptor copyWith({Dio? client, int? count, int? delay}) =>
      .new(client ?? _client, count ?? _count, delay ?? _delay);
}
