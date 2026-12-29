// Offline: real Dio and HTTP/2 adapter, only in-memory transports. Do not log
// exceptions or request/response data, even when an assertion fails.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/http/network_diagnostics.dart';
import 'package:PiliPlus/http/request_cookies.dart';
import 'package:PiliPlus/http/retry_interceptor.dart';
import 'package:PiliPlus/utils/accounts/session_rotation.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:http2/http2.dart' as h2;

const _url = 'https://fixture.invalid/read';
const _marker = 'synthetic-private-value';

void _check(bool ok) {
  if (!ok) throw StateError('contract failed');
}

class _Transport implements HttpClientAdapter {
  _Transport(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions) respond;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

Dio _client(_Transport transport, {int delay = 1}) {
  final dio = Dio()..httpClientAdapter = transport;
  dio.interceptors.add(RetryInterceptor(dio, 2, delay));
  return dio;
}

Future<DioExceptionType> _failure(Future<dynamic> request) async {
  try {
    await request;
  } on DioException catch (e) {
    return e.type;
  }
  throw StateError('unexpected success');
}

Never _offline(RequestOptions options) => throw DioException.connectionError(
  requestOptions: options,
  reason: _marker,
);

// Model a peer returning either 103 -> 200 or an invalid terminal 103.
class _Peer implements ConnectionManager, h2.ClientTransportConnection {
  _Peer(this.terminal);
  final bool terminal;

  @override
  Future<h2.ClientTransportConnection> getConnection(
    RequestOptions options,
    List<RedirectRecord> redirects,
  ) async => this;

