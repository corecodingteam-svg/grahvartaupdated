import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grahvarta_astrology/widgets/tarot/tarot_draw_screen.dart';
import 'package:grahvarta_astrology/widgets/tarot/tarot_widgets.dart';

void main() {
  testWidgets('astrologer draws a 3-card spread and shares it with meanings', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    TarotReading? shared;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => Scaffold(body: Center(child: TextButton(
      onPressed: () async => shared = await TarotDrawScreen.open(ctx, userName: 'Priya'),
      child: const Text('open'),
    ))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300))); // deck asset
    await tester.pumpAndSettle();

    await tester.tap(find.text('3'));
    await tester.tap(find.text('Career'));
    await tester.pump();
    await tester.tap(find.text('Shuffle the deck'));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.text('Pick 3 more cards'), findsOneWidget);
    final backs = find.descendant(of: find.byType(GridView), matching: find.byType(TarotCardBack));
    for (final i in [1, 8, 15]) {
      await tester.tap(backs.at(i));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Tap each card to turn it over'), findsOneWidget);
    await tester.tap(find.text('Turn all cards'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Share with Priya'));
    await tester.pumpAndSettle();

    expect(shared, isNotNull);
    expect(shared!.topic, 'Career');
    expect(shared!.cards.map((c) => c.position), ['Past', 'Present', 'Future']);
    expect(shared!.cards.every((c) => c.meaning.length > 30 && c.name.isNotEmpty), isTrue);
    // round trip through the chat payload
    final back = TarotReading.parse(shared!.toPayload());
    expect(back!.cards.map((c) => c.name), shared!.cards.map((c) => c.name));
  });
}
