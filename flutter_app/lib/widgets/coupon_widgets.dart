import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Coupon colour from the admin panel (#RRGGBB), or the app accent.
Color couponColor(BuildContext context, Map c) {
  final hex = c['banner_color'] as String?;
  if (hex != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return Color(int.parse('FF${hex.substring(1)}', radix: 16));
  return context.clr.accent;
}

String couponWhere(String? appliesTo) => switch (appliesTo) {
      'recharge' => 'Wallet recharge',
      'consultation' => 'Chat & call',
      'scheduled_session' => 'Advance session booking',
      'pooja' => 'Pooja booking',
      _ => '',
    };

String couponBadge(Map c) {
  if (c['category'] == 'festival') return (c['festival_name'] as String?)?.isNotEmpty == true ? '🎉 ${c['festival_name']} offer' : '🎉 Festival offer';
  return switch (c['category']) {
    'scheduled_session' => '📅 Scheduled session offer',
    'new_user' => '✨ New user offer',
    'special' => '⭐ Special offer',
    _ => '🎁 Offer',
  };
}

String? couponValidity(Map c) {
  final exp = c['expires_at'] != null ? DateTime.tryParse(c['expires_at'].toString())?.toLocal() : null;
  final start = c['starts_at'] != null ? DateTime.tryParse(c['starts_at'].toString())?.toLocal() : null;
  const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String d(DateTime x) => '${x.day} ${m[x.month]}';
  if (c['status'] == 'upcoming' && start != null) return 'Starts ${d(start)}';
  if (exp != null) return 'Valid till ${d(exp)}';
  return 'No expiry';
}

void copyCoupon(BuildContext context, String code) {
  Clipboard.setData(ClipboardData(text: code));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('Coupon code $code copied'), duration: const Duration(seconds: 2)));
}

/// One coupon: offer, where it applies, validity and a dashed code chip with copy.
class CouponCard extends StatelessWidget {
  final Map coupon;
  final bool compact;
  final VoidCallback? onUse;
  const CouponCard({super.key, required this.coupon, this.compact = false, this.onUse});

  @override
  Widget build(BuildContext context) {
    final color = couponColor(context, coupon);
    final code = coupon['code'] as String? ?? '';
    final upcoming = coupon['status'] == 'upcoming';
    final used = coupon['status'] == 'used';
    final usesLeft = coupon['uses_left'];
    return Opacity(
      opacity: used ? 0.55 : 1,
      child: Container(
        padding: EdgeInsets.all(compact ? 14 : 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.25)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: Text(couponBadge(coupon), style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
            Text(couponWhere(coupon['applies_to'] as String?), style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
          const SizedBox(height: 6),
          Text(coupon['title'] as String? ?? '', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(coupon['summary'] as String? ?? '', style: const TextStyle(color: Colors.white, fontSize: 13)),
          if (!compact && (coupon['description'] as String?)?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text(coupon['description'] as String, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
          const SizedBox(height: 10),
          Row(children: [
            GestureDetector(
              onTap: upcoming || used ? null : () => copyCoupon(context, code),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white70, width: 1.2, style: BorderStyle.solid),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(code, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.2, fontFamily: 'monospace')),
                  if (!upcoming && !used) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.copy_rounded, color: Colors.white, size: 15),
                  ],
                ]),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                used ? 'Used' : [couponValidity(coupon), if (usesLeft is num && usesLeft <= 50) '${usesLeft.toInt()} left'].whereType<String>().join(' · '),
                style: const TextStyle(color: Colors.white70, fontSize: 11),
                textAlign: TextAlign.right,
              ),
            ),
            if (onUse != null && !upcoming && !used) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onUse,
                style: TextButton.styleFrom(backgroundColor: Colors.white, foregroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 12), minimumSize: const Size(0, 32)),
                child: const Text('Use', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// Home screen banner: active coupons in a swipeable strip, each with copy-code.
class CouponBanner extends StatefulWidget {
  final VoidCallback? onViewAll;
  const CouponBanner({super.key, this.onViewAll});

  @override
  State<CouponBanner> createState() => _CouponBannerState();
}

class _CouponBannerState extends State<CouponBanner> {
  List<dynamic> _coupons = [];
  final _page = PageController(viewportFraction: 0.9);
  Timer? _auto;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await ApiService.getHomeCoupons();
      if (!mounted) return;
      setState(() => _coupons = list);
      _auto?.cancel();
      if (list.length > 1) {
        _auto = Timer.periodic(const Duration(seconds: 5), (_) {
          if (!_page.hasClients || _coupons.isEmpty) return;
          _page.animateToPage((_index + 1) % _coupons.length, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
        });
      }
    } catch (_) {/* no banner when offline */}
  }

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_coupons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Text('🎟️ Offers for you', style: TextStyle(color: context.clr.txtPrimary, fontSize: 16, fontWeight: FontWeight.bold)),
            const Spacer(),
            if (widget.onViewAll != null) TextButton(onPressed: widget.onViewAll, child: Text('Get coupons', style: TextStyle(color: context.clr.accent))),
          ]),
        ),
        SizedBox(
          height: 150,
          child: PageView.builder(
            controller: _page,
            itemCount: _coupons.length,
            onPageChanged: (i) => _index = i,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: CouponCard(coupon: Map<String, dynamic>.from(_coupons[i] as Map), compact: true),
            ),
          ),
        ),
        if (_coupons.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: AnimatedBuilder(
                animation: _page,
                builder: (_, __) {
                  final cur = _page.hasClients && _page.page != null ? _page.page!.round() : 0;
                  return Row(mainAxisSize: MainAxisSize.min, children: List.generate(_coupons.length, (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == cur ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(color: i == cur ? context.clr.accent : context.clr.border, borderRadius: BorderRadius.circular(3)),
                  )));
                },
              ),
            ),
          ),
      ]),
    );
  }
}

