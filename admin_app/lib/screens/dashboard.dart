import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/api.dart';
import '../core/ui.dart';

/// Platform overview (GET /dashboard), shown at the top of the home screen.
class DashboardSummary extends StatefulWidget {
  const DashboardSummary({super.key});
  @override
  State<DashboardSummary> createState() => _DashboardSummaryState();
}

class _DashboardSummaryState extends State<DashboardSummary> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await Api.get('/dashboard');
      if (mounted) setState(() => _d = dataOf(r));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _error == null
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator(color: C.orange)))
          : Panel(children: [ErrorState(errText(_error!, 'Could not load the dashboard.'), onRetry: _load)]);
    }
    final stats = <(IconData, String, String, Color, String?)>[
      (Icons.people_outline, 'Total users', count(d['total_users']), C.blue, null),
      (Icons.star_outline_rounded, 'Active astrologers', count(d['active_astrologers']), C.gold, null),
      (Icons.forum_outlined, 'Consultations', count(d['total_consultations']), C.purple, null),
      (Icons.account_balance_wallet_outlined, 'Wallet in circulation', rs(d['wallet_balance_in_circulation']), C.success, null),
      (Icons.description_outlined, 'Report unlocks', count(d['report_unlocks']), C.orange, null),
      (Icons.trending_up, 'Revenue (this month)', rs(d['revenue_this_month']), C.success, null),
      (Icons.insights, 'DAU', count(d['dau']), C.blue, 'Daily active users'),
      (Icons.insights, 'MAU', count(d['mau']), C.purple, 'Monthly active users'),
    ];
    final chart = [
      for (final p in (d['dau_chart'] as List? ?? const []))
        if (p is Map) (dateOf(p['date']), numOf(p['active_users'])),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(child: Text('Dashboard', style: TextStyle(color: C.text, fontSize: 20, fontWeight: FontWeight.w800))),
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: C.muted), tooltip: 'Refresh'),
      ]),
      const SizedBox(height: 6),
      LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final s in stats)
            Container(
              width: w,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.border)),
              child: Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: s.$4.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                  child: Icon(s.$1, size: 18, color: s.$4),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(s.$3, style: const TextStyle(color: C.text, fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    Text(s.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: 11.5)),
                  ]),
                ),
              ]),
            ),
        ]);
      }),
      const SizedBox(height: 12),
      Panel(title: 'Daily active users, last 30 days', children: [
        if (chart.length < 2)
          const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('No activity data yet', style: TextStyle(color: C.muted))))
        else
          _AreaChart(points: chart),
      ]),
    ]);
  }
}

class _AreaChart extends StatelessWidget {
  final List<(DateTime?, double)> points;
  const _AreaChart({required this.points});

  @override
  Widget build(BuildContext context) {
    final max = points.map((p) => p.$2).fold<double>(0, (a, b) => b > a ? b : a);
    final first = points.first.$1, last = points.last.$1;
    return Column(children: [
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(count(max), style: const TextStyle(color: C.muted, fontSize: 10.5)),
            Text(count(max / 2), style: const TextStyle(color: C.muted, fontSize: 10.5)),
            const Text('0', style: TextStyle(color: C.muted, fontSize: 10.5)),
          ]),
          const SizedBox(width: 8),
          Expanded(child: CustomPaint(painter: _AreaPainter([for (final p in points) p.$2], max))),
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        const SizedBox(width: 24),
        Text(first == null ? '' : DateFormat('d MMM').format(first), style: const TextStyle(color: C.muted, fontSize: 10.5)),
        const Spacer(),
        Text(last == null ? '' : DateFormat('d MMM').format(last), style: const TextStyle(color: C.muted, fontSize: 10.5)),
      ]),
    ]);
  }
}

class _AreaPainter extends CustomPainter {
  final List<double> v;
  final double max;
  _AreaPainter(this.v, this.max);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = C.border
      ..strokeWidth = 1;
    for (final y in [0.0, 0.5, 1.0]) {
      canvas.drawLine(Offset(0, size.height * y), Offset(size.width, size.height * y), grid);
    }
    final m = max <= 0 ? 1 : max;
    Offset at(int i) => Offset(size.width * i / (v.length - 1), size.height - size.height * v[i] / m);
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < v.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [C.orange.withValues(alpha: 0.3), C.orange.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = C.orange
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_AreaPainter o) => o.v != v || o.max != max;
}