  @override
  h2.ClientTransportStream makeRequest(
    List<h2.Header> headers, {
    bool endStream = false,
  }) => _Frames(terminal);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Frames implements h2.ClientTransportStream {
  _Frames(this.terminal);
  final bool terminal;
  @override
  final outgoingMessages = StreamController<h2.StreamMessage>.broadcast().sink;
  @override
  Stream<h2.StreamMessage> get incomingMessages => Stream.fromIterable([
    h2.HeadersStreamMessage([
      h2.Header.ascii(':status', '103'),
    ], endStream: terminal),
    if (!terminal) ...[
      h2.HeadersStreamMessage([h2.Header.ascii(':status', '200')]),
      h2.DataStreamMessage([42], endStream: true),
    ],
  ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _http2(bool terminal) async {
  final adapter = Http2Adapter(
    _Peer(terminal),
    fallbackAdapter: _Transport(_offline),
  );
  final request = adapter.fetch(RequestOptions(path: _url), null, null);
  if (terminal) {
    _check(await _failure(request) == DioExceptionType.connectionError);
  } else {
    final response = await request;
    _check(
      response.statusCode == 200 && (await response.stream.first).single == 42,
    );
  }
}

Future<void> _cancelEncoding() async {
  final started = Completer<void>();
  final resume = Completer<List<int>>();
  final token = CancelToken();
  final transport = _Transport((_) => ResponseBody.fromString('', 200));
  final result = _failure(
    _client(transport).post<void>(
      _url,
      data: 'body',
      cancelToken: token,
      options: Options(
        requestEncoder: (_, _) {
          started.complete();
          return resume.future;
        },
      ),
    ),
  );
  await started.future;
  token.cancel();
  resume.complete([1]);
  _check(await result == DioExceptionType.cancel);
  await Future<void>.delayed(const Duration(milliseconds: 30));
  _check(transport.calls == 0);
}

Future<void> _stream(bool pause) async {
  var cancelled = 0;
  final source = StreamController<Uint8List>(
    onCancel: () {
      cancelled++;
    },
  );
  final transport = _Transport((_) => ResponseBody(source.stream, 200));
  final response = await _client(transport).get<ResponseBody>(
    _url,
    options: Options(
      responseType: ResponseType.stream,
      receiveTimeout: const Duration(milliseconds: 100),
    ),
  );
  final iterator = StreamIterator(response.data!.stream);
  try {
    source.add(Uint8List.fromList([1]));
    _check(await iterator.moveNext() && iterator.current.single == 1);
    if (pause) {
      await Future<void>.delayed(const Duration(milliseconds: 180));
      source.add(Uint8List.fromList([2]));
      _check(await iterator.moveNext() && iterator.current.single == 2);
    }
    await iterator.cancel();
    _check(cancelled == 1 && transport.calls == 1);
  } finally {
    await iterator.cancel();
    unawaited(source.close());
  }
}

Future<void> _loginCookieOrder() async {
  final uri = Uri.parse('https://api.bilibili.com/x/member/web/account');
  final jar = DefaultCookieJar();
  await jar.saveFromResponse(uri, [
    Cookie('sid', 'root')
      ..domain = '.bilibili.com'
      ..path = '/',
    Cookie('sid', 'member')..path = '/x/member',
    Cookie('sid', 'unrelated')..path = '/video',
    Cookie('sid', 'foreign')..domain = 'other.invalid',
  ]);
  final options = RequestOptions(
    path: uri.toString(),
    headers: {'cookie': 'sid=caller; challenge=a=b'},
  );
  for (final value in ['root', 'rotated']) {
    attachRequestCookies(options, await jar.loadForRequest(uri));
    _check(
      options.headers['cookie'] ==
          'sid=caller; challenge=a=b; sid=member; sid=$value',
    );
    await jar.saveFromResponse(uri, [
      Cookie('sid', 'rotated')
        ..domain = '.bilibili.com'
        ..path = '/',
    ]);
  }
}

Future<void> _retryCookies() async {
  final a = DefaultCookieJar();
  final b = DefaultCookieJar();
  var active = a;
  final uri = Uri.parse(_url);
  await a.saveFromResponse(uri, [Cookie('id', 'old')]);
  await b.saveFromResponse(uri, [Cookie('id', 'other')]);
  final sent = <String>[];
  final transport = _Transport((options) async {
    sent.add(options.headers['cookie'] as String);
    if (sent.length == 1) {
      active = b;
      await a.saveFromResponse(uri, [Cookie('id', 'new')]);
      _offline(options);
    }
    return ResponseBody.fromString('ok', 200);
  });
  final dio = _client(transport);
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final jar = options.extra['account'] ??= active;
        attachRequestCookies(options, await jar.loadForRequest(options.uri));
        handler.next(options);
      },
    ),
  );
  await dio.get<String>(
    _url,
    options: Options(headers: {'cookie': 'challenge=local'}),
  );
  await dio.get<String>(_url);
  _check(sent.length == 3);
  _check(sent[0].contains('id=old') && sent[2] == 'id=other');
  final retry = sent[1].split('; ');
  _check(
    retry.length == 2 &&
        retry.contains('challenge=local') &&
        retry.contains('id=new'),
  );
}

Future<void> _cancelRetry() async {
  final token = CancelToken();
  final failed = Completer<void>();
  final transport = _Transport((o) {
    if (!failed.isCompleted) failed.complete();
    _offline(o);
  });
  final result = _failure(
    _client(transport, delay: 80).get<void>(_url, cancelToken: token),
  );
  await failed.future;
  await Future<void>.delayed(const Duration(milliseconds: 10));
  token.cancel();
  _check(await result == DioExceptionType.cancel);
  await Future<void>.delayed(const Duration(milliseconds: 120));
  _check(transport.calls == 1);
}

Future<void> _diagnostics() async {
  final log = <String>[];
  final transport = _Transport((request) {
    if (request.method == 'POST') _offline(request);
    return ResponseBody.fromString(
      _marker,
      200,
      headers: {
        'set-cookie': ['id=$_marker'],
      },
    );
  });
  final client = _client(transport)
    ..interceptors.add(networkDiagnostics(log.add));
  final options = Options(
    headers: {'cookie': _marker, 'authorization': _marker},
  );
  const uri = '$_url/$_marker?session=$_marker';
  await client.get<String>(uri, options: options);
  await _failure(client.post<void>(uri, options: options, data: _marker));
  _check(
    log.join('|') ==
        'GET fixture.invalid 200|POST fixture.invalid connectionError',
  );
  _check(!log.join().contains(_marker));
}

void _rotation(String variant) {
  final items = [
    {'name': 'DedeUserID', 'value': variant == 'foreign-cookie' ? '9' : '42'},
    {'name': 'SESSDATA', 'value': _marker},
    if (variant != 'missing') {'name': 'bili_jct', 'value': _marker},
    if (variant == 'duplicate') {'name': 'bili_jct', 'value': 'other'},
  ];
  final parsed = SessionRotation.parse({
    'status': 0,
    'token_info': {
      'mid': variant == 'foreign-token' ? 9 : 42,
      'access_token': _marker,
      'refresh_token': _marker,
      'expires_in': variant == 'expired' ? 0 : 600,
    },
    'cookie_info': {'cookies': items},
  }, 42);
  if (variant == 'valid') {
    _check(
      parsed != null &&
          parsed.cookies['bili_jct']!.value == _marker &&
          parsed.lifetime == 600,
    );
  } else {
    _check(parsed == null);
  }
}

Future<void> main() async {
  final cases = <String, Future<void> Function()>{
    'encoding-cancel': _cancelEncoding,
    'stream-early-release': () => _stream(false),
    'stream-paused': () => _stream(true),
    'h2-early-hints': () => _http2(false),
    'h2-terminal-hints': () => _http2(true),
    'login-cookie-order': _loginCookieOrder,
    'retry-cookie-isolation': _retryCookies,
    'retry-cancel': _cancelRetry,
    'diagnostic-allowlist': _diagnostics,
    for (final variant in [
      'valid',
      'foreign-cookie',
      'foreign-token',
      'missing',
      'duplicate',
      'expired',
    ])
      'rotation-$variant': () async => _rotation(variant),
    for (final kind in [
      'read',
      'write',
      'stream',
      'opt-out',
      'redirect',
      'certificate',
    ])
      'retry-$kind': () async {
        final transport = _Transport((o) {
          if (kind == 'redirect') {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': ['https://other.invalid/'],
              },
            );
          }
          if (kind == 'certificate') {
            throw DioException(
              type: DioExceptionType.badCertificate,
              requestOptions: o,
            );
          }
          _offline(o);
        });
        await _failure(
          _client(transport).request<dynamic>(
            _url,
            options: Options(
              method: kind == 'write' ? 'POST' : 'GET',
              extra: {'noRetry': kind == 'opt-out'},
              responseType: kind == 'stream'
                  ? ResponseType.stream
                  : ResponseType.plain,
            ),
          ),
        );
        _check(transport.calls == (kind == 'read' ? 3 : 1));
      },
  };
  for (final entry in cases.entries) {
    // An adapter may fail asynchronously after completing its response.
    // Report that as a failure too, without exposing the exception payload.
    final finished = Completer<void>();
    Object? failure;
    runZonedGuarded(
      () async {
        try {
          await entry.value().timeout(const Duration(seconds: 3));
        } catch (error) {
          failure = error;
        } finally {
          await Future<void>.delayed(Duration.zero);
          finished.complete();
        }
      },
      (error, _) {
        exitCode = 1;
        failure = error;
      },
    );
    await finished.future;
    if (failure == null) {
      stdout.writeln('PASS ${entry.key}');
    } else {
      stdout.writeln('FAIL ${entry.key} ${failure.runtimeType}');
      exitCode = 1;
    }
  }
}
