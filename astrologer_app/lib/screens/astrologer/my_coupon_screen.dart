import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/api_service.dart';
import '../../theme/app_theme.dart';

/// The astrologer's own coupon code. Users who apply it get a discount on pooja bookings and
/// store orders; the astrologer earns a commission when the pooja is completed or the order delivered.
class MyCouponScreen extends StatefulWidget {
  const MyCouponScreen({super.key});

  @override
  State<MyCouponScreen> createState() => _MyCouponScreenState();
}

class _MyCouponScreenState extends State<MyCouponScreen> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ApiService.getMyCoupon();
      if (mounted) setState(() { _data = d; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  String _rs(num v) => '₹${v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2)}';

  void _copy(String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('Affiliate earnings')),
      body: d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtSecondary)),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('Try again')),
                      ]),
                    ),
            )
          : RefreshIndicator(onRefresh: _load, child: _body(d)),
    );
  }

  Widget _body(Map<String, dynamic> d) {
    final code = '${d['code'] ?? ''}';
    final active = d['active'] == true;
    final totals = Map<String, dynamic>.from((d['totals'] as Map?) ?? const {});
    final uses = (d['uses'] as List?) ?? const [];
    final commission = (d['commission_percent'] as num?) ?? 0;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), physics: const AlwaysScrollableScrollPhysics(), children: [
      // Code card
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: context.clr.accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.clr.accent.withValues(alpha: 0.35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.confirmation_number_rounded, color: context.clr.accent),
            const SizedBox(width: 8),
            Text('Your coupon code', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(code, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.heading, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            ),
            IconButton(
              tooltip: 'Copy code',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () => _copy(code, 'Coupon code $code copied'),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            active ? 'Users get ${d['summary']} on pooja bookings and store orders.' : 'Coupon codes are switched off right now.',
            style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.body),
          ),
          if (active && commission > 0) ...[
            const SizedBox(height: 4),
            Text('You earn $commission% of what they pay, once the pooja is completed or the order is delivered.',
                style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('Copy message to share'),
              onPressed: active ? () => _copy('${d['share_text']}', 'Message copied. Paste it in a chat to share.') : null,
            ),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      // Totals
      Row(children: [
        _stat('Times used', '${totals['uses'] ?? 0}'),
        const SizedBox(width: 10),
        _stat('Earned', _rs((totals['earned'] as num?) ?? 0)),
        const SizedBox(width: 10),
        _stat('Pending', _rs((totals['pending'] as num?) ?? 0)),
      ]),
      const SizedBox(height: 20),
      Text('Recent uses', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      if (uses.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text('No one has used your code yet. Share it with your clients in chat.',
              textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.body)),
        )
      else
        ...uses.map((u) => _useTile(Map<String, dynamic>.from(u as Map))),
    ]);
  }

  Widget _stat(String label, String value) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.border)),
          child: Column(children: [
            Text(value, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
          ]),
        ),
      );

  Widget _useTile(Map<String, dynamic> u) {
    final status = '${u['status']}';
    final (label, color) = switch (status) {
      'paid' => ('Earned', context.clr.success),
      'cancelled' => ('Cancelled', context.clr.txtMuted),
      _ => ('Pending', context.clr.accent),
    };
    final when = DateTime.tryParse('${u['created_at']}')?.toLocal();
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final date = when == null ? '' : '${when.day} ${m[when.month - 1]} ${when.year}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.border)),
      child: Row(children: [
        Icon(u['source'] == 'pooja' ? Icons.local_florist_rounded : Icons.shopping_bag_rounded, color: context.clr.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${u['source'] == 'pooja' ? 'Pooja booking' : 'Store order'} · ${u['user_name'] ?? 'User'}',
                style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.body, fontWeight: FontWeight.w600)),
            Text('$date · paid ${_rs((u['amount_paid'] as num?) ?? 0)}',
                style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_rs((u['commission'] as num?) ?? 0), style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.body, fontWeight: FontWeight.w700)),
          Text(label, style: TextStyle(color: color, fontSize: AppFontSize.caption)),
        ]),
      ]),
    );
  }
}
