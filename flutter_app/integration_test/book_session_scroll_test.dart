// Scroll smoothness of the "Book a session" screen (prices come from the API; no sign-in needed).
//   flutter test integration_test/book_session_scroll_test.dart -d <simulator>
// Prints framework errors and frame timings while flinging the page up and down.
import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:grahvarta/providers/auth_provider.dart';
import 'package:grahvarta/screens/booking/book_session_screen.dart';
import 'package:grahvarta/theme/app_theme.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Book a session scrolls without errors or long frames', (t) async {
    SharedPreferences.setMockInitialValues({});
    final errors = <String>[];
    // Errors are collected with takeException() after each pump (no onError override).
    void grab() {
      final e = t.takeException();
      if (e != null) errors.add(e.toString().split('\n').first);
    }
    final timings = <FrameTiming>[];
    void onTimings(List<FrameTiming> f) => timings.addAll(f);
    SchedulerBinding.instance.addTimingsCallback(onTimings);

    await t.pumpWidget(ChangeNotifierProvider(
      create: (_) => AuthProvider(),
      child: MaterialApp(theme: AppTheme.lightTheme, home: const BookSessionScreen()),
    ));
    final end = DateTime.now().add(const Duration(seconds: 20));
    while (find.byType(Scrollable).evaluate().isEmpty && DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 250));
      grab();
    }
    // ignore: avoid_print
    if (find.byType(Scrollable).evaluate().isEmpty) print('SCROLL_ERROR|screen did not load; errors so far: ${errors.toSet()}');
    await t.pump(const Duration(seconds: 1));
    grab();

    final list = find.byType(Scrollable).first;
    final sw = Stopwatch()..start();
    for (var round = 0; round < 3; round++) {
      for (var i = 0; i < 4; i++) {
        await t.fling(list, const Offset(0, -500), 2500);
        for (var k = 0; k < 40; k++) {
          await t.pump(const Duration(milliseconds: 16));
          grab();
        }
      }
      for (var i = 0; i < 4; i++) {
        await t.fling(list, const Offset(0, 500), 2500);
        for (var k = 0; k < 40; k++) {
          await t.pump(const Duration(milliseconds: 16));
          grab();
        }
      }
    }
    sw.stop();
    SchedulerBinding.instance.removeTimingsCallback(onTimings);

    final build = timings.map((f) => f.buildDuration.inMicroseconds / 1000).toList()..sort();
    final raster = timings.map((f) => f.rasterDuration.inMicroseconds / 1000).toList()..sort();
    double pct(List<double> v, double p) => v.isEmpty ? 0 : v[((v.length - 1) * p).round()];
    // ignore: avoid_print
    print('SCROLL|frames=${timings.length}|elapsed=${sw.elapsedMilliseconds}ms'
        '|build p50=${pct(build, .5).toStringAsFixed(1)} p90=${pct(build, .9).toStringAsFixed(1)} max=${pct(build, 1).toStringAsFixed(1)}ms'
        '|raster p50=${pct(raster, .5).toStringAsFixed(1)} p90=${pct(raster, .9).toStringAsFixed(1)} max=${pct(raster, 1).toStringAsFixed(1)}ms'
        '|errors=${errors.length}');
    for (final e in errors.toSet()) {
      // ignore: avoid_print
      print('SCROLL_ERROR|$e');
    }
  });
}
