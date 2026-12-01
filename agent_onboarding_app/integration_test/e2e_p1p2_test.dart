// P1/P2 checks for the agent onboarding app through qa/api-e2e/chaos_proxy.mjs (TEST backend only).
//
//   flutter test integration_test/e2e_p1p2_test.dart -d <device> \
//     --dart-define=API_HOST=http://127.0.0.1:3301 --dart-define=CHAOS=http://127.0.0.1:3301 \
//     --dart-define=MAILPIT=http://127.0.0.1:18025 --dart-define=DIRECT=http://127.0.0.1:3300
//
// The native photo picker is replaced with a fake that returns a generated PNG, so the
// in-app photo flow (and submit) can run unattended; the OS picker itself is not exercised.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agent_onboarding/main.dart' as app;
import 'package:agent_onboarding/api_service.dart';

const _chaos = String.fromEnvironment('CHAOS');
const _mailpit = String.fromEnvironment('MAILPIT');

final _t0 = DateTime.now();
void _result(String id, bool ok, String details) =>
    // ignore: avoid_print
    print('RESULT|$id|${ok ? 'Pass' : 'Fail'}|$details [t+${DateTime.now().difference(_t0).inSeconds}s]');

Future<void> chaos(String mode, {String only = ''}) async =>
    http.get(Uri.parse('$_chaos/__chaos?mode=$mode&only=${Uri.encodeComponent(only)}'));

Future<bool> _waitFor(WidgetTester t, Finder f, {Duration timeout = const Duration(seconds: 15)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return true;
  }
  return false;
}

