// Astrologer side of tarot in chat: choose how many cards, shuffle, pick them from a
// face-down spread, turn each one over, then share the reading (with every card's
// meaning) into the chat. Returns the TarotReading via Navigator.pop, or null.
//
// The deck is assets/tarot_deck.json, built by shared/tarot/build-deck.py.

import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'tarot_widgets.dart';

const _gold = Color(0xFFE8C46A);
const _bg = Color(0xFF120B2B);

class _DeckCard {
  final String id, name, arcana, numeral, keywords, upright, reversed;
  final String? suit, theme;
  _DeckCard(Map m)
      : id = m['id'], name = m['name'], arcana = m['arcana'], suit = m['suit'], numeral = m['num'],
        keywords = m['keywords'], theme = m['theme'], upright = m['upright'], reversed = m['reversed'];
}

List<_DeckCard>? _deckCache;
Future<List<_DeckCard>> _loadDeck() async {
  return _deckCache ??= (jsonDecode(await rootBundle.loadString('assets/tarot_deck.json')) as List)
      .map((m) => _DeckCard(m as Map))
      .toList();
}

enum _Stage { setup, shuffling, pick, reveal }

class TarotDrawScreen extends StatefulWidget {
  final String userName;
  const TarotDrawScreen({super.key, required this.userName});

  /// Opens the screen; resolves to the reading to share, or null if cancelled.
  static Future<TarotReading?> open(BuildContext context, {required String userName}) =>
      Navigator.of(context).push<TarotReading>(MaterialPageRoute(builder: (_) => TarotDrawScreen(userName: userName)));

  @override
  State<TarotDrawScreen> createState() => _TarotDrawScreenState();
}

class _TarotDrawScreenState extends State<TarotDrawScreen> with SingleTickerProviderStateMixin {
  static const _counts = [1, 2, 3, 4, 5, 7];
  static const _topics = ['General', 'Love', 'Career', 'Money', 'Health', 'Family'];
  static const _spreadSize = 21; // face-down cards offered to pick from

  final _rng = math.Random.secure();
  final _topicCtrl = TextEditingController();
  late final AnimationController _shuffle = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  List<_DeckCard> _deck = const [];
  bool _loading = true;
  String? _error;
  int _count = 3;
  String _topic = 'General';
  _Stage _stage = _Stage.setup;

  List<_DeckCard> _spread = const [];          // shuffled cards laid face down
  final List<int> _picked = [];                // indexes into _spread, in pick order
  List<bool> _isReversed = const [];
  final Set<int> _turned = {};                 // positions turned over

  @override
  void initState() {
    super.initState();
    _loadDeck().then((d) => setState(() { _deck = d; _loading = false; })).catchError((e) {
      setState(() { _error = 'Could not load the tarot deck.'; _loading = false; });
    });
  }

  @override
  void dispose() {
    _shuffle.dispose();
    _topicCtrl.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final cards = [..._deck]..shuffle(_rng);
    setState(() {
      _spread = cards.take(_spreadSize).toList();
      _isReversed = List.generate(_spreadSize, (_) => _rng.nextInt(3) == 0); // about one in three reversed
      _picked.clear();
      _turned.clear();
      _stage = _Stage.shuffling;
    });
    HapticFeedback.mediumImpact();
    await _shuffle.forward(from: 0);
    if (mounted) setState(() => _stage = _Stage.pick);
  }

  void _pick(int i) {
    if (_picked.contains(i) || _picked.length >= _count) return;
    HapticFeedback.selectionClick();
    setState(() => _picked.add(i));
    if (_picked.length == _count) {
      Future.delayed(const Duration(milliseconds: 450), () { if (mounted) setState(() => _stage = _Stage.reveal); });
    }
  }

  void _turn(int pos) {
    if (_turned.contains(pos)) return;
    HapticFeedback.lightImpact();
    setState(() => _turned.add(pos));
  }