/// Result of applying a coupon: the code and what it gives.
class AppliedCoupon {
  final String code;
  final Map<String, dynamic> benefit;
  final Map<String, dynamic> coupon;
  const AppliedCoupon(this.code, this.benefit, this.coupon);
  String get summary => benefit['summary'] as String? ?? coupon['summary'] as String? ?? '';
}

/// "Have a coupon?" field with Apply, plus a picker of the user's coupons for this place.
/// One coupon at a time: applying another replaces it.
class CouponField extends StatefulWidget {
  final String couponContext; // recharge | consultation | scheduled_session | pooja
  final double amount;
  final String? consultationType;
  final ValueChanged<AppliedCoupon?> onChanged;
  const CouponField({super.key, required this.couponContext, required this.onChanged, this.amount = 0, this.consultationType});

  @override
  State<CouponField> createState() => _CouponFieldState();
}

class _CouponFieldState extends State<CouponField> {
  final _ctrl = TextEditingController();
  AppliedCoupon? _applied;
  String? _error;
  bool _busy = false;

  @override
  void didUpdateWidget(covariant CouponField old) {
    super.didUpdateWidget(old);
    // The amount changed (another recharge pack / duration): re-check the applied code
    if (_applied != null && old.amount != widget.amount) _apply(_applied!.code);
  }

  Future<void> _apply([String? code]) async {
    final c = (code ?? _ctrl.text).trim();
    if (c.isEmpty) return;
    setState(() { _busy = true; _error = null; });
    try {
      final r = await ApiService.validateCoupon(c, widget.couponContext, amount: widget.amount, consultationType: widget.consultationType);
      final applied = AppliedCoupon(c.toUpperCase(), Map<String, dynamic>.from(r['benefit'] as Map), Map<String, dynamic>.from(r['coupon'] as Map));
      setState(() { _applied = applied; _ctrl.text = applied.code; });
      widget.onChanged(applied);
    } catch (e) {
      setState(() { _applied = null; _error = e.toString(); });
      widget.onChanged(null);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remove() {
    setState(() { _applied = null; _ctrl.clear(); _error = null; });
    widget.onChanged(null);
  }

  Future<void> _pick() async {
    Map<String, dynamic> data;
    try {
      data = await ApiService.getCoupons();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      return;
    }
    final list = (data['available'] as List? ?? []).where((c) => c['applies_to'] == widget.couponContext).toList();
    if (!mounted) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.clr.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Your coupons for ${couponWhere(widget.couponContext).toLowerCase()}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ctx.clr.txtPrimary)),
            ),
            if (list.isEmpty)
              Padding(padding: const EdgeInsets.all(24), child: Text('No coupons available here right now.', style: TextStyle(color: ctx.clr.txtMuted)))
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => CouponCard(
                    coupon: Map<String, dynamic>.from(list[i] as Map),
                    compact: true,
                    onUse: () => Navigator.pop(ctx, list[i]['code'] as String),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
    if (picked != null) _apply(picked);
  }

  @override
  Widget build(BuildContext context) {
    if (_applied != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: context.clr.success.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.success.withValues(alpha: 0.5))),
        child: Row(children: [
          Icon(Icons.local_offer_rounded, color: context.clr.success, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text('${_applied!.code} applied · ${_applied!.summary}', style: TextStyle(color: context.clr.success, fontWeight: FontWeight.w600, fontSize: 13))),
          TextButton(onPressed: _remove, child: Text('Remove', style: TextStyle(color: context.clr.txtMuted))),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            textCapitalization: TextCapitalization.characters,
            style: TextStyle(color: context.clr.txtPrimary),
            decoration: InputDecoration(
              labelText: 'Coupon code (optional)',
              prefixIcon: Icon(Icons.local_offer_outlined, color: context.clr.txtMuted),
              errorText: _error,
              isDense: true,
            ),
            onSubmitted: (_) => _apply(),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(onPressed: _busy ? null : () => _apply(), child: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Apply')),
      ]),
      TextButton.icon(onPressed: _pick, icon: const Icon(Icons.confirmation_number_outlined, size: 16), label: const Text('See my coupons')),
    ]);
  }
}
