// Tarot readings in chat: the astrologer draws cards (tarot_draw_screen.dart in the
// astrologer app) and the spread is sent as an encrypted chat message
//   {'t': 'tarot', 'r': {'q': topic?, 'c': [card, ...]}}
// where each card carries everything needed to show it (so the user's app and the
// website need no deck of their own):
//   {'id', 'n' name, 'a' 'major'|'minor', 's' suit?, 'u' numeral, 'k' keywords,
//    'h' suit theme?, 'm' meaning shown, 'p' position, 'v' reversed}
//
// SAME FILE in astrologer_app/lib/widgets/tarot/ and flutter_app/lib/widgets/tarot/.
// The websites draw the same cards in astrologer-portal/src/components/tarot and
// grahvarta-web/src/components/tarot. Only Flutter/Material is used, no app theme.

import 'dart:math' as math;
import 'package:flutter/material.dart';

class TarotCard {
  final String id, name, arcana, numeral, keywords, meaning, position;
  final String? suit, theme;
  final bool reversed;
  const TarotCard({
    required this.id, required this.name, required this.arcana, required this.numeral,
    required this.keywords, required this.meaning, required this.position,
    this.suit, this.theme, this.reversed = false,
  });

  factory TarotCard.fromPayload(Map m) => TarotCard(
        id: '${m['id'] ?? ''}', name: '${m['n'] ?? ''}', arcana: '${m['a'] ?? 'major'}',
        suit: m['s'] as String?, numeral: '${m['u'] ?? ''}', keywords: '${m['k'] ?? ''}',
        theme: m['h'] as String?, meaning: '${m['m'] ?? ''}', position: '${m['p'] ?? ''}',
        reversed: m['v'] == true,
      );

  Map<String, dynamic> toPayload() => {
        'id': id, 'n': name, 'a': arcana, if (suit != null) 's': suit, 'u': numeral, 'k': keywords,
        if (theme != null) 'h': theme, 'm': meaning, 'p': position, 'v': reversed,
      };
}

class TarotReading {
  final String? topic;
  final List<TarotCard> cards;
  const TarotReading({this.topic, required this.cards});

  /// From the 'r' part of a chat payload, or its JSON string. Null if unreadable.
  static TarotReading? parse(Object? r) {
    try {
      final m = r is Map ? r : null;
      if (m == null) return null;
      final cards = (m['c'] as List).map((c) => TarotCard.fromPayload(c as Map)).toList();
      if (cards.isEmpty) return null;
      final q = (m['q'] as String?)?.trim();
      return TarotReading(topic: q == null || q.isEmpty ? null : q, cards: cards);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toPayload() => {
        if (topic != null && topic!.isNotEmpty) 'q': topic,
        'c': cards.map((c) => c.toPayload()).toList(),
      };

  /// Plain-text version, for chats that are not end-to-end encrypted.
  String asText() {
    final b = StringBuffer('🔮 Tarot reading${topic != null ? ' · $topic' : ''}\n');
    for (final c in cards) {
      b.write('\n${c.position}: ${c.name}${c.reversed ? ' (reversed)' : ''}\n${c.meaning}\n');
    }
    return b.toString().trim();
  }
}

/// Positions for a spread of [count] cards.
List<String> tarotPositions(int count) {
  switch (count) {
    case 1: return const ['Your card'];
    case 2: return const ['Situation', 'Advice'];
    case 3: return const ['Past', 'Present', 'Future'];
    case 4: return const ['Situation', 'Challenge', 'Advice', 'Outcome'];
    case 5: return const ['Present situation', 'Challenge', 'Hidden influence', 'Advice', 'Likely outcome'];
    case 7: return const ['Past', 'Present', 'Hidden influences', 'Obstacles', 'Surroundings', 'Best course of action', 'Outcome'];
    default: return List.generate(count, (i) => 'Card ${i + 1}');
  }
}

// ── Card art ────────────────────────────────────────────────────────────────

const _gold = Color(0xFFE8C46A);

({List<Color> colors, IconData icon, String label}) _style(String arcana, String? suit) {
  switch (suit) {
    case 'wands': return (colors: const [Color(0xFFF08A3C), Color(0xFFB3261E)], icon: Icons.local_fire_department_rounded, label: 'WANDS');
    case 'cups': return (colors: const [Color(0xFF3FA7C9), Color(0xFF1E4E8C)], icon: Icons.wine_bar_rounded, label: 'CUPS');
    case 'swords': return (colors: const [Color(0xFF8A94B8), Color(0xFF353C66)], icon: Icons.air_rounded, label: 'SWORDS');
    case 'pentacles': return (colors: const [Color(0xFF6DAF5F), Color(0xFF2F5D33)], icon: Icons.star_outline_rounded, label: 'PENTACLES');
  }
  return (colors: const [Color(0xFF5B3A9E), Color(0xFF241447)], icon: Icons.auto_awesome, label: 'MAJOR ARCANA');
}

/// Face of a card. [width] sets the size; height is 1.6 × width.
class TarotCardFace extends StatelessWidget {
  final TarotCard card;
  final double width;
  const TarotCardFace({super.key, required this.card, this.width = 120});

  @override
  Widget build(BuildContext context) {
    final s = _style(card.arcana, card.suit);
    final w = width, h = width * 1.6;
    final small = w < 90;
    return Container(
      width: w, height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(w * 0.09),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: s.colors),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Stack(children: [
        Positioned.fill(child: Container(
          margin: EdgeInsets.all(w * 0.045),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(w * 0.06),
            border: Border.all(color: _gold.withValues(alpha: 0.8), width: small ? 1 : 1.5),
          ),
        )),
        Positioned(top: h * 0.06, left: 0, right: 0, child: Text(card.numeral,
            textAlign: TextAlign.center,
            style: TextStyle(color: _gold, fontSize: w * 0.11, fontWeight: FontWeight.w700, letterSpacing: 2))),
        Center(child: Transform.rotate(
          angle: card.reversed ? math.pi : 0,
          child: Container(
            width: w * 0.5, height: w * 0.5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.12),
              border: Border.all(color: _gold.withValues(alpha: 0.7)),
            ),
            child: Icon(s.icon, color: Colors.white, size: w * 0.28),
          ),
        )),
        if (card.reversed && !small)
          Positioned(top: h * 0.15, right: w * 0.08, child: Container(
            padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: 1),
            decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(4)),
            child: Text('REVERSED', style: TextStyle(color: Colors.white70, fontSize: w * 0.06, fontWeight: FontWeight.w700)),
          )),
        Positioned(left: w * 0.045, right: w * 0.045, bottom: w * 0.045, child: Container(
          padding: EdgeInsets.symmetric(vertical: h * 0.035, horizontal: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(w * 0.06)),
          ),
          child: Text(card.name.toUpperCase(),
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: w * (small ? 0.075 : 0.068), fontWeight: FontWeight.w800, letterSpacing: 0.6, height: 1.2)),
        )),
      ]),
    );
  }
}