  Future<void> _turnAll() async {
    for (var p = 0; p < _count; p++) {
      if (!mounted) return;
      if (!_turned.contains(p)) {
        _turn(p);
        await Future.delayed(const Duration(milliseconds: 320));
      }
    }
  }

  TarotReading _reading() {
    final positions = tarotPositions(_count);
    final topic = _topicCtrl.text.trim().isNotEmpty ? _topicCtrl.text.trim() : (_topic == 'General' ? null : _topic);
    return TarotReading(topic: topic, cards: [
      for (var p = 0; p < _picked.length; p++)
        () {
          final d = _spread[_picked[p]];
          final rev = _isReversed[_picked[p]];
          return TarotCard(
            id: d.id, name: d.name, arcana: d.arcana, suit: d.suit, numeral: d.numeral, keywords: d.keywords,
            theme: d.theme, meaning: rev ? d.reversed : d.upright, position: positions[p], reversed: rev,
          );
        }(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
        title: const Text('Tarot reading'),
        actions: [
          if (_stage != _Stage.setup && _stage != _Stage.shuffling)
            TextButton(onPressed: () => setState(() => _stage = _Stage.setup), child: const Text('Start over', style: TextStyle(color: _gold))),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _gold))
          : _error != null
              ? Center(child: Text(_error!, style: const TextStyle(color: Colors.white70)))
              : AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: switch (_stage) {
                  _Stage.setup => _setup(),
                  _Stage.shuffling => _shuffling(),
                  _Stage.pick => _pickView(),
                  _Stage.reveal => _revealView(),
                }),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: on ? _gold : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: on ? _gold : Colors.white24),
          ),
          child: Text(label, style: TextStyle(color: on ? _bg : Colors.white, fontWeight: FontWeight.w700)),
        ),
      );

  Widget _setup() {
    final positions = tarotPositions(_count);
    return ListView(key: const ValueKey('setup'), padding: const EdgeInsets.all(20), children: [
      Center(child: SizedBox(height: 150, child: Stack(alignment: Alignment.center, children: [
        for (var i = 0; i < 3; i++)
          Transform.rotate(angle: (i - 1) * 0.16, child: const TarotCardBack(width: 84)),
      ]))),
      const SizedBox(height: 18),
      Text('A reading for ${widget.userName}', textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      const Text('The cards and their meanings are shared in the chat.', textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white60, fontSize: 13)),
      const SizedBox(height: 26),
      const Text('NUMBER OF CARDS', style: TextStyle(color: _gold, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in _counts) _chip('$n', _count == n, () => setState(() => _count = n)),
      ]),
      const SizedBox(height: 8),
      Text(positions.join('  ·  '), style: const TextStyle(color: Colors.white54, fontSize: 12.5, height: 1.4)),
      const SizedBox(height: 24),
      const Text('TOPIC', style: TextStyle(color: _gold, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in _topics) _chip(t, _topic == t && _topicCtrl.text.trim().isEmpty, () => setState(() { _topic = t; _topicCtrl.clear(); })),
      ]),
      const SizedBox(height: 12),
      TextField(
        controller: _topicCtrl,
        maxLength: 60,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: 'Or type the question, e.g. "Will the new job work out?"',
          hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
          counterStyle: const TextStyle(color: Colors.white38),
          filled: true, fillColor: Colors.white.withValues(alpha: 0.06),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _bg, minimumSize: const Size.fromHeight(52), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        onPressed: _start,
        icon: const Icon(Icons.shuffle_rounded),
        label: const Text('Shuffle the deck'),
      ),
    ]);
  }

  Widget _shuffling() {
    return Center(key: const ValueKey('shuffle'), child: AnimatedBuilder(
      animation: _shuffle,
      builder: (_, __) {
        final t = _shuffle.value;
        return SizedBox(width: 280, height: 260, child: Stack(alignment: Alignment.center, children: [
          for (var i = 0; i < 8; i++)
            () {
              final phase = (t * 3 + i / 8) % 1.0;
              final side = i.isEven ? 1 : -1;
              final dx = math.sin(phase * math.pi) * 70 * side;
              final rot = math.sin(phase * math.pi) * 0.25 * side;
              return Transform.translate(offset: Offset(dx, -i * 1.5), child: Transform.rotate(angle: rot, child: const TarotCardBack(width: 96)));
            }(),
          Positioned(bottom: 0, child: Text('Shuffling…', style: TextStyle(color: _gold.withValues(alpha: 0.4 + 0.6 * (0.5 + 0.5 * math.sin(t * 12)))))),
        ]));
      },
    ));
  }

  Widget _pickView() {
    final left = _count - _picked.length;
    return Column(key: const ValueKey('pick'), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Text(left > 0 ? 'Pick $left more card${left == 1 ? '' : 's'}' : 'Laying out the spread…',
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      Expanded(child: LayoutBuilder(builder: (ctx, c) {
        const cols = 7;
        final w = math.min(56.0, (c.maxWidth - 32 - (cols - 1) * 8) / cols);
        return GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 8, childAspectRatio: w / (w * 1.6 + 6)),
          itemCount: _spread.length,
          itemBuilder: (_, i) {
            final chosen = _picked.contains(i);
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 250 + i * 25),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.translate(offset: Offset(0, (1 - v) * 30), child: child)),
              child: GestureDetector(
                onTap: () => _pick(i),
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 220),
                  offset: chosen ? const Offset(0, -0.12) : Offset.zero,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: chosen ? 0.45 : 1,
                    child: TarotCardBack(width: w, highlighted: chosen),
                  ),
                ),
              ),
            );
          },
        );
      })),
      _pickedTray(),
    ]);
  }

  Widget _pickedTray() {
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
      color: Colors.black.withValues(alpha: 0.25),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var p = 0; p < _count; p++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
              child: p < _picked.length
                  ? const TarotCardBack(key: ValueKey('b'), width: 34, highlighted: true)
                  : Container(key: const ValueKey('e'), width: 34, height: 54,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.white24))),
            ),
          ),
      ]),
    );
  }

  Widget _revealView() {
    final reading = _reading();
    final allTurned = _turned.length == _count;
    final width = MediaQuery.of(context).size.width;
    final cardW = _count <= 3 ? math.min(104.0, (width - 64) / 3) : 78.0;
    return Column(key: const ValueKey('reveal'), children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
        Text(allTurned ? 'Your spread' : 'Tap each card to turn it over',
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 14, children: [
          for (var p = 0; p < _count; p++)
            GestureDetector(
              onTap: () => _turn(p),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TarotFlipCard(card: reading.cards[p], revealed: _turned.contains(p), width: cardW),
                const SizedBox(height: 6),
                SizedBox(width: cardW + 8, child: Text(reading.cards[p].position, textAlign: TextAlign.center, maxLines: 2,
                    style: const TextStyle(color: _gold, fontSize: 11.5, fontWeight: FontWeight.w600))),
              ]),
            ),
        ]),
        const SizedBox(height: 18),
        for (var p = 0; p < _count; p++)
          if (_turned.contains(p))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${reading.cards[p].position.toUpperCase()} · ${reading.cards[p].name}${reading.cards[p].reversed ? ' (reversed)' : ''}',
                    style: const TextStyle(color: _gold, fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(reading.cards[p].meaning, style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4)),
              ]),
            ),
      ])),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.of(context).padding.bottom),
        child: allTurned
            ? FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _bg, minimumSize: const Size.fromHeight(52), textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                onPressed: () => Navigator.of(context).pop(reading),
                icon: const Icon(Icons.send_rounded),
                label: Text('Share with ${widget.userName}'),
              )
            : OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: _gold, side: const BorderSide(color: _gold), minimumSize: const Size.fromHeight(52)),
                onPressed: _turnAll,
                child: const Text('Turn all cards'),
              ),
      ),
    ]);
  }
}
