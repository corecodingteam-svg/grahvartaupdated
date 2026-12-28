import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'tools_common.dart';

/// Love Calculator: two names → match score and a short reading (grahvarta.com, same as the website).
class LoveCalculatorScreen extends StatefulWidget {
  const LoveCalculatorScreen({super.key});
  @override
  State<LoveCalculatorScreen> createState() => _LoveCalculatorScreenState();
}

class _LoveCalculatorScreenState extends State<LoveCalculatorScreen> {
  final _a = TextEditingController(), _b = TextEditingController();
  bool _busy = false, _failed = false;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_a.text.trim().isEmpty || _b.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter both names')));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final d = await ToolsApi.post('love-calculator', {'name': _a.text.trim(), 'partner': _b.text.trim()});
      if (mounted) setState(() => _result = d);
    } on ToolsApiError {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const pink = Color(0xFFE0457B);
    final r = _result;
    final score = r == null ? 0 : (r['score'] is num ? (r['score'] as num).round() : int.tryParse('${r['score']}') ?? 0);
    return ToolScaffold(title: 'Love Calculator', children: [
      const ToolIntro(icon: Icons.favorite_rounded, color: pink, text: 'A light-hearted look at how well two names match. Just for fun!'),
      ToolCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ToolLabel('Your name'),
          TextField(controller: _a, textCapitalization: TextCapitalization.words, decoration: toolInput(context, 'Your name')),
          const SizedBox(height: 12),
          const ToolLabel('Partner’s name'),
          TextField(controller: _b, textCapitalization: TextCapitalization.words, decoration: toolInput(context, 'Their name')),
          const SizedBox(height: 16),
          ToolButton(label: 'Calculate love match', onPressed: _go, busy: _busy, icon: Icons.favorite_rounded),
        ]),
      ),
      const SizedBox(height: 16),
      if (_failed)
        ToolUnavailable(message: 'The love match couldn’t be calculated right now. Please try again in a little while.', onRetry: _go)
      else if (r != null)
        ToolCard(
          child: Column(children: [
            _ScoreRing(score: score, color: pink, label: 'Match'),
            const SizedBox(height: 14),
            Text(toolText(r['interpretation']), textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.45)),
            if (toolStrings(r['strengths']).isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                for (final s in toolStrings(r['strengths']))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: pink.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                    child: Text(s, style: const TextStyle(color: pink, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
                  ),
              ]),
            ],
            if (toolText(r['tip']).isNotEmpty) ...[
              const SizedBox(height: 12),
              Text.rich(toolSparkle(toolText(r['tip']), context.clr.accentAlt), textAlign: TextAlign.center, style: TextStyle(color: context.clr.accentAlt, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600, height: 1.4)),
            ],
          ]),
        ),
      if (r != null || _failed) ...[const SizedBox(height: 16), const TalkToAstrologerButton(filled: true)],
    ]);
  }
}

/// Animated circular score out of 100.
class _ScoreRing extends StatelessWidget {
  final int score;
  final Color color;
  final String label;
  const _ScoreRing({required this.score, required this.color, required this.label});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: score.clamp(0, 100) / 100),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => SizedBox(
          width: 130,
          height: 130,
          child: CustomPaint(
            painter: _RingPainter(v, color, context.clr.surfaceLight),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${(v * 100).round()}%', style: TextStyle(color: color, fontSize: 30, fontWeight: FontWeight.w800)),
                Text(label, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
              ]),
            ),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double v;
  final Color color, track;
  _RingPainter(this.v, this.color, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect.deflate(6), 0, math.pi * 2, false, p..color = track);
    canvas.drawArc(rect.deflate(6), -math.pi / 2, math.pi * 2 * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color;
}

/// Vastu check for a home, office or plot (grahvarta.com, same as the website).
class VastuScreen extends StatefulWidget {
  const VastuScreen({super.key});
  @override
  State<VastuScreen> createState() => _VastuScreenState();
}

