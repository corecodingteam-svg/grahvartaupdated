// Instrumented smoothness test for the astrologer app's onboarding screen.
// Run on a simulator/device:  flutter test integration_test/onboarding_smoothness_test.dart -d <device>
//
// Checks, while dragging page-to-page in small steps like a finger would:
//  1. no layout jump — icon and title sit at the same position on every page
//  2. no flicker — the outgoing page fades out and the incoming page fades in
//     steadily; nothing snaps back to invisible mid-swipe
//  3. frame timing during the swipes
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:grahvarta_astrology/theme/app_theme.dart';
import 'package:grahvarta_astrology/screens/onboarding/onboarding_screen.dart';

const _icons = ['🔮', '💬', '💰'];
const _titles = ['Share Your\nCosmic Wisdom', 'Connect &\nConsult Instantly', 'Grow Your\nAstrology Career'];

/// Opacity the user actually sees for [f]: product of every Opacity /
/// FadeTransition above it (0 when the widget isn't built).
double _visibleOpacity(WidgetTester t, Finder f) {
  if (f.evaluate().isEmpty) return 0;
  double o = 1;
  f.evaluate().first.visitAncestorElements((e) {
    final w = e.widget;
    if (w is Opacity) o *= w.opacity;
    if (w is FadeTransition) o *= w.opacity.value;
    return true;
  });
  return o;
}

Future<Map<String, dynamic>> _measure(WidgetTester tester, Widget screen, String label) async {
  await tester.pumpWidget(MaterialApp(theme: AppTheme.darkTheme, home: screen));
  await tester.pump(const Duration(milliseconds: 800)); // entrance animation
  await tester.pump(const Duration(milliseconds: 800));

  final timings = <FrameTiming>[];
  void onTimings(List<FrameTiming> t) => timings.addAll(t);
  SchedulerBinding.instance.addTimingsCallback(onTimings);

  final iconY = <double>[], titleY = <double>[];
  final flickers = <String>[];
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;

  for (var page = 0; page < _icons.length; page++) {
    iconY.add(tester.getCenter(find.text(_icons[page]).first).dy);
    titleY.add(tester.getTopLeft(find.text(_titles[page]).first).dy);
    if (page == _icons.length - 1) break;

    // Drag to the next page in 24 small steps (~60 fps finger movement)
    final g = await tester.startGesture(Offset(width * 0.85, 420));
    double prevOut = _visibleOpacity(tester, find.text(_icons[page]));
    double prevIn = _visibleOpacity(tester, find.text(_icons[page + 1]));
    double maxIn = prevIn;
    for (var step = 1; step <= 24; step++) {
      await g.moveBy(Offset(-width * 0.7 / 24, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await Future<void>.delayed(const Duration(milliseconds: 16)); // real time, so it can be filmed
      final out = _visibleOpacity(tester, find.text(_icons[page]));
      final inc = _visibleOpacity(tester, find.text(_icons[page + 1]));
      if (out > prevOut + 0.15) flickers.add('page ${page + 1} jumped brighter while leaving (${prevOut.toStringAsFixed(2)}→${out.toStringAsFixed(2)}) at step $step');
      if (inc < maxIn - 0.3) flickers.add('page ${page + 2} vanished mid-swipe (${maxIn.toStringAsFixed(2)}→${inc.toStringAsFixed(2)}) at step $step');
      if (inc > maxIn) maxIn = inc;
      prevOut = out; prevIn = inc;
    }
    await g.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700)); // let any page-change animation finish
    await tester.pump(const Duration(milliseconds: 700));
  }
  SchedulerBinding.instance.removeTimingsCallback(onTimings);

  final ms = timings.map((t) => t.totalSpan.inMicroseconds / 1000).toList()..sort();
  double pct(double p) => ms.isEmpty ? 0 : ms[((ms.length - 1) * p).round()];
  final iconJump = iconY.reduce((a, b) => a > b ? a : b) - iconY.reduce((a, b) => a < b ? a : b);
  final titleJump = titleY.reduce((a, b) => a > b ? a : b) - titleY.reduce((a, b) => a < b ? a : b);
  final r = {
    'label': label,
    'iconJumpPx': iconJump,
    'titleJumpPx': titleJump,
    'flickers': flickers,
    'frames': ms.length,
    'p50ms': pct(0.5),
    'p90ms': pct(0.9),
    'over16ms': ms.where((m) => m > 16.7).length,
  };
  // ignore: avoid_print
  print('RESULT ${r['label']}: icon jump ${iconJump.toStringAsFixed(1)}px, title jump ${titleJump.toStringAsFixed(1)}px, '
      'flicker events ${flickers.length}${flickers.isEmpty ? '' : ' (${flickers.first})'}, '
      'frames ${r['frames']}, median ${pct(0.5).toStringAsFixed(1)}ms, p90 ${pct(0.9).toStringAsFixed(1)}ms, >16.7ms ${r['over16ms']}');
  return r;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('NEW onboarding — no layout jump, no flicker', (tester) async {
    final r = await _measure(tester, const OnboardingScreen(), 'NEW');
    expect(r['iconJumpPx'] as double, lessThan(1.0), reason: 'icon moves between pages');
    expect(r['titleJumpPx'] as double, lessThan(1.0), reason: 'title moves between pages');
    expect(r['flickers'] as List, isEmpty, reason: 'content flickers while swiping');
  });
}
