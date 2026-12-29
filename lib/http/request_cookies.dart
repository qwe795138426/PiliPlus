import 'dart:io';

import 'package:dio/dio.dart' show RequestOptions;

// Keep only caller-supplied cookies (e.g. the search challenge) across
// attempts. A previous attempt's session must never become an override.
void attachRequestCookies(RequestOptions request, List<Cookie> cookies) {
  const header = HttpHeaders.cookieHeader;
  final explicit = request.extra.putIfAbsent(
    '_explicitCookie',
    () => request.headers[header] as String?,
  ) as String?;
  // A login/challenge header belongs to the caller, not to the jar. Keep
  // it ahead of even a more specific matching cookie on every attempt.
  final scoped = [...cookies]
    ..sort((a, b) => (b.path?.length ?? 0).compareTo(a.path?.length ?? 0));
  final merged = [
    if (explicit != null)
      for (final item in explicit.split(';'))
        if (item.trim().isNotEmpty) Cookie.fromSetCookieValue(item.trim()),
    ...scoped,
  ];
  request.headers[header] = merged
      .map((c) => '${c.name}=${c.value}')
      .join('; ');
}
