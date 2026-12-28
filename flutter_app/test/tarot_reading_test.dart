import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grahvarta/widgets/tarot/tarot_widgets.dart';

Map<String, dynamic> _card(String name, String pos, {bool rev = false, String? suit}) => {
      'id': name.toLowerCase(), 'n': name, 'a': suit == null ? 'major' : 'minor', if (suit != null) 's': suit,
      'u': 'VII', 'k': 'Determination, victory, control', 'h': suit == null ? null : 'Cups (Water): emotions',
      'm': 'Drive and focus win the day. Pull conflicting forces in one direction and you will move forward fast.',
      'p': pos, 'v': rev,
    }..removeWhere((_, v) => v == null);

void main() {
  for (final count in [1, 3, 7]) {
    testWidgets('user opens a $count-card reading from the chat card', (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 740 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final positions = tarotPositions(count);
      final reading = TarotReading.parse({
        'q': 'Will the new job work out?',
        'c': [for (var i = 0; i < count; i++) _card(i.isEven ? 'The Chariot' : 'Queen of Cups', positions[i], rev: i == 1, suit: i.isEven ? null : 'cups')],
      })!;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: TarotChatCard(reading: reading)))));
      expect(find.text('Your tarot reading'), findsOneWidget);
      await tester.tap(find.byType(TarotChatCard));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.byType(TarotReadingScreen), findsOneWidget);
      expect(find.text(positions.first.toUpperCase()), findsWidgets);
    });
  }
}
