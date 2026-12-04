import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shimmer.dart';
import 'astrologer_earnings_screen.dart';
import 'performance_screen.dart';

/// "Earnings" bottom tab: today / this week / this month or any date range — total, breakdown by
/// chat, call, video and booked sessions, a daily chart and every session's earning.
/// Payouts are handled by the GrahVarta team; "Payment report" shows the wallet and transactions.
class EarningsTabScreen extends StatefulWidget {
  const EarningsTabScreen({super.key});

  @override
  State<EarningsTabScreen> createState() => _EarningsTabScreenState();
}

enum _Period { today, week, month, custom }

class _EarningsTabScreenState extends State<EarningsTabScreen> {
  static const _blue = Color(0xFF1E7BF0);
  static const _green = Color(0xFF3FBF4F);
  static const _purple = Color(0xFF6A55C9);
  static const _pink = Color(0xFFD45BC4);
  static const _amber = Color(0xFFF2B70C);

  _Period _period = _Period.month;
  DateTimeRange? _custom;
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTime get _todayIst => DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTimeRange get _range {
    final t = DateTime(_todayIst.year, _todayIst.month, _todayIst.day);
    return switch (_period) {
      _Period.today => DateTimeRange(start: t, end: t),
      _Period.week => DateTimeRange(start: t.subtract(Duration(days: t.weekday - 1)), end: t),
      _Period.month => DateTimeRange(start: DateTime(t.year, t.month, 1), end: t),
      _Period.custom => _custom ?? DateTimeRange(start: DateTime(t.year, t.month, 1), end: t),
    };
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = _range;
      final d = await ApiService.getEarnings(from: _ymd(r.start), to: _ymd(r.end));
      if (mounted) setState(() { _data = d; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _pickRange() async {
    final t = DateTime(_todayIst.year, _todayIst.month, _todayIst.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: t,
      initialDateRange: _custom ?? DateTimeRange(start: t.subtract(const Duration(days: 29)), end: t),
      helpText: 'Choose dates',
    );
    if (picked == null) return;
    if (picked.end.difference(picked.start).inDays > 366) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choose a range of one year or less')));
      return;
    }
    setState(() { _custom = picked; _period = _Period.custom; });
    _load();
  }

  String _rs(num v) => '₹${v % 1 == 0 ? v.toInt() : v.toStringAsFixed(2)}';
  String _short(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }

  String get _rangeLabel {
    final r = _range;
    return switch (_period) {
      _Period.today => 'Today',
      _Period.week => 'This week',
      _Period.month => 'This month',
      _Period.custom => r.start == r.end ? _short(r.start) : '${_short(r.start)} – ${_short(r.end)} ${r.end.year}',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: context.clr.surface,
        title: Text('Estimated Earnings', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 120), children: [
          _periodPicker(),
          const SizedBox(height: 14),
          if (_data == null && _error == null) const SizedBox(height: 420, child: ShimmerSkeleton.detail()),
          if (_error != null && _data == null)
            Center(child: TextButton(onPressed: _load, child: Text('$_error\nTap to retry', textAlign: TextAlign.center))),
          if (_data != null) ...[
            AnimatedOpacity(opacity: _loading ? 0.5 : 1, duration: const Duration(milliseconds: 150), child: _body(_data!)),
          ],
        ]),
      ),
    );
  }

