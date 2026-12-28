// Palmistry in chat. The astrologer asks for palm photos and the user sends them from a
// guided camera screen (palm_capture_screen.dart, user app). Both travel as encrypted
// chat messages:
//   request: {'t': 'palm_req', 's': 'both' | 'left' | 'right'}
//   photos:  {'t': 'palm', 'h': [{'side': 'left'|'right', 'i': <encrypted image payload>}]}
// The image payload is the same one chat photos use ({'t':'image','u','k','n','m'}).
//
// SAME FILE in flutter_app/lib/widgets/palm/ and astrologer_app/lib/widgets/palm/
// (each app has its own EncryptedImage with the same constructor). The websites:
// grahvarta-web/src/components/palm and astrologer-portal/src/components/palm.

import 'dart:convert';
import 'package:flutter/material.dart';
import '../encrypted_image.dart';

const palmAccent = Color(0xFFB4562D);

List<String> palmSides(String? s) => s == 'left' ? const ['left'] : s == 'right' ? const ['right'] : const ['left', 'right'];
String palmSideLabel(String side) => side == 'left' ? 'Left palm' : 'Right palm';
/// 'photos of both your palms' / 'a photo of your left palm' ([whose] = 'your' | 'their').
String palmRequestPhrase(String? s, String whose) => s == 'left' || s == 'right' ? 'a photo of $whose $s palm' : 'photos of both $whose palms';

/// A palm icon; [left] mirrors it.
class PalmIcon extends StatelessWidget {
  final bool left;
  final double size;
  final Color color;
  const PalmIcon({super.key, required this.left, this.size = 28, this.color = palmAccent});
  @override
  Widget build(BuildContext context) => Transform.flip(flipX: !left, child: Icon(Icons.front_hand_outlined, size: size, color: color));
}

/// The palm photos a user sent, each labelled with its hand. Tap a photo to open it.
class PalmPhotosCard extends StatelessWidget {
  final List<Map<String, dynamic>> hands; // [{'side', 'i'}]
  final bool fromMe;
  /// Shows a "Draft reading" button (astrologer side) when set.
  final void Function(List<Map<String, dynamic>> hands)? onDraft;
  const PalmPhotosCard({super.key, required this.hands, this.fromMe = false, this.onDraft});

  static PalmPhotosCard? fromContent(String content, {bool fromMe = false, void Function(List<Map<String, dynamic>> hands)? onDraft}) {
    try {
      final m = jsonDecode(content) as Map;
      final hands = (m['h'] as List).map((e) => Map<String, dynamic>.from(e as Map)).where((e) => e['i'] is Map).toList();
      return hands.isEmpty ? null : PalmPhotosCard(hands: hands, fromMe: fromMe, onDraft: onDraft);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = hands.length == 1 ? 200.0 : 122.0;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palmAccent.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const PalmIcon(left: false, size: 16),
          const SizedBox(width: 6),
          Text(fromMe ? 'Palm photos sent' : 'Palm photos', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        ]),
        const SizedBox(height: 8),
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < hands.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Column(mainAxisSize: MainAxisSize.min, children: [
              EncryptedImage(payloadJson: jsonEncode(hands[i]['i']), width: w, height: w * 1.25, borderRadius: BorderRadius.circular(12)),
              const SizedBox(height: 4),
              Text(palmSideLabel('${hands[i]['side']}'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: palmAccent)),
            ]),
          ],
        ]),
        if (onDraft != null && !fromMe) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('palm-draft-button'),
            onPressed: () => onDraft!(hands),
            style: OutlinedButton.styleFrom(
              foregroundColor: palmAccent,
              side: BorderSide(color: palmAccent.withValues(alpha: 0.5)),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.auto_awesome, size: 16),
            label: const Text('Draft reading'),
          ),
        ],
      ]),
    );
  }
}

/// The astrologer's request for palm photos. On the user's side [onRespond] shows
/// a "Take palm photos" button; the astrologer just sees what they asked for.
class PalmRequestCard extends StatelessWidget {
  final String? sides;
  final VoidCallback? onRespond;
  const PalmRequestCard({super.key, required this.sides, this.onRespond});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palmAccent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palmAccent.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          for (final s in palmSides(sides)) Padding(padding: const EdgeInsets.only(right: 2), child: PalmIcon(left: s == 'left', size: 22)),
          const SizedBox(width: 6),
          const Expanded(child: Text('Palm reading', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
        ]),
        const SizedBox(height: 6),
        Text(onRespond != null
                ? 'Your astrologer asked for ${palmRequestPhrase(sides, 'your')}. We\'ll guide you through it.'
                : 'You asked for ${palmRequestPhrase(sides, 'their')}.',
            style: const TextStyle(fontSize: 12.5, height: 1.35)),
        if (onRespond != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: palmAccent, foregroundColor: Colors.white),
              onPressed: onRespond,
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: const Text('Take palm photos'),
            ),
          ),
        ],
      ]),
    );
  }
}