/// Back of a card.
class TarotCardBack extends StatelessWidget {
  final double width;
  final bool highlighted;
  const TarotCardBack({super.key, this.width = 120, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    final w = width, h = width * 1.6;
    return Container(
      width: w, height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(w * 0.09),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF2A1B54), Color(0xFF120B2B)]),
        border: Border.all(color: highlighted ? _gold : _gold.withValues(alpha: 0.55), width: highlighted ? 2.5 : 1.2),
        boxShadow: [BoxShadow(color: highlighted ? _gold.withValues(alpha: 0.5) : const Color(0x40000000), blurRadius: highlighted ? 14 : 6, offset: const Offset(0, 3))],
      ),
      child: CustomPaint(painter: _BackPainter()),
    );
  }
}

class _BackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Paint()..color = _gold.withValues(alpha: 0.55)..style = PaintingStyle.stroke..strokeWidth = 1;
    final r = size.width * 0.28;
    canvas.drawCircle(c, r, p);
    canvas.drawCircle(c, r * 0.62, p);
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * r * 0.62, c + Offset(math.cos(a), math.sin(a)) * r * 1.35, p);
    }
    final star = Paint()..color = _gold.withValues(alpha: 0.85);
    canvas.drawCircle(c, r * 0.16, star);
    final inset = size.width * 0.07;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(inset, inset, size.width - 2 * inset, size.height - 2 * inset), Radius.circular(size.width * 0.05)), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A card that turns over from its back to its face when [revealed] becomes true.
class TarotFlipCard extends StatelessWidget {
  final TarotCard card;
  final bool revealed;
  final double width;
  final Duration duration;
  const TarotFlipCard({super.key, required this.card, required this.revealed, this.width = 120, this.duration = const Duration(milliseconds: 650)});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: revealed ? 1 : 0),
      duration: duration,
      curve: Curves.easeInOutCubic,
      builder: (_, t, __) {
        final angle = t * math.pi;
        final showFace = angle > math.pi / 2;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()..setEntry(3, 2, 0.0012)..rotateY(angle)..scaleByDouble(1 + 0.08 * math.sin(angle), 1 + 0.08 * math.sin(angle), 1, 1),
          child: showFace
              ? Transform(alignment: Alignment.center, transform: Matrix4.identity()..rotateY(math.pi), child: TarotCardFace(card: card, width: width))
              : TarotCardBack(width: width),
        );
      },
    );
  }
}