const _vastuSpaces = [
  ('home', 'Home', Icons.home_rounded, [
    'Main entrance direction and threshold placement',
    'Kitchen and stove positioning',
    'Master bedroom and children’s room placement',
    'Pooja room / sacred corner alignment',
    'Water sources and drainage direction',
  ]),
  ('office', 'Office', Icons.business_rounded, [
    'Owner’s cabin and seating direction',
    'Reception and entrance placement',
    'Cash locker and accounts area',
    'Workstation layout and desk facing',
    'Conference room positioning',
  ]),
  ('plot', 'Plot', Icons.landscape_rounded, [
    'Plot shape and slope of the land',
    'Road position and entrance direction',
    'Soil and surroundings',
    'Best placement for the building and open space',
    'Water source and boundary walls',
  ]),
];
const _directions = ['North', 'North-East', 'East', 'South-East', 'South', 'South-West', 'West', 'North-West'];

class _VastuScreenState extends State<VastuScreen> {
  String _space = 'home', _facing = 'North-East';
  final _concern = TextEditingController();
  bool _busy = false, _failed = false;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _concern.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final d = await ToolsApi.post('vastu', {'spaceType': _space, 'facingDirection': _facing, 'concern': _concern.text.trim()});
      if (mounted) setState(() => _result = d);
    } on ToolsApiError {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final space = _vastuSpaces.firstWhere((s) => s.$1 == _space);
    final r = _result;
    const teal = Color(0xFF2BA6A6);
    return ToolScaffold(title: 'Vastu', children: [
      const ToolIntro(icon: Icons.explore_rounded, color: teal, text: 'Check how your space lines up with Vastu, and get simple suggestions and remedies.'),
      ToolCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ToolLabel('Type of space'),
          ToolChoice<String>(
            options: [for (final s in _vastuSpaces) (s.$1, s.$2)],
            value: _space,
            onChanged: (v) => setState(() {
              _space = v;
              _result = null;
              _failed = false;
            }),
          ),
          const SizedBox(height: 14),
          const ToolLabel('Which way does the main entrance face?'),
          ToolChoice<String>(options: [for (final d in _directions) (d, d)], value: _facing, onChanged: (v) => setState(() => _facing = v)),
          const SizedBox(height: 14),
          const ToolLabel('Anything specific? (optional)'),
          TextField(controller: _concern, maxLines: 2, decoration: toolInput(context, 'e.g. frequent arguments, slow business, poor sleep')),
          const SizedBox(height: 16),
          ToolButton(label: 'Check my ${space.$2.toLowerCase()}', onPressed: _go, busy: _busy, icon: Icons.explore_rounded),
        ]),
      ),
      const SizedBox(height: 16),
      if (_failed)
        ToolUnavailable(message: 'The Vastu check couldn’t be completed right now. Please try again in a little while.', onRetry: _go)
      else if (r != null)
        ToolCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${space.$2} · $_facing facing', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.body))),
              Text('${r['score'] ?? '-'}', style: const TextStyle(color: teal, fontSize: 26, fontWeight: FontWeight.w800)),
              Text('/100', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
            ]),
            const SizedBox(height: 8),
            Text(toolText(r['assessment']), style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.45)),
            if (toolStrings(r['suggestions']).isNotEmpty) ...[
              const SizedBox(height: 14),
              ToolBullets(title: 'Suggestions', items: toolStrings(r['suggestions']), icon: Icons.check_circle_rounded, color: teal),
            ],
            if (toolStrings(r['remedies']).isNotEmpty) ...[
              const SizedBox(height: 6),
              ToolBullets(title: 'Simple remedies', items: toolStrings(r['remedies']), icon: Icons.spa_rounded, color: context.clr.accent),
            ],
          ]),
        )
      else
        ToolCard(child: ToolBullets(title: 'What a ${space.$2.toLowerCase()} Vastu review looks at', items: space.$4, icon: Icons.check_rounded, color: teal)),
      if (r != null || _failed) ...[const SizedBox(height: 16), const TalkToAstrologerButton(filled: true)],
    ]);
  }
}
