import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grahvarta/widgets/palm/palm_widgets.dart';
import 'package:grahvarta/widgets/palm/palm_capture_screen.dart';

void main() {
  setUp(() {});
  testWidgets('palm request card and guided screens fit a small phone', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 700 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var asked = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: PalmRequestCard(sides: 'both', onRespond: () => asked = true)))));
    expect(find.text('Your astrologer asked for photos of both your palms. We\'ll guide you through it.'), findsOneWidget);
    await tester.tap(find.text('Take palm photos'));
    expect(asked, isTrue);

    await tester.pumpWidget(const MaterialApp(home: PalmCaptureScreen(sides: ['left', 'right'])));
    await tester.pumpAndSettle();
    expect(find.text('Left palm · 1 of 2'), findsOneWidget);
    expect(find.text('Open camera'), findsOneWidget);
    expect(find.text('Good, even light'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: PalmRequestCard(sides: 'right')))));
    expect(find.text('You asked for a photo of their right palm.'), findsOneWidget);
  });
}
