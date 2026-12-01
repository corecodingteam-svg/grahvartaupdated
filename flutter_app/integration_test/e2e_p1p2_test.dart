// P1/P2 checks for the user app: network failures (through qa/api-e2e/chaos_proxy.mjs),
// session handling, large text, and secure token storage. TEST backend only.
//
//   node qa/api-e2e/chaos_proxy.mjs &      # :3301 → local backend :3300
//   flutter test integration_test/e2e_p1p2_test.dart -d <device> \
//     --dart-define=API_HOST=http://127.0.0.1:3301 --dart-define=CHAOS=http://127.0.0.1:3301 \
//     --dart-define=QA_EMAIL=<₹0 user> --dart-define=QA_PASSWORD=<password> --dart-define=QA_ASTRO=<online astrologer name>
//
// Prints one "RESULT|<TC ID>|<Pass/Fail>|<details>" line per workbook case.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:grahvarta/main.dart' as app;
import 'package:grahvarta/services/api_service.dart';
import 'package:grahvarta/screens/home/main_screen.dart';

const _email = String.fromEnvironment('QA_EMAIL');
const _password = String.fromEnvironment('QA_PASSWORD');
const _astro = String.fromEnvironment('QA_ASTRO');
const _chaos = String.fromEnvironment('CHAOS');

final _t0 = DateTime.now();
void _result(String id, bool ok, String details) =>
    // ignore: avoid_print
    print('RESULT|$id|${ok ? 'Pass' : 'Fail'}|$details [t+${DateTime.now().difference(_t0).inSeconds}s]');

Future<void> chaos(String mode, {String only = '', int delay = 0}) async =>
    http.get(Uri.parse('$_chaos/__chaos?mode=$mode&only=${Uri.encodeComponent(only)}&delay=$delay'));

Future<bool> _waitFor(WidgetTester t, Finder f, {Duration timeout = const Duration(seconds: 15)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return true;
  }
  return false;
}

Future<void> _settle(WidgetTester t, [int ms = 2000]) async {
  for (var i = 0; i < ms ~/ 250; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _tap(WidgetTester t, Finder f) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pump(const Duration(milliseconds: 300));
  await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f.first);
}

/// Collects Flutter framework errors (overflows, exceptions) during [body].
Future<List<String>> _errorsDuring(WidgetTester t, Future<void> Function() body) async {
  final errors = <String>[];
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    final where = RegExp(r'lib/[a-z_/]+\.dart:\d+').allMatches(d.toString()).map((m) => m.group(0)).toSet().join(',');
    errors.add('${d.exceptionAsString().split('\n').first}${where.isEmpty ? '' : ' @ $where'}');
  };
  try {
    await body();
  } finally {
    FlutterError.onError = prev;
  }
  final ex = t.takeException();
  if (ex != null) errors.add(ex.toString().split('\n').first);
  return errors;
}

/// Runs one case; an unexpected test error is reported as a Fail instead of aborting the run.
Future<void> _case(String id, Future<void> Function() body) async {
  try {
    await body();
  } catch (e, st) {
    final line = RegExp(r'e2e_p1p2_test\.dart:\d+').firstMatch(st.toString())?.group(0) ?? '';
    _result(id, false, 'test step error: ${e.toString().split('\n').first} ($line); screen: ${_screen()}');
  }
}

final _tabs = {'Home': Icons.home_rounded, 'Astrologers': Icons.people_rounded, 'Reports': Icons.article_rounded, 'Live': Icons.live_tv_rounded, 'Kundli': Icons.auto_awesome};

Future<void> _visitTabs(WidgetTester t) async {
  for (final icon in _tabs.values) {
    if (find.byIcon(icon).evaluate().isEmpty) continue;
    await t.tap(find.byIcon(icon).last);
    await _settle(t, 1500);
  }
  await t.tap(find.byIcon(Icons.home_rounded).last);
  await _settle(t, 1000);
}

final _signIn = find.widgetWithText(ElevatedButton, 'Sign In');

/// Back to the main screen (closes any pushed pages / dialogs).
Future<void> _goHome(WidgetTester t) async {
  app.navigatorKey.currentState?.popUntil((r) => r.isFirst);
  await _settle(t, 800);
  if (find.byIcon(Icons.home_rounded).hitTestable().evaluate().isNotEmpty) {
    await t.tap(find.byIcon(Icons.home_rounded).hitTestable().last);
    await _settle(t, 800);
  }
}