// ── In chat ─────────────────────────────────────────────────────────────────

/// Chat bubble for a shared reading; tap opens [TarotReadingScreen].
class TarotChatCard extends StatelessWidget {
  final TarotReading reading;
  final bool fromMe;
  const TarotChatCard({super.key, required this.reading, this.fromMe = false});

  @override
  Widget build(BuildContext context) {
    final n = reading.cards.length;
    final shown = reading.cards.take(n > 5 ? 4 : 5).toList(); // room for "+N" on big spreads
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TarotReadingScreen(reading: reading))),
      child: Container(
        width: 260,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A1B54), Color(0xFF16102F)]),
          border: Border.all(color: _gold.withValues(alpha: 0.6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.auto_awesome, color: _gold, size: 16),
            const SizedBox(width: 6),
            Expanded(child: Text(fromMe ? 'Tarot reading shared' : 'Your tarot reading',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
          ]),
          const SizedBox(height: 2),
          Text('$n card${n == 1 ? '' : 's'}${reading.topic != null ? ' · ${reading.topic}' : ''}',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
          const SizedBox(height: 10),
          Row(children: [
            for (final c in shown) Padding(padding: const EdgeInsets.only(right: 6), child: TarotCardFace(card: c, width: 38)),
            if (n > shown.length) Text('+${n - shown.length}', style: const TextStyle(color: _gold, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          Text(reading.cards.map((c) => c.name).join(' · '),
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, height: 1.35)),
          const SizedBox(height: 8),
          const Row(children: [
            Text('Open reading', style: TextStyle(color: _gold, fontWeight: FontWeight.w700, fontSize: 12.5)),
            Icon(Icons.chevron_right_rounded, color: _gold, size: 18),
          ]),
        ]),
      ),
    );
  }
}

/// The whole reading: cards turn over one by one, then each card's meaning.
class TarotReadingScreen extends StatefulWidget {
  final TarotReading reading;
  const TarotReadingScreen({super.key, required this.reading});

  @override
  State<TarotReadingScreen> createState() => _TarotReadingScreenState();
}

class _TarotReadingScreenState extends State<TarotReadingScreen> {
  int _revealed = 0;

  @override
  void initState() {
    super.initState();
    _revealNext();
  }

  Future<void> _revealNext() async {
    for (var i = 0; i < widget.reading.cards.length; i++) {
      await Future.delayed(Duration(milliseconds: i == 0 ? 450 : 380));
      if (!mounted) return;
      setState(() => _revealed = i + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reading;
    final width = MediaQuery.of(context).size.width;
    final cardW = r.cards.length <= 3 ? math.min(104.0, (width - 64) / 3) : 78.0;
    return Scaffold(
      backgroundColor: const Color(0xFF120B2B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF120B2B),
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
        title: Text(r.topic != null ? 'Tarot · ${r.topic}' : 'Tarot reading'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 14, children: [
          for (var i = 0; i < r.cards.length; i++)
            Column(mainAxisSize: MainAxisSize.min, children: [
              TarotFlipCard(card: r.cards[i], revealed: i < _revealed, width: cardW),
              const SizedBox(height: 6),
              SizedBox(width: cardW + 8, child: Text(r.cards[i].position,
                  textAlign: TextAlign.center, maxLines: 2,
                  style: const TextStyle(color: _gold, fontSize: 11.5, fontWeight: FontWeight.w600))),
            ]),
        ]),
        const SizedBox(height: 22),
        for (var i = 0; i < r.cards.length; i++)
          AnimatedOpacity(
            opacity: i < _revealed ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: _MeaningTile(card: r.cards[i]),
          ),
      ]),
    );
  }
}

class _MeaningTile extends StatelessWidget {
  final TarotCard card;
  const _MeaningTile({required this.card});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold.withValues(alpha: 0.25)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TarotCardFace(card: card, width: 46),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(card.position.toUpperCase(), style: const TextStyle(color: _gold, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
          const SizedBox(height: 2),
          Text('${card.name}${card.reversed ? ' · Reversed' : ''}',
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(card.keywords, style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12, fontStyle: FontStyle.italic)),
          const SizedBox(height: 6),
          Text(card.meaning, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13.5, height: 1.45)),
          if (card.theme != null) ...[
            const SizedBox(height: 6),
            Text(card.theme!, style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11.5)),
          ],
        ])),
      ]),
    );
  }
}