  Widget _periodPicker() {
    Widget chip(String label, _Period p) => ChoiceChip(
          label: Text(label),
          selected: _period == p,
          showCheckmark: false,
          selectedColor: context.clr.accent,
          labelStyle: TextStyle(color: _period == p ? Colors.black : context.clr.txtPrimary, fontWeight: FontWeight.w600),
          onSelected: (_) {
            if (p == _Period.custom) {
              _pickRange();
              return;
            }
            setState(() => _period = p);
            _load();
          },
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        chip('Today', _Period.today),
        const SizedBox(width: 8),
        chip('This week', _Period.week),
        const SizedBox(width: 8),
        chip('This month', _Period.month),
        const SizedBox(width: 8),
        ChoiceChip(
          avatar: Icon(Icons.date_range_rounded, size: 18, color: _period == _Period.custom ? Colors.black : context.clr.txtSecondary),
          label: Text(_period == _Period.custom ? _rangeLabel : 'Date range'),
          selected: _period == _Period.custom,
          showCheckmark: false,
          selectedColor: context.clr.accent,
          labelStyle: TextStyle(color: _period == _Period.custom ? Colors.black : context.clr.txtPrimary, fontWeight: FontWeight.w600),
          onSelected: (_) => _pickRange(),
        ),
      ]),
    );
  }

  Widget _group(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) children.add(Divider(height: 1, color: context.clr.border));
      children.add(rows[i]);
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
      child: Column(children: children),
    );
  }

  Widget _row(String title, String sub, num amount, Color color) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: context.clr.txtPrimary, fontSize: 15.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(sub, style: TextStyle(color: context.clr.txtMuted, fontSize: 12.5)),
            ]),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 104),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
            child: Text(_rs(amount), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ]),
      );

  Widget _body(Map<String, dynamic> d) {
    final periods = Map<String, dynamic>.from(d['periods'] as Map);
    final range = Map<String, dynamic>.from(d['range'] as Map);
    final b = Map<String, dynamic>.from(range['breakdown'] as Map);
    Map<String, dynamic> part(String k) => Map<String, dynamic>.from(b[k] as Map);
    String sub(String k) {
      final p = part(k);
      final n = p['n'] as int? ?? 0;
      return '$n session${n == 1 ? '' : 's'} · ${p['minutes'] ?? 0} min';
    }

    final chatCallVideo = ((part('chat')['earned'] as num) + (part('voice')['earned'] as num) + (part('video')['earned'] as num));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Quick view of the three fixed periods
      Row(children: [
        for (final p in [['Today', 'today'], ['This week', 'week'], ['This month', 'month']]) ...[
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
              child: Column(children: [
                Text(p[0], style: TextStyle(color: context.clr.txtMuted, fontSize: 12)),
                const SizedBox(height: 4),
                FittedBox(child: Text(_rs((periods[p[1]] as Map)['earned'] as num), style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w800, fontSize: 17))),
                Text('${(periods[p[1]] as Map)['sessions']} sessions', style: TextStyle(color: context.clr.txtMuted, fontSize: 11)),
              ]),
            ),
          ),
          if (p[1] != 'month') const SizedBox(width: 8),
        ],
      ]),
      const SizedBox(height: 14),
      _group([
        _row('My Total Earnings', _rangeLabel, range['earned'] as num, _blue),
        _row('My Varta Earnings', 'Chat, call & video · $_rangeLabel', chatCallVideo, _green),
      ]),
      _group([
        _row('Chat Earnings', sub('chat'), part('chat')['earned'] as num, _purple),
        _row('Call Earnings', sub('voice'), part('voice')['earned'] as num, _pink),
        _row('Video Earnings', sub('video'), part('video')['earned'] as num, _blue),
      ]),
      _group([
        _row('My Service Earnings', 'Booked sessions · ${sub('booked')}', part('booked')['earned'] as num, _amber),
      ]),
      _statsRow(range),
      const SizedBox(height: 12),
      _dailyChart((range['daily'] as List?) ?? const []),
      const SizedBox(height: 12),
      _group([
        _link(Icons.receipt_long_rounded, _blue, 'Varta Earnings', 'Every session in $_rangeLabel'.replaceFirst('in Today', 'today'), () => _openSessions(range)),
        _link(Icons.account_balance_wallet_rounded, const Color(0xFFE53935), 'Payment Report', 'Wallet balance, payouts and transactions',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AstrologerEarningsScreen()))),
        _link(Icons.insights_rounded, _green, 'Performance', 'Requests, answer rate, ratings and busy hours',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PerformanceScreen()))),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Lifetime earnings: ${_rs((periods['lifetime'] as Map)['earned'] as num)}. Figures are your share after the platform fee, in India time.',
            textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: 11.5)),
      ),
    ]);
  }

  Widget _statsRow(Map<String, dynamic> range) {
    final b = Map<String, dynamic>.from(range['breakdown'] as Map);
    final minutes = b.values.fold<num>(0, (t, v) => t + ((v as Map)['minutes'] as num? ?? 0));
    Widget stat(String label, String value) => Expanded(
          child: Column(children: [
            Text(value, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: context.clr.txtMuted, fontSize: 11.5)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
      child: Row(children: [
        stat('Sessions', '${range['sessions']}'),
        stat('Minutes', '$minutes'),
        stat('Avg / session', _rs(range['average_per_session'] as num)),
      ]),
    );
  }

  Widget _dailyChart(List daily) {
    if (daily.length < 2) return const SizedBox.shrink();
    final max = daily.fold<num>(0, (m, d) => ((d as Map)['earned'] as num) > m ? d['earned'] as num : m);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Earnings by day', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        SizedBox(
          height: 120,
          child: LayoutBuilder(builder: (_, box) {
            final w = (box.maxWidth / daily.length).clamp(4.0, 28.0);
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final raw in daily)
                  Tooltip(
                    message: '${(raw as Map)['day']}: ${_rs(raw['earned'] as num)} · ${raw['sessions']} sessions',
                    child: Container(
                      width: w - 3,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      height: max <= 0 ? 2 : (100 * ((raw['earned'] as num) / max)).clamp(2, 100).toDouble(),
                      decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
              ]),
            );
          }),
        ),
        Row(children: [
          Text('${(daily.first as Map)['day']}'.substring(5), style: TextStyle(color: context.clr.txtMuted, fontSize: 10.5)),
          const Spacer(),
          Text('${(daily.last as Map)['day']}'.substring(5), style: TextStyle(color: context.clr.txtMuted, fontSize: 10.5)),
        ]),
      ]),
    );
  }

  Widget _link(IconData icon, Color color, String title, String sub, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(color: context.clr.txtPrimary, fontSize: 15.5, fontWeight: FontWeight.w600)),
                Text(sub, style: TextStyle(color: context.clr.txtMuted, fontSize: 12)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: context.clr.txtMuted, size: 28),
          ]),
        ),
      );

  void _openSessions(Map<String, dynamic> range) {
    final items = (range['items'] as List?) ?? const [];
    Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Varta Earnings · $_rangeLabel')),
          body: items.isEmpty
              ? Center(child: Text('No sessions in this period', style: TextStyle(color: context.clr.txtMuted)))
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: context.clr.border),
                  itemBuilder: (_, i) {
                    final it = Map<String, dynamic>.from(items[i] as Map);
                    final t = it['type'] == 'video' ? 'Video' : it['type'] == 'voice' ? 'Call' : 'Chat';
                    final when = DateTime.tryParse('${it['started_at'] ?? it['created_at']}')?.toLocal();
                    final mins = ((it['seconds'] as num? ?? 0) / 60).ceil();
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: context.clr.accent.withValues(alpha: 0.15),
                        child: Icon(it['type'] == 'video' ? Icons.videocam_rounded : it['type'] == 'voice' ? Icons.call_rounded : Icons.chat_bubble_rounded, color: context.clr.accent, size: 20),
                      ),
                      title: Text('${it['user_name']} · $t${it['booked'] == true ? ' (booked)' : ''}', style: TextStyle(color: context.clr.txtPrimary)),
                      subtitle: Text(
                          '${when == null ? '' : '${_short(when)}, ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}'} · $mins min',
                          style: TextStyle(color: context.clr.txtMuted, fontSize: 12)),
                      trailing: Text(_rs(it['earned'] as num), style: TextStyle(color: context.clr.success, fontWeight: FontWeight.w800)),
                    );
                  },
                ),
        )));
  }
}
