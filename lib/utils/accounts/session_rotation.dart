import 'dart:io';

/// Validate the complete replacement before confirming it remotely. Never mix
/// a new session with an old CSRF token or apply another account's response.
final class SessionRotation {
  SessionRotation._(this.access, this.refresh, this.lifetime, this.cookies);

  final String access;
  final String refresh;
  final int lifetime;
  final Map<String, Cookie> cookies;

  static SessionRotation? parse(Map response, int mid) {
    final token = response['token_info'];
    final info = response['cookie_info'];
    if (response['status'] != 0 || token is! Map || info is! Map) return null;
    final access = token['access_token'];
    final refresh = token['refresh_token'];
    final lifetime = token['expires_in'];
    final rows = info['cookies'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        lifetime is! int ||
        lifetime <= 0 ||
        rows is! List) {
      return null;
    }
    if (token['mid'] != null && token['mid'].toString() != '$mid') return null;
    const accepted = {
      'SESSDATA',
      'bili_jct',
      'DedeUserID',
      'DedeUserID__ckMd5',
      'sid',
    };
    final cookies = <String, Cookie>{};
    for (final row in rows) {
      if (row is! Map) return null;
      final name = row['name'];
      if (name is! String || !accepted.contains(name)) continue;
      final value = row['value'];
      if (value is! String || cookies.containsKey(name)) return null;
      if (name == 'DedeUserID' && value != '$mid') return null;
      try {
        cookies[name] = Cookie(name, value);
      } on FormatException {
        return null;
      }
    }
    if (cookies['SESSDATA']?.value.isNotEmpty != true ||
        cookies['bili_jct']?.value.isNotEmpty != true) {
      return null;
    }
    return SessionRotation._(access, refresh, lifetime, cookies);
  }
}
