import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:grahvarta_astrology/widgets/palm/palm_reading_draft.dart';
import 'package:grahvarta_astrology/widgets/palm/palm_widgets.dart';

const _hands = [
  {'side': 'left', 'i': {'u': '/uploads/a.bin', 'k': 'k', 'n': 'n', 'm': 'image/jpeg'}},
  {'side': 'right', 'i': {'u': '/uploads/b.bin', 'k': 'k', 'n': 'n', 'm': 'image/jpeg'}},
];

Future<Uint8List> _fakePhoto(Map<String, dynamic> _) async => Uint8List.fromList(List.filled(64, 7));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Secure storage has no platform in tests: no token.
  const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(storage, (_) async => null);

  String? clipboard;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String?;
    return null;
  });

  Future<void> open(WidgetTester tester, {void Function(String)? onUse}) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(
        onPressed: () => Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => PalmReadingDraftScreen(
          hands: _hands.map((h) => Map<String, dynamic>.from(h)).toList(),
          userName: 'Priya Sharma',
          onUse: onUse,
          loadImage: _fakePhoto,
        ))),
        child: const Text('open'),
      ))),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
  }

  testWidgets('drafts a reading, copies it and puts it in the message box', (tester) async {
    Map<String, dynamic>? sent;
    String? used;
    await http.runWithClient(() async {
      await open(tester, onUse: (t) => used = t);
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(sent!['images'], hasLength(2));
      expect((sent!['images'] as List).map((e) => e['side']), ['left', 'right']);
      expect(sent!['name'], 'Priya');
      expect(find.textContaining('Heart line'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('palm-draft-text')), 'Heart line\nEdited by the astrologer.');
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(clipboard, 'Heart line\nEdited by the astrologer.');
      expect(find.text('Palm reading copied'), findsOneWidget);

      await tester.tap(find.text('Use in message'));
      await tester.pumpAndSettle();
      expect(used, 'Heart line\nEdited by the astrologer.');
      expect(find.byType(PalmReadingDraftScreen), findsNothing);
    }, () => MockClient((req) async {
      expect(req.url.path, '/api/astrologers/me/palm-reading');
      sent = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'success': true, 'data': {'text': 'Hand shape\nA square palm.\n\nHeart line\nWarm and loyal.'}}), 200);
    }));
  });

  testWidgets('shows the server message and retries', (tester) async {
    var calls = 0;
    await http.runWithClient(() async {
      await open(tester);
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.text('Palm reading drafts are not available right now'), findsOneWidget);
      expect(find.text('Use in message'), findsNothing);

      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Warm and loyal'), findsOneWidget);
      // Opened from history (no message box): copy only.
      expect(find.text('Use in message'), findsNothing);
      expect(find.text('Copy'), findsOneWidget);
    }, () => MockClient((req) async {
      calls++;
      if (calls == 1) return http.Response(jsonEncode({'success': false, 'message': 'Palm reading drafts are not available right now'}), 503);
      return http.Response(jsonEncode({'success': true, 'data': {'text': 'Heart line\nWarm and loyal.'}}), 200);
    }));
  });

  testWidgets('palm photos card shows Draft reading only for photos the user sent', (tester) async {
    List<Map<String, dynamic>>? drafted;
    final content = jsonEncode({'h': _hands});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      PalmPhotosCard.fromContent(content, onDraft: (h) => drafted = h)!,
      PalmPhotosCard.fromContent(content, fromMe: true, onDraft: (h) => drafted = h)!,
    ]))));
    expect(find.byKey(const Key('palm-draft-button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('palm-draft-button')));
    expect(drafted, hasLength(2));
  });
}
