import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api.dart';

/// The signed-in admin. Permissions work as in the portal: a superadmin sees
/// everything; a sub-admin sees only the sections in `permissions`.
class Session extends ChangeNotifier {
  Session._();
  static final instance = Session._();

  static const _storage = FlutterSecureStorage();
  Map<String, dynamic>? admin;
  bool ready = false;

  bool get signedIn => admin != null && Api.token != null;
  bool get isSuper => admin?['role'] == 'superadmin';
  String get name => '${admin?['name'] ?? admin?['email'] ?? 'Admin'}';

  /// [key] null = superadmin only.
  bool can(String? key) {
    if (admin == null) return false;
    if (isSuper) return true;
    if (key == null) return false;
    final p = admin!['permissions'];
    return p is List && p.contains(key);
  }

  Future<void> restore() async {
    Api.onSessionInvalid = () => signOut(expired: true);
    try {
      final t = await _storage.read(key: 'admin_token');
      final u = await _storage.read(key: 'admin_user');
      if (t != null && u != null) {
        Api.token = t;
        admin = Map<String, dynamic>.from(jsonDecode(u) as Map);
      }
    } catch (_) {}
    ready = true;
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    final r = await Api.post('/login', {'email': email.trim(), 'password': password});
    final d = dataOf(r);
    final token = d['token'] as String?;
    if (token == null) throw const ApiException('Login failed');
    Api.token = token;
    admin = Map<String, dynamic>.from(d['admin'] as Map? ?? {});
    expired = false;
    await _storage.write(key: 'admin_token', value: token);
    await _storage.write(key: 'admin_user', value: jsonEncode(admin));
    notifyListeners();
  }

  /// True after the server ended the session (shown on the login screen).
  bool expired = false;

  Future<void> signOut({bool expired = false}) async {
    if (admin == null && Api.token == null) return;
    this.expired = expired;
    Api.token = null;
    admin = null;
    try {
      await _storage.delete(key: 'admin_token');
      await _storage.delete(key: 'admin_user');
    } catch (_) {}
    notifyListeners();
  }
}
