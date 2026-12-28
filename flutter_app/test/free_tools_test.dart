import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:grahvarta/screens/tools/blog_screens.dart';
import 'package:grahvarta/screens/tools/calendar_screens.dart';
import 'package:grahvarta/screens/tools/free_tools_section.dart';
import 'package:grahvarta/screens/tools/love_vastu_screens.dart';
import 'package:grahvarta/screens/tools/numerology_screen.dart';
import 'package:grahvarta/screens/tools/tarot_tool_screen.dart';
import 'package:grahvarta/theme/app_theme.dart';

/// Stand-in for grahvarta.com/web-api: good answers, or every call failing.
MockClient _server({bool fail = false}) => MockClient((req) async {
      if (fail) return http.Response('{"error":"API key not valid"}', 502);
      final path = req.url.path.replaceFirst('/web-api/', '');
      final body = switch (path) {
        'panchang' => {'tithi': 'Shukla Saptami', 'nakshatra': 'Uttara Bhadrapada', 'yoga': 'Siddhi', 'karana': 'Vanija',
            'sunrise': '07:10 AM', 'sunset': '05:36 PM', 'rahuKaal': '04:15 PM – 05:36 PM', 'abhijitMuhurat': '12:02 PM – 12:44 PM',
            'dayQuality': 'Good for starting studies and travel.'},
        'muhurat' => {'categories': [{'slug': 'marriage', 'dates': [{'date': 'Jan 16, 2027', 'day': 'Saturday', 'time': '07:15 PM – 11:40 PM'}]}]},
        'numerology' => {'lifePath': 3, 'destiny': 11, 'lifePathMeaning': 'A bright, creative path for Priya.', 'destinyMeaning': 'An intuitive guide.',
            'compatibleNumbers': [1, 5], 'luckyColor': 'Yellow', 'luckyDay': 'Thursday', 'advice': 'Write every morning.'},
        'love-calculator' => {'score': 82, 'interpretation': 'Asha and Ravi spark easily.', 'strengths': ['Humour', 'Trust'], 'tip': 'Plan a surprise.'},
        'vastu' => {'score': 74, 'assessment': 'A North-East entrance is welcoming.', 'suggestions': ['Keep the entrance bright', 'b', 'c', 'd'], 'remedies': ['Place a tulsi plant', 'y', 'z']},
        'tarot' => {
            'cards': [for (final p in jsonDecode(req.body)['cards'] as List) {'position': p['position'], 'interpretation': 'Read for ${p['position']}.'}],
            'summary': 'The three cards point to steady growth.', 'advice': 'Take the first step this week.'},
        'blog' => {'articles': [
            {'slug': 'a', 'title': 'How Kundli Matching Works', 'category': 'Kundli', 'image': '', 'publishedDate': '2026-01-12', 'excerpt': 'x', 'body': ['Para one.', 'Para two.']},
            {'slug': 'b', 'title': 'Reading the Moon Sign', 'category': 'Vedic Astrology', 'image': '', 'publishedDate': '2026-02-01', 'excerpt': 'y', 'body': ['Moon text.']},
          ]},
        _ => {'error': 'unknown'},
      };
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });

