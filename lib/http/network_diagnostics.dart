import 'package:dio/dio.dart';

// Allowlist fields instead of trying to redact arbitrary response bodies,
// cookies, URLs or nested exceptions after formatting them.
Interceptor networkDiagnostics(void Function(String) log) =>
    InterceptorsWrapper(
      onResponse: (response, handler) {
        final request = response.requestOptions;
        log('${request.method} ${request.uri.host} ${response.statusCode}');
        handler.next(response);
      },
      onError: (error, handler) {
        final request = error.requestOptions;
        log('${request.method} ${request.uri.host} ${error.type.name}');
        handler.next(error);
      },
    );