Future<void> _settle(WidgetTester t, [int ms = 1500]) async {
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

String _screen() => find.byType(Text).hitTestable().evaluate().map((e) => (e.widget as Text).data).whereType<String>().take(14).join(' | ');

Future<void> _case(String id, Future<void> Function() body) async {
  try {
    await body();
  } catch (e, st) {
    final line = RegExp(r'e2e_p1p2_test\.dart:\d+').firstMatch(st.toString())?.group(0) ?? '';
    _result(id, false, 'test step error: ${e.toString().split('\n').first} ($line); screen: ${_screen()}');
  }
}

Future<String?> _otpFor(String email) async {
  for (var i = 0; i < 20; i++) {
    final s = jsonDecode((await http.get(Uri.parse('$_mailpit/api/v1/search?query=${Uri.encodeComponent('to:$email')}'))).body);
    final msgs = (s['messages'] as List?) ?? [];
    if (msgs.isNotEmpty) {
      final m = jsonDecode((await http.get(Uri.parse('$_mailpit/api/v1/message/${msgs.first['ID']}'))).body);
      final code = RegExp(r'\b(\d{5})\b').firstMatch((m['Text'] ?? '') as String)?.group(1);
      if (code != null) return code;
    }
    await Future.delayed(const Duration(milliseconds: 400));
  }
  return null;
}

/// Returns a small generated PNG instead of opening the OS photo picker.
class _FakePicker extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({required ImageSource source, ImagePickerOptions options = const ImagePickerOptions()}) async {
    final f = File('${Directory.systemTemp.path}/qa_agent_photo.png');
    f.writeAsBytesSync(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='));
    return XFile(f.path);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('agent app P1/P2', (t) async {
    expect(ApiService.apiHost.contains('api.grahvarta.com'), isFalse, reason: 'Run against a test backend only');
    ImagePickerPlatform.instance = _FakePicker();
    await chaos('ok');
    (await SharedPreferences.getInstance()).clear();
    app.main();
    await _waitFor(t, find.text('Enter your mobile number and email'));
    final mobile = find.widgetWithText(TextField, 'Mobile Number');
    final emailF = find.widgetWithText(TextField, 'Email Address');
    final send = find.widgetWithText(ElevatedButton, 'Send verification code');
    final phone = '8${Random().nextInt(900000000) + 100000000}';
    final email = 'sim.agent2.${DateTime.now().millisecondsSinceEpoch}@local.test';

    // ── No network on "Send code" ──
    await _case('AG-OTP-12', () async {
      await chaos('down');
      await t.enterText(mobile, phone);
      await t.enterText(emailF, email);
      await _tap(t, send);
      await _settle(t, 3000);
      final stayed = find.textContaining('Enter the code sent to').evaluate().isEmpty;
      final errShown = find.textContaining(RegExp('connection|network|internet|failed|socket|try again|reach', caseSensitive: false)).evaluate().isNotEmpty;
      final enabled = t.widget<ElevatedButton>(send.first).onPressed != null;
      await chaos('ok');
      _result('AG-OTP-12', stayed && errShown && enabled, 'network down → stayed on step 1=$stayed; error shown=$errShown; button usable again=$enabled${errShown ? '' : '; screen: ${_screen()}'}');
    });

    // ── OTP → registration ──
    await _tap(t, send);
    await _waitFor(t, find.textContaining('Enter the code sent to'));
    final code = await _otpFor(email);
    await t.enterText(find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == '•••••'), code ?? '00000');
    await _tap(t, find.widgetWithText(ElevatedButton, 'Verify & Continue'));
    await _waitFor(t, find.text('Agent Registration'), timeout: const Duration(seconds: 20));
    final next = find.widgetWithText(ElevatedButton, 'Next');

    // ── Required-field validation, every step ──
    await _case('AG-REG-02', () async {
      final msgs = <String, bool>{};
      Future<void> expectMsg(String m) async {
        await _tap(t, find.byType(ElevatedButton).last);
        msgs[m] = await _waitFor(t, find.text(m), timeout: const Duration(seconds: 4));
        await _settle(t, 4500); // let the snackbar clear
      }
      await expectMsg('Please enter your name');
      await t.enterText(find.widgetWithText(TextField, 'Full Name *'), 'Sim Agent Two');
      await expectMsg('Please select date of birth');
      await _tap(t, find.text('Date of Birth *'));
      await _waitFor(t, find.text('OK'));
      await t.tap(find.text('OK'));
      await _settle(t, 800);
      await expectMsg('Please select gender');
      await _tap(t, find.text('Female'));
      await _tap(t, next);
      await _settle(t, 1200);
      await expectMsg('Select at least one language');
      await _tap(t, find.text('Hindi'));
      await expectMsg('Select at least one skill');
      await _tap(t, find.text('Vedic'));
      await _tap(t, next);
      await _settle(t, 1200);
      await expectMsg('Please upload a profile photo');
      final missing = msgs.entries.where((e) => !e.value).map((e) => e.key).toList();
      _result('AG-REG-02', missing.isEmpty, 'each required field blocks Next/Submit with its own message (${msgs.length} checked); missing: ${missing.isEmpty ? 'none' : missing.join(', ')}');
    });

    // ── Photo (fake picker) + About Me ──
    await _case('AG-REG-03', () async {
      await _tap(t, find.text('Profile Picture *'));
      final sheet = await _waitFor(t, find.text('Choose from Gallery'), timeout: const Duration(seconds: 5));
      if (!sheet) {
        await t.tap(find.byIcon(Icons.photo_library).first, warnIfMissed: false);
      } else {
        await t.tap(find.text('Choose from Gallery'));
      }
      await _settle(t, 1500);
      final shown = find.byType(Image).evaluate().isNotEmpty;
      _result('AG-REG-03', sheet && shown, 'photo options sheet shown=$sheet (Gallery / Take Photo); picked image previewed in the form=$shown (OS picker replaced by a fake; permission prompts need a device)');
    });

    // ── Network failure on submit, then retry ──
    await _case('AG-REG-04', () async {
      final about = find.byWidgetPredicate((w) => w is TextField && w.controller != null && w.maxLength == 200);
      await t.enterText(about.first, 'Ten years of Vedic practice');
      await chaos('down', only: '/api/hirings/apply');
      final submit = find.widgetWithText(ElevatedButton, 'Submit Application');
      await _tap(t, submit);
      await _settle(t, 4000);
      final stayed = submit.evaluate().isNotEmpty;
      final kept = find.textContaining('Ten years of Vedic practice').evaluate().isNotEmpty;
      await chaos('ok');
      await _settle(t, 4000);
      await _tap(t, submit);
      final done = await _waitFor(t, find.textContaining(RegExp('My Application|Application Progress|Token', caseSensitive: false)), timeout: const Duration(seconds: 25));
      _result('AG-REG-04', stayed && kept && done, 'network down on submit → stayed on the form=$stayed, About Me kept=$kept; retry → application submitted and dashboard shown=$done${done ? '' : '; screen: ${_screen()}'}');
    });

    // ── Status load failure ──
    await _case('AG-DSH-02', () async {
      await chaos('500', only: '/api/hirings/status');
      await t.drag(find.byType(Scrollable).first, const Offset(0, 400));
      await _settle(t, 3500);
      final err = find.text('Could not load status').evaluate().isNotEmpty;
      final retry = find.text('Retry').evaluate().isNotEmpty;
      await chaos('ok');
      if (retry) await _tap(t, find.text('Retry'));
      final back = await _waitFor(t, find.textContaining(RegExp('My Application|Application Progress|Token', caseSensitive: false)), timeout: const Duration(seconds: 15));
      _result('AG-DSH-02', err && retry && back, 'status API 500 → "Could not load status" with Retry=${err && retry}; Retry after recovery → dashboard back=$back${err ? '' : '; screen: ${_screen()}'}');
    });

    // ── FAQ and Important Contacts ──
    await _case('AG-SUP-03', () async {
      final scaffold = t.state<ScaffoldState>(find.byType(Scaffold).first);
      scaffold.openDrawer();
      await _settle(t, 800);
      await _tap(t, find.text('FAQ'));
      final faq = await _waitFor(t, find.textContaining('How long does the selection process take'), timeout: const Duration(seconds: 5));
      Navigator.of(t.element(find.textContaining('How long does the selection process take').first)).maybePop();
      await _settle(t, 800);
      scaffold.openDrawer();
      await _settle(t, 800);
      await _tap(t, find.text('Important Contacts'));
      final contacts = await _waitFor(t, find.textContaining(RegExp('@grahvarta.com|Email Support', caseSensitive: false)), timeout: const Duration(seconds: 5));
      Navigator.of(t.element(find.text('Important Contacts').last)).maybePop();
      await _settle(t, 800);
      _result('AG-SUP-03', faq && contacts, 'drawer → FAQ opens with answers=$faq; Important Contacts lists support contact=$contacts');
    });

    // ── Logout ──
    await _case('AG-OUT-01', () async {
      t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await _settle(t, 800);
      await _tap(t, find.text('Logout'));
      await _waitFor(t, find.text('Are you sure you want to logout?'));
      await t.tap(find.widgetWithText(TextButton, 'Logout').last);
      final back = await _waitFor(t, find.text('Enter your mobile number and email'), timeout: const Duration(seconds: 8));
      final saved = (await SharedPreferences.getInstance()).getString('agent_phone');
      _result('AG-OUT-01', back && saved == null, 'Logout → confirm → mobile/email screen=$back; saved session cleared (relaunch won\'t open the dashboard)=${saved == null}');
    });
  });
}