Future<void> _open(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(360 * 3, 720 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.darkTheme, home: screen));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 80)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home card lists the seven tools', (tester) async {
    await _open(tester, const Scaffold(body: HomeFreeTools()));
    for (final t in ['Panchang', 'Tarot', 'Numerology', 'Love Match', 'Subh Muhurat', 'Vastu', 'Blog']) {
      expect(find.text(t), findsOneWidget);
    }
  });

  for (final fail in [false, true]) {
    final label = fail ? 'server down' : 'server up';

    testWidgets('panchang ($label)', (tester) async {
      await http.runWithClient(() async {
        await _open(tester, const PanchangScreen());
        await _settle(tester);
        expect(find.text(fail ? 'Try again' : 'Shukla Saptami'), findsOneWidget);
      }, () => _server(fail: fail));
    });

    testWidgets('muhurat ($label)', (tester) async {
      await http.runWithClient(() async {
        await _open(tester, const MuhuratScreen());
        await _settle(tester);
        expect(find.text('Griha Pravesh'), findsOneWidget); // event list shows either way
        expect(find.text('07:15 PM – 11:40 PM'), fail ? findsNothing : findsOneWidget);
      }, () => _server(fail: fail));
    });

    testWidgets('numerology ($label)', (tester) async {
      await http.runWithClient(() async {
        await _open(tester, const NumerologyScreen());
        await tester.enterText(find.byType(TextField), 'Priya');
        await tester.tap(find.text('Select your date of birth'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Calculate my numbers'));
        await _settle(tester);
        expect(find.text('Life Path'), findsOneWidget);
        if (fail) {
          await tester.scrollUntilVisible(find.textContaining('general meaning of each number'), 200, scrollable: find.byType(Scrollable).first);
        } else {
          expect(find.text('A bright, creative path for Priya.'), findsOneWidget);
          await tester.scrollUntilVisible(find.text('Yellow'), 200, scrollable: find.byType(Scrollable).first);
        }
      }, () => _server(fail: fail));
    });

    testWidgets('love calculator ($label)', (tester) async {
      await http.runWithClient(() async {
        await _open(tester, const LoveCalculatorScreen());
        await tester.enterText(find.byType(TextField).first, 'Asha');
        await tester.enterText(find.byType(TextField).last, 'Ravi');
        await tester.tap(find.text('Calculate love match'));
        await _settle(tester);
        await tester.scrollUntilVisible(find.text(fail ? 'Try again' : '82%'), 200, scrollable: find.byType(Scrollable).first);
      }, () => _server(fail: fail));
    });

    testWidgets('vastu ($label)', (tester) async {
      await http.runWithClient(() async {
        await _open(tester, const VastuScreen());
        await tester.scrollUntilVisible(find.textContaining('What a home Vastu review'), 200, scrollable: find.byType(Scrollable).first);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Office'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Office'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Check my office'));
        await tester.tap(find.text('Check my office'));
        await _settle(tester);
        if (fail) {
          await tester.scrollUntilVisible(find.text('Try again'), 200, scrollable: find.byType(Scrollable).first);
        } else {
          await tester.scrollUntilVisible(find.text('Place a tulsi plant'), 200, scrollable: find.byType(Scrollable).first);
          expect(find.text('74'), findsOneWidget);
          expect(find.text('Place a tulsi plant'), findsOneWidget);
        }
      }, () => _server(fail: fail));
    });

    testWidgets('blog ($label)', (tester) async {
      await http.runWithClient(() async {
        await _open(tester, const BlogListScreen());
        await _settle(tester);
        if (fail) {
          expect(find.text('Try again'), findsOneWidget);
          return;
        }
        expect(find.text('Reading the Moon Sign'), findsOneWidget);
        await tester.ensureVisible(find.text('Kundli'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kundli'));
        await tester.pumpAndSettle();
        expect(find.text('Reading the Moon Sign'), findsNothing);
        await tester.tap(find.text('How Kundli Matching Works'));
        await tester.pumpAndSettle();
        expect(find.byType(BlogArticleScreen), findsOneWidget);
        expect(find.text('Para two.'), findsOneWidget);
      }, () => _server(fail: fail));
    });

    testWidgets('tarot: pick three cards and read them ($label)', (tester) async {
      await http.runWithClient(() async {
        await _open(tester, const TarotToolScreen());
        await _settle(tester);
        await tester.tap(find.text('Career reading'));
        await _settle(tester);
        for (final i in [0, 4, 8]) {
          await tester.tap(find.byKey(ValueKey('tarot-slot-$i')));
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 2));
        await _settle(tester);
        expect(find.text('CURRENT PATH'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('LIKELY OUTCOME'), 200, scrollable: find.byType(Scrollable).first);
        await tester.scrollUntilVisible(find.text('Draw again'), 200, scrollable: find.byType(Scrollable).first);
        if (fail) {
          expect(find.textContaining('each card’s meaning is shown above'), findsOneWidget);
        } else {
          expect(find.text('The three cards point to steady growth.'), findsOneWidget);
          await tester.scrollUntilVisible(find.text('Read for Hidden Challenge.'), -200, scrollable: find.byType(Scrollable).first);
        }
      }, () => _server(fail: fail));
    });
  }
}
