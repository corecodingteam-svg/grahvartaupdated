import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../../theme/app_theme.dart';
import '../../widgets/tarot/tarot_widgets.dart';
import 'tools_common.dart';

/// Self-serve 3-card tarot, like the website's /tarot: pick Love, Career or
/// Finance, choose three of nine face-down cards, turn them over. Each card's
/// meaning comes from the bundled deck (the same one astrologers use in chat);
/// the joined-up reading comes from grahvarta.com.
class TarotToolScreen extends StatefulWidget {
  const TarotToolScreen({super.key});
  @override
  State<TarotToolScreen> createState() => _TarotToolScreenState();
}

const _spreads = [
  ('love', 'Love', Icons.favorite_rounded, ['Your Heart', 'Your Connection', 'Where It Is Heading']),
  ('career', 'Career', Icons.work_rounded, ['Current Path', 'Hidden Challenge', 'Likely Outcome']),
  ('finance', 'Finance', Icons.account_balance_wallet_rounded, ['Present Resources', 'Opportunity', 'Long-Term Result']),
];
const _slots = 9;

List<Map>? _deck;
Future<List<Map>> _loadDeck() async =>
    _deck ??= (jsonDecode(await rootBundle.loadString('assets/tarot_deck.json')) as List).cast<Map>();

class _TarotToolScreenState extends State<TarotToolScreen> {
  final _rng = math.Random.secure();
  final _question = TextEditingController();
  (String, String, IconData, List<String>)? _spread;
  List<(Map, bool)> _table = const []; // face-down cards: deck entry + reversed
  final List<int> _picked = [];
  int _shown = 0; // cards turned over so far
  bool _deckFailed = false, _readingBusy = false, _readingFailed = false;
  Map<String, dynamic>? _reading;