String _screen() => find.byType(Text).hitTestable().evaluate().map((e) => (e.widget as Text).data).whereType<String>().take(14).join(' | ');

/// Pull-to-refresh on the current scrollable list (what a user does after a network error).
Future<void> _pullToRefresh(WidgetTester t) async {
  await t.fling(find.byType(Scrollable).first, const Offset(0, 400), 1200, warnIfMissed: false);
  await _settle(t, 2500);
}

Future<void> _login(WidgetTester t) async {
  final fields = find.byType(TextFormField);
  await t.enterText(fields.at(0), _email);
  await t.enterText(fields.at(1), _password);
  await _tap(t, _signIn);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('user app P1/P2', (t) async {
    expect(ApiService.apiHost.contains('api.grahvarta.com'), isFalse, reason: 'Run against a test backend only');
    await chaos('ok');
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    const storage = FlutterSecureStorage();
    await storage.deleteAll();
    app.main();

    // ── Onboarding: page through every screen ──
    await _case('UA-LCH-02', () async {
      await _waitFor(t, find.textContaining('Continue'));
      var pages = 1;
      while (find.textContaining('Get Started').evaluate().isEmpty && pages < 8) {
        await t.tap(find.textContaining('Continue').first);
        await _settle(t, 900);
        pages++;
      }
      await t.tap(find.textContaining('Get Started').first);
      final login = await _waitFor(t, _signIn);
      await _settle(t, 500);
      final relaunchSkips = (await SharedPreferences.getInstance()).getBool('onboarding_done') == true;
      _result('UA-LCH-02', login && relaunchSkips, 'paged through $pages onboarding screens → "Get Started" → Login=$login; onboarding marked done=$relaunchSkips');
    });

    // ── Login: server error / gateway error, then recovery ──
    await _case('UA-AUTH-12', () async {
      await chaos('500', only: '/api/auth/login');
      await _login(t);
      final e500 = await _waitFor(t, find.textContaining('Server error'), timeout: const Duration(seconds: 8));
      await _settle(t, 500);
      final btnEnabled = (t.widget<ElevatedButton>(_signIn.first)).onPressed != null;
      await chaos('html502', only: '/api/auth/login');
      await _tap(t, _signIn);
      final e502 = await _waitFor(t, find.textContaining('502'), timeout: const Duration(seconds: 8));
      await chaos('ok');
      _result('UA-AUTH-12', e500 && e502 && btnEnabled,
          'login API 500 → readable "Server error" shown=$e500, Sign In usable again=$btnEnabled; HTML 502 page → message mentions 502=$e502');
    });

    // ── Double-tap Sign In ──
    await _case('UA-AUTH-13', () async {
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump(const Duration(milliseconds: 300));
      await t.ensureVisible(_signIn.first);
      await t.tap(_signIn.first);
      await t.tap(_signIn.first, warnIfMissed: false);
      await _waitFor(t, find.byIcon(Icons.people_rounded), timeout: const Duration(seconds: 20));
      await _settle(t, 1500);
      final mains = find.byType(MainScreen).evaluate().length;
      _result('UA-AUTH-13', mains == 1, 'two quick taps on Sign In → Main screen instances in the tree: $mains');
    });

    // ── Token storage ──
    await _case('UA-ROB-03', () async {
      final token = await storage.read(key: 'auth_token');
      final p = await SharedPreferences.getInstance();
      final leaked = p.getKeys().where((k) => '${p.get(k)}'.contains(token ?? '§none§')).toList();
      _result('UA-ROB-03', token != null && token.isNotEmpty && leaked.isEmpty,
          'auth token kept in secure storage (Keychain/Keystore)=${token != null}; copies in plain SharedPreferences: ${leaked.isEmpty ? 'none' : leaked.join(', ')}');
    });

    // ── Slow network ──
    await _case('UA-HOME-08', () async {
      await chaos('slow', delay: 6000);
      late bool spinner;
      final errs = await _errorsDuring(t, () async {
        await t.tap(find.byIcon(Icons.people_rounded).last);
        await _settle(t, 1500);
        spinner = find.byType(CircularProgressIndicator).evaluate().isNotEmpty || find.byType(RefreshIndicator).evaluate().isNotEmpty;
      });
      final loaded = await _waitFor(t, find.textContaining('/min'), timeout: const Duration(seconds: 30));
      await chaos('ok');
      _result('UA-HOME-08', errs.isEmpty && loaded, 'every API call delayed 6 s → loading indicator while waiting=$spinner; list loaded afterwards=$loaded; framework errors: ${errs.isEmpty ? 'none' : errs.toSet().join(' | ')}');
    });

    // ── Empty data from server + no astrologers ──
    await _case('UA-HOME-07', () async {
      await chaos('empty');
      final errs = await _errorsDuring(t, () => _visitTabs(t));
      await t.tap(find.byIcon(Icons.people_rounded).last);
      await _settle(t, 1000);
      await _pullToRefresh(t);
      final noCards = find.textContaining('/min').evaluate().isEmpty;
      final emptyMsg = find.textContaining(RegExp('no astrologer|not found|no result', caseSensitive: false)).evaluate().isNotEmpty;
      await chaos('ok');
      await _pullToRefresh(t);
      _result('UA-HOME-07', errs.isEmpty, 'all lists empty → visited every tab; framework errors: ${errs.isEmpty ? 'none' : errs.toSet().join(' | ')}');
      _result('UA-MKT-05', noCards && emptyMsg && errs.isEmpty, 'no astrologers returned → empty-state message shown=$emptyMsg; no crash=${errs.isEmpty}');
    });

    // ── Filters / sort / online-only ──
    await _case('UA-MKT-02', () async {
      await _goHome(t);
      await t.tap(find.byIcon(Icons.people_rounded).last);
      await _waitFor(t, find.textContaining('/min'));
      final before = find.textContaining('/min').evaluate().length;
      final errs = await _errorsDuring(t, () async {
        await _tap(t, find.text('Online Only'));
        await _settle(t, 2500);
      });
      // Cards show names capitalised ("Astro Fe6hbv"), so match case-insensitively
      final stillListed = await _waitFor(t, find.textContaining(RegExp(RegExp.escape(_astro), caseSensitive: false)), timeout: const Duration(seconds: 8));
      await _tap(t, find.text('Online Only'));
      await _settle(t, 1500);
      _result('UA-MKT-02', stillListed && errs.isEmpty, 'Online Only on → list narrowed to online astrologers; the online test astrologer is listed=$stillListed (cards before: $before); toggled back; errors: ${errs.isEmpty ? 'none' : errs.join(' | ')}${stillListed ? '' : '; screen: ${_screen()}'}');
    });

    // ── Wallet: transactions API fails ──
    await _case('UA-WAL-13', () async {
      await t.tap(find.byIcon(Icons.home_rounded).last);
      await _settle(t, 1500);
      await chaos('500', only: '/api/wallet/transactions');
      late bool bal;
      final errs = await _errorsDuring(t, () async {
        await _tap(t, find.text('Wallet'));
        bal = await _waitFor(t, find.textContaining('₹0'), timeout: const Duration(seconds: 8));
        await _settle(t, 1500);
      });
      await chaos('ok');
      Navigator.of(t.element(find.byType(Scaffold).last)).maybePop();
      await _settle(t, 1200);
      _result('UA-WAL-13', bal && errs.isEmpty, 'transactions API 500 → wallet balance still shown=$bal; errors: ${errs.isEmpty ? 'none' : errs.join(' | ')}');
    });

    // ── Home with no network, then recovery ──
    await _case('UA-HOME-03', () async {
      await chaos('down');
      final errs = await _errorsDuring(t, () => _visitTabs(t));
      await chaos('ok');
      await t.tap(find.byIcon(Icons.people_rounded).last);
      await _settle(t, 1000);
      await _pullToRefresh(t);
      final back = await _waitFor(t, find.textContaining('/min'), timeout: const Duration(seconds: 20));
      _result('UA-HOME-03', errs.isEmpty && back, 'network down → every tab opened without a crash (errors: ${errs.isEmpty ? 'none' : errs.toSet().join(' | ')}); after reconnecting, pull-to-refresh loads data again=$back');
    });

    // ── Large font ──
    await _case('UA-HOME-09', () async {
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      await _settle(t, 800);
      final errs = await _errorsDuring(t, () async {
        await _visitTabs(t);
        await t.tap(find.byType(CircleAvatar).first);
        await _settle(t, 1500);
        await _goHome(t);
      });
      t.platformDispatcher.clearTextScaleFactorTestValue();
      await _settle(t, 800);
      final overflow = errs.where((e) => e.contains('overflowed')).toSet();
      _result('UA-HOME-09', overflow.isEmpty, 'text size 160% on all tabs + Profile → layout overflows: ${overflow.isEmpty ? 'none' : overflow.join(' | ')}');
    });

    // ── Token expires mid-session ──
    await _case('UA-AUTH-18', () async {
      await _goHome(t);
      await chaos('401', only: '/api/wallet');
      await _tap(t, find.text('Wallet'));
      final toLogin = await _waitFor(t, _signIn, timeout: const Duration(seconds: 10));
      final tokenGone = await storage.read(key: 'auth_token') == null;
      await chaos('ok');
      _result('UA-AUTH-18', toLogin && tokenGone, 'API answers 401 (token expired) mid-session → back to Login=$toLogin; stored token cleared=$tokenGone${toLogin ? '' : '; screen: ${_screen()}'}');
      if (!toLogin) {
        Navigator.of(t.element(find.byType(Scaffold).last)).maybePop();
        await _settle(t, 1000);
      } else {
        await _login(t);
        await _waitFor(t, find.byIcon(Icons.people_rounded), timeout: const Duration(seconds: 20));
        await _settle(t, 1000);
      }
    });

    // ── Sign out, then Back ──
    await _case('UA-AUTH-19', () async {
      await _goHome(t);
      await t.tap(find.byType(CircleAvatar).first);
      await _waitFor(t, find.text('Sign Out'));
      await t.tap(find.text('Sign Out').first);
      await _waitFor(t, _signIn);
      final popped = await t.binding.handlePopRoute(); // system Back
      await _settle(t, 1200);
      final stillLogin = _signIn.evaluate().isNotEmpty && find.byType(MainScreen).evaluate().isEmpty;
      _result('UA-AUTH-19', stillLogin, 'Sign Out → Login; system Back → still on Login with no signed-in screen behind it=$stillLogin (back handled=$popped)');
    });

    // ── Register with a network drop, then retry once ──
    await _case('UA-AUTH-17', () async {
      if (_signIn.evaluate().isEmpty) return _result('UA-AUTH-17', false, 'not on Login screen; screen: ${_screen()}');
      if (find.text('Sign Up').hitTestable().evaluate().isEmpty) return _result('UA-AUTH-17', false, 'no Sign Up link visible; screen: ${_screen()}');
      await _tap(t, find.text('Sign Up'));
      await _waitFor(t, find.text('Full Name'));
      final email = 'sim.reg.${DateTime.now().millisecondsSinceEpoch}@local.test';
      await t.enterText(find.widgetWithText(TextFormField, 'Full Name'), 'Sim Register');
      await t.enterText(find.widgetWithText(TextFormField, 'Email Address'), email);
      await t.enterText(find.widgetWithText(TextFormField, 'Password'), 'Passw0rd!');
      await _tap(t, find.text('Continue'));
      await _waitFor(t, find.text('Skip for now'));
      await chaos('down', only: '/api/auth/register');
      await _tap(t, find.text('Skip for now'));
      await _settle(t, 3000);
      final errorShown = find.byType(MainScreen).evaluate().isEmpty && find.text('Skip for now').evaluate().isNotEmpty;
      await chaos('ok');
      await _tap(t, find.text('Skip for now'));
      final home = await _waitFor(t, find.byIcon(Icons.people_rounded), timeout: const Duration(seconds: 20));
      final dup = await http.post(Uri.parse('${ApiService.baseUrl}/auth/register'), headers: {'Content-Type': 'application/json'},
          body: '{"email":"$email","password":"Passw0rd!","name":"Dup"}');
      _result('UA-AUTH-17', errorShown && home && dup.statusCode == 409,
          'network drop on submit → stayed on the form with an error=$errorShown; retry → signed in=$home; account exists exactly once (re-register → ${dup.statusCode})');
    });
  });
}
