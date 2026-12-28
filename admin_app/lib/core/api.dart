// Client for the admin API (backend/src/routes/admin.js), the same one the
// admin portal uses. Every call sends the admin's token; an invalid session
// signs the admin out (see Session).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? status;
  const ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

class Api {
  /// Backend host. Production by default; a test build can use
  /// `--dart-define=API_HOST=http://127.0.0.1:3300`.
  static const host = String.fromEnvironment('API_HOST', defaultValue: 'https://api.grahvarta.com');
  static const base = '$host/api/admin';

  static String? token;

  /// Called when the server says the session is no longer valid.
  static void Function()? onSessionInvalid;

  static Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v == null) return;
      final s = '$v';
      if (s.isEmpty) return;
      q[k] = s;
    });
    return Uri.parse('$base$path').replace(queryParameters: q.isEmpty ? null : q);
  }

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static Future<Map<String, dynamic>> get(String path, [Map<String, dynamic>? query]) =>
      _run(path, () => http.get(_uri(path, query), headers: _headers));

  static Future<Map<String, dynamic>> post(String path, [Object? body]) =>
      _run(path, () => http.post(_uri(path), headers: _headers, body: jsonEncode(body ?? {})));

  static Future<Map<String, dynamic>> put(String path, [Object? body]) =>
      _run(path, () => http.put(_uri(path), headers: _headers, body: jsonEncode(body ?? {})));

  static Future<Map<String, dynamic>> patch(String path, [Object? body]) =>
      _run(path, () => http.patch(_uri(path), headers: _headers, body: jsonEncode(body ?? {})));

  static Future<Map<String, dynamic>> delete(String path) =>
      _run(path, () => http.delete(_uri(path), headers: _headers));

  /// Multipart upload of one file (field [field]).
  static Future<Map<String, dynamic>> upload(String path, File file, {String field = 'image'}) => _run(path, () async {
        final req = http.MultipartRequest('POST', _uri(path));
        if (token != null) req.headers['Authorization'] = 'Bearer $token';
        req.files.add(await http.MultipartFile.fromPath(field, file.path));
        return http.Response.fromStream(await req.send());
      });

  static Future<Map<String, dynamic>> _run(String path, Future<http.Response> Function() call) async {
    http.Response res;
    try {
      res = await call().timeout(const Duration(seconds: 40));
    } on TimeoutException {
      throw const ApiException('The server took too long to answer. Please try again.');
    } on SocketException {
      throw const ApiException('No internet connection.');
    } on http.ClientException {
      throw const ApiException('Could not reach the server. Please try again.');
    }
    Map<String, dynamic> data = const {};
    try {
      final d = jsonDecode(utf8.decode(res.bodyBytes));
      if (d is Map<String, dynamic>) data = d;
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    final msg = data['message'] is String ? data['message'] as String : null;
    // Signed out only when the session itself is bad; a 403 for a section a
    // sub-admin may not use is just an error (same rule as the portal).
    final invalid = path != '/login' && (res.statusCode == 401 || (res.statusCode == 403 && msg == 'Admin access required'));
    if (invalid) onSessionInvalid?.call();
    throw ApiException(
      msg ?? (res.statusCode >= 500 ? 'Something went wrong on the server. Please try again.' : 'Request failed (${res.statusCode})'),
      res.statusCode,
    );
  }
}

/// `data` of a response as a list of maps.
List<Map<String, dynamic>> rowsOf(Map<String, dynamic> r, [String key = 'data']) {
  final d = r[key];
  if (d is List) return [for (final x in d) if (x is Map) Map<String, dynamic>.from(x)];
  return const [];
}

Map<String, dynamic> dataOf(Map<String, dynamic> r) => r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : const {};