  @override
  void initState() {
    super.initState();
    _loadDeck().catchError((_) {
      if (mounted) setState(() => _deckFailed = true);
      return <Map>[];
    });
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _start((String, String, IconData, List<String>) s) async {
    final deck = await _loadDeck();
    if (deck.isEmpty) return;
    final order = List<int>.generate(deck.length, (i) => i)..shuffle(_rng);
    setState(() {
      _spread = s;
      _table = [for (final i in order.take(_slots)) (deck[i], _rng.nextInt(10) < 3)];
      _picked.clear();
      _shown = 0;
      _reading = null;
      _readingFailed = false;
    });
  }

  TarotCard _card(int slot, int index) {
    final (m, rev) = _table[slot];
    return TarotCard(
      id: '${m['id']}',
      name: '${m['name']}',
      arcana: '${m['arcana']}',
      suit: m['suit'] as String?,
      numeral: '${m['num'] ?? ''}',
      keywords: '${m['keywords'] ?? ''}',
      theme: m['theme'] as String?,
      meaning: '${rev ? m['reversed'] : m['upright']}',
      position: _spread!.$4[index],
      reversed: rev,
    );
  }

  void _pick(int slot) {
    if (_picked.contains(slot) || _picked.length >= 3) return;
    setState(() => _picked.add(slot));
    if (_picked.length == 3) _revealAll();
  }

  Future<void> _revealAll() async {
    for (var i = 1; i <= 3; i++) {
      await Future.delayed(Duration(milliseconds: i == 1 ? 350 : 550));
      if (!mounted) return;
      setState(() => _shown = i);
    }
    _fetchReading();
  }

  Future<void> _fetchReading() async {
    setState(() {
      _readingBusy = true;
      _readingFailed = false;
    });
    try {
      final cards = [for (var i = 0; i < 3; i++) _card(_picked[i], i)];
      final d = await ToolsApi.post('tarot', {
        'readingType': _spread!.$1,
        'question': _question.text.trim(),
        'cards': [for (final c in cards) {'position': c.position, 'name': c.name, 'orientation': c.reversed ? 'reversed' : 'upright'}],
      });
      if (mounted) setState(() => _reading = d);
    } on ToolsApiError {
      if (mounted) setState(() => _readingFailed = true);
    } finally {
      if (mounted) setState(() => _readingBusy = false);
    }
  }

  void _reset() => setState(() {
        _spread = null;
        _picked.clear();
        _shown = 0;
        _reading = null;
        _readingFailed = false;
      });

  String? _interpretationFor(String position) {
    for (final c in (_reading?['cards'] as List? ?? const [])) {
      if (c is Map && c['position'] == position && toolText(c['interpretation']).isNotEmpty) return toolText(c['interpretation']);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = _spread;
    return ToolScaffold(title: 'Tarot Reading', children: [
      ToolIntro(
        icon: Icons.style_rounded,
        color: context.clr.mystic,
        text: s == null ? 'Choose what you’d like guidance on, then pick three cards from the deck.' : 'Focus on your question and pick any three cards.',
      ),
      if (_deckFailed)
        const ToolUnavailable(message: 'The tarot deck couldn’t be opened. Please restart the app and try again.')
      else if (s == null)
        ..._setup()
      else
        ..._table3(s),
    ]);
  }

  List<Widget> _setup() => [
        ToolCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const ToolLabel('Your question (optional)'),
            TextField(controller: _question, maxLines: 2, decoration: toolInput(context, 'e.g. Will this new job be good for me?')),
          ]),
        ),
        const SizedBox(height: 12),
        for (final sp in _spreads) ...[
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _start(sp),
            child: ToolCard(
              child: Row(children: [
                CircleAvatar(radius: 21, backgroundColor: context.clr.mystic.withValues(alpha: 0.12), child: Icon(sp.$3, color: context.clr.mystic, size: 21)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${sp.$2} reading', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.body)),
                    const SizedBox(height: 2),
                    Text(sp.$4.join(' · '), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: context.clr.txtMuted),
              ]),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ];

  List<Widget> _table3((String, String, IconData, List<String>) s) {
    final done = _picked.length == 3;
    return [
      LayoutBuilder(builder: (context, c) {
        const gap = 10.0;
        final w = ((c.maxWidth - gap * 2) / 3).clamp(60.0, 130.0);
        return Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: gap),
            SizedBox(
              width: w,
              child: Column(children: [
                Text(s.$4[i], textAlign: TextAlign.center, maxLines: 2,
                    style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro, fontWeight: FontWeight.w600, height: 1.2)),
                const SizedBox(height: 6),
                if (i < _picked.length)
                  TarotFlipCard(card: _card(_picked[i], i), revealed: i < _shown, width: w)
                else
                  Container(
                    width: w,
                    height: w * 1.6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.clr.border, width: 1.5),
                      color: context.clr.surface,
                    ),
                    child: Center(child: Text('${i + 1}', style: TextStyle(color: context.clr.txtMuted, fontSize: 22, fontWeight: FontWeight.w700))),
                  ),
              ]),
            ),
          ],
        ]);
      }),
      const SizedBox(height: 16),
      if (!done) ...[
        Text('Pick ${3 - _picked.length} more ${3 - _picked.length == 1 ? 'card' : 'cards'}',
            textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.body)),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, c) {
          const gap = 8.0;
          final w = (c.maxWidth - gap * 4) / 5;
          return Wrap(spacing: gap, runSpacing: gap, alignment: WrapAlignment.center, children: [
            for (var i = 0; i < _table.length; i++)
              AnimatedOpacity(
                duration: const Duration(milliseconds: 250),
                opacity: _picked.contains(i) ? 0.15 : 1,
                child: GestureDetector(
                  key: ValueKey('tarot-slot-$i'),
                  onTap: () => _pick(i),
                  child: TarotCardBack(width: w),
                ),
              ),
          ]);
        }),
      ] else ...[
        for (var i = 0; i < 3; i++)
          if (i < _shown) ...[
            _meaningTile(_card(_picked[i], i)),
            const SizedBox(height: 10),
          ],
        if (_shown == 3) ...[
          if (_readingBusy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: context.clr.mystic)),
                const SizedBox(width: 10),
                Text('Reading your cards together…', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
              ]),
            )
          else if (_reading != null && toolText(_reading!['summary']).isNotEmpty)
            ToolCard(
              color: context.clr.mystic.withValues(alpha: 0.06),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Your ${s.$2.toLowerCase()} reading', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w800, fontSize: AppFontSize.body)),
                const SizedBox(height: 6),
                Text(toolText(_reading!['summary']), style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.5)),
                if (toolText(_reading!['advice']).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text.rich(toolSparkle(toolText(_reading!['advice']), context.clr.accentAlt), style: TextStyle(color: context.clr.accentAlt, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600, height: 1.4)),
                ],
              ]),
            )
          else if (_readingFailed)
            Text('The combined reading couldn’t be loaded right now, so each card’s meaning is shown above.',
                textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, height: 1.4)),
          const SizedBox(height: 16),
          const TalkToAstrologerButton(filled: true),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _start(s), child: const Text('Draw again'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton(onPressed: _reset, child: const Text('Change topic'))),
          ]),
        ],
      ],
    ];
  }

  Widget _meaningTile(TarotCard c) {
    final interp = _interpretationFor(c.position);
    return ToolCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c.position.toUpperCase(), style: TextStyle(color: context.clr.mystic, fontSize: AppFontSize.micro, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        const SizedBox(height: 3),
        Text('${c.name}${c.reversed ? ' (reversed)' : ''}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.body)),
        if (c.keywords.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(c.keywords, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontStyle: FontStyle.italic)),
        ],
        const SizedBox(height: 6),
        Text(interp ?? c.meaning, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.45)),
      ]),
    );
  }
}
