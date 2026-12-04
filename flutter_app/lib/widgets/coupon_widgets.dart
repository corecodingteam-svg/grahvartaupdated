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

/// Width / height of the coupon artwork (assets/images/banners/coupon_bg.jpg).
const double kCouponAspect = 1200 / 551;

String _num(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Big text on the seal, small text under it, and the ribbon text.
({String big, String small, String ribbon}) couponSeal(Map c) {
  final v = (c['discount_value'] as num?) ?? 0;
  final cap = c['max_discount'] as num?;
  final recharge = c['applies_to'] == 'recharge';
  switch (c['discount_type']) {
    case 'free_minutes':
      return (big: '${_num(v)} MIN', small: 'FREE', ribbon: 'Free Minutes');
    case 'percent':
      return (big: '${_num(v)}%', small: recharge ? 'EXTRA' : 'OFF', ribbon: recharge ? 'Recharge Bonus' : cap != null ? 'Up to ₹${_num(cap)}' : 'Discount');
    default:
      return (big: '₹${_num(v)}', small: recharge ? 'EXTRA' : 'OFF', ribbon: recharge ? 'Recharge Bonus' : 'Flat Discount');
  }
}

/// Text for the star pill: the kind of offer.
String couponTag(Map c) {
  if (c['category'] == 'festival') return (c['festival_name'] as String?)?.isNotEmpty == true ? '${c['festival_name']} Offer' : 'Festival Offer';
  return switch (c['category']) {
    'scheduled_session' => 'Session Offer',
    'new_user' => 'New User Offer',
    'special' => 'Special Offer',
    _ => 'Offer',
  };
}

/// Text for the clock pill.
String couponExpiry(Map c) {
  final exp = c['expires_at'] != null ? DateTime.tryParse(c['expires_at'].toString())?.toLocal() : null;
  final start = c['starts_at'] != null ? DateTime.tryParse(c['starts_at'].toString())?.toLocal() : null;
  const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  if (c['status'] == 'upcoming' && start != null) return 'Starts ${start.day} ${m[start.month]}';
  if (exp == null) return 'No Expiry';
  final days = exp.difference(DateTime.now()).inHours / 24;
  if (days < 1) return 'Expires Today';
  final n = days.ceil();
  return 'Expires in $n ${n == 1 ? 'Day' : 'Days'}';
}

/// One coupon drawn on the festive ticket artwork: amount on the seal, offer type, expiry,
/// title, description, the code with copy, validity and where it applies.
/// [onUse] (coupon picker): tapping the card uses the coupon instead of copying the code.
class CouponCard extends StatelessWidget {
  final Map coupon;
  final bool compact;
  final VoidCallback? onUse;
  const CouponCard({super.key, required this.coupon, this.compact = false, this.onUse});

  static const _ink = Color(0xFF2B1A12);
  static const _orange = Color(0xFFEE6A1B);
  static const _muted = Color(0xFF5E4636);

  @override
  Widget build(BuildContext context) {
    final code = coupon['code'] as String? ?? '';
    final upcoming = coupon['status'] == 'upcoming';
    final used = coupon['status'] == 'used';
    final canCopy = !upcoming && !used;
    final seal = couponSeal(coupon);
    final usesLeft = coupon['uses_left'];
    final validity = used ? 'Already used' : couponValidity(coupon) ?? '';
    final where = [couponWhere(coupon['applies_to'] as String?), if (usesLeft is num && usesLeft <= 50 && !used) '${usesLeft.toInt()} left'].join(' · ');
    final sub = (coupon['description'] as String?)?.isNotEmpty == true ? coupon['description'] as String : coupon['summary'] as String? ?? '';

    return Opacity(
      opacity: used ? 0.55 : 1,
      child: AspectRatio(
        aspectRatio: kCouponAspect,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          // Places [child] in the box (fractions of the artwork), shrinking text to fit.
          Widget at(double l, double t, double r, double b, Widget child, {Alignment align = Alignment.centerLeft}) => Positioned(
                left: l * w,
                top: t * h,
                width: (r - l) * w,
                height: (b - t) * h,
                child: FittedBox(fit: BoxFit.scaleDown, alignment: align, child: child),
              );
          TextStyle st(double size, Color c, {FontWeight wt = FontWeight.w600}) => TextStyle(fontSize: size, color: c, fontWeight: wt, height: 1.05);
          final f = w / 340; // text scale: designed at 340 px wide

          return ClipRRect(
            borderRadius: BorderRadius.circular(w * 0.04),
            child: Stack(fit: StackFit.expand, children: [
              Image.asset('assets/images/banners/coupon_bg.jpg', fit: BoxFit.fill, cacheWidth: 1200),
              // Brand next to the logo
              at(0.133, 0.07, 0.31, 0.17, Text.rich(TextSpan(children: [
                TextSpan(text: 'Grah', style: st(17 * f, _ink, wt: FontWeight.w700)),
                TextSpan(text: 'Varta', style: st(17 * f, _orange, wt: FontWeight.w700)),
              ]))),
              // Star pill: offer type
              at(0.396, 0.075, 0.545, 0.155, Text(couponTag(coupon), style: st(10 * f, _orange))),
              // Clock pill: expiry
              at(0.81, 0.075, 0.962, 0.155, Text(couponExpiry(coupon), style: st(9 * f, _ink, wt: FontWeight.w500))),
              // Seal: amount
              at(0.07, 0.30, 0.30, 0.50, Text(seal.big, style: st(34 * f, Colors.white, wt: FontWeight.w700).copyWith(shadows: const [Shadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 2))])), align: Alignment.center),
              at(0.10, 0.50, 0.27, 0.60, Text(seal.small, style: st(18 * f, Colors.white, wt: FontWeight.w700)), align: Alignment.center),
              // Ribbon
              at(0.085, 0.64, 0.29, 0.73, Text(seal.ribbon, style: st(12 * f, _ink, wt: FontWeight.w700)), align: Alignment.center),
              // Title + description
              at(0.362, 0.25, 0.80, 0.38, Text(coupon['title'] as String? ?? '', style: st(16.5 * f, _ink, wt: FontWeight.w700))),
              at(0.362, 0.39, 0.80, 0.48, Text(sub, style: st(9.5 * f, _muted, wt: FontWeight.w500), maxLines: 1)),
              // Code (the copy button is part of the artwork)
              at(0.385, 0.55, 0.632, 0.69, Text(code, style: st(13.5 * f, _ink, wt: FontWeight.w700).copyWith(letterSpacing: 1.2))),
              // Bottom row: validity and where it applies
              Positioned(
                left: 0.045 * w,
                top: 0.80 * h,
                height: 0.15 * h,
                width: 0.25 * w,
                child: Row(children: [
                  Container(
                    width: 0.13 * h, height: 0.13 * h,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Icon(Icons.calendar_month_rounded, size: 0.075 * h, color: _ink),
                  ),
                  SizedBox(width: 0.012 * w),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(validity, style: st(9 * f, _ink, wt: FontWeight.w600)))),
                ]),
              ),
              Positioned(left: 0.302 * w, top: 0.83 * h, width: 1, height: 0.09 * h, child: Container(color: _ink.withValues(alpha: 0.35))),
              Positioned(
                left: 0.318 * w,
                top: 0.80 * h,
                height: 0.15 * h,
                width: 0.36 * w,
                child: Row(children: [
                  Icon(Icons.star_rounded, size: 0.075 * h, color: _orange),
                  SizedBox(width: 0.01 * w),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(where, style: st(9 * f, _ink, wt: FontWeight.w600)))),
                ]),
              ),
              // Taps: the whole card uses the coupon (picker); otherwise the code box copies it
              if (onUse != null && canCopy)
                Positioned.fill(child: Material(color: Colors.transparent, child: InkWell(onTap: onUse)))
              else if (canCopy)
                Positioned(
                  left: 0.36 * w, top: 0.52 * h, width: 0.375 * w, height: 0.20 * h,
                  child: Material(color: Colors.transparent, child: InkWell(borderRadius: BorderRadius.circular(0.03 * w), onTap: () => copyCoupon(context, code))),
                ),
              if (onUse != null && canCopy)
                Positioned(
                  right: 0.035 * w, bottom: 0.06 * h,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 0.03 * w, vertical: 0.012 * w),
                    decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(20)),
                    child: Text('Use', style: st(11 * f, Colors.white, wt: FontWeight.w700)),
                  ),
                ),
            ]),
          );
        }),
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
  bool _loaded = false;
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
      setState(() {
        _coupons = list;
        _loaded = true;
      });
      _auto?.cancel();
      if (list.length > 1) {
        _auto = Timer.periodic(const Duration(seconds: 5), (_) {
          if (!_page.hasClients || _coupons.isEmpty) return;
          _page.animateToPage((_index + 1) % _coupons.length, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = true); // offline: show the empty banner
    }
  }

  /// Shown when no coupon is live, so the banner keeps its place on the home screen.
  Widget _empty(BuildContext context) => GestureDetector(
        onTap: widget.onViewAll,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.clr.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.clr.border),
          ),
          child: Row(children: [
            CircleAvatar(radius: 22, backgroundColor: context.clr.accent.withValues(alpha: 0.12), child: Icon(Icons.local_offer_rounded, color: context.clr.accent)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('No offers right now', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold, fontSize: AppFontSize.medium)),
                const SizedBox(height: 2),
                Text('New coupons and festival offers will appear here.', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
              ]),
            ),
            if (widget.onViewAll != null) Icon(Icons.chevron_right_rounded, color: context.clr.txtMuted),
          ]),
        ),
      );

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header with the link to the full coupons screen (no bottom tab for coupons)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Expanded(
              child: Text('🎟️ Offers for you', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.bold)),
            ),
            if (widget.onViewAll != null)
              TextButton(
                onPressed: widget.onViewAll,
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 36)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('View all coupons', style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.body, fontWeight: FontWeight.w600)),
                  Icon(Icons.chevron_right_rounded, color: context.clr.accent, size: 18),
                ]),
              ),
          ]),
        ),
        if (_coupons.isEmpty)
          _empty(context)
        else ...[
          SizedBox(
            // Card width = 90% of the screen minus padding; height follows the artwork's shape
            height: (MediaQuery.of(context).size.width * 0.9 - 12) / kCouponAspect,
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
                    return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(
                            _coupons.length,
                            (i) => AnimatedContainer(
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
        ],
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
  final String? astrologerId; // consultations: an astrologer's own code only works with them
  const CouponField({super.key, required this.couponContext, required this.onChanged, this.amount = 0, this.consultationType, this.astrologerId});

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
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ApiService.validateCoupon(c, widget.couponContext, amount: widget.amount, consultationType: widget.consultationType, astrologerId: widget.astrologerId);
      final applied = AppliedCoupon(c.toUpperCase(), Map<String, dynamic>.from(r['benefit'] as Map), Map<String, dynamic>.from(r['coupon'] as Map));
      setState(() {
        _applied = applied;
        _ctrl.text = applied.code;
      });
      widget.onChanged(applied);
    } catch (e) {
      setState(() {
        _applied = null;
        _error = e.toString();
      });
      widget.onChanged(null);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remove() {
    setState(() {
      _applied = null;
      _ctrl.clear();
      _error = null;
    });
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
              child: Text('Your coupons for ${couponWhere(widget.couponContext).toLowerCase()}', style: TextStyle(fontSize: AppFontSize.large, fontWeight: FontWeight.bold, color: ctx.clr.txtPrimary)),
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
          Expanded(child: Text('${_applied!.code} applied · ${_applied!.summary}', style: TextStyle(color: context.clr.success, fontWeight: FontWeight.w600, fontSize: AppFontSize.secondary))),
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
              errorMaxLines: 3, // show the whole reason (e.g. the minimum amount), not "…"
              isDense: true,
            ),
            onSubmitted: (_) => _apply(),
          ),
        ),
        const SizedBox(width: 8),
        // The theme's buttons are full-width (minimumSize: infinity), which breaks layout inside a Row
        ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(88, 48)),
            onPressed: _busy ? null : () => _apply(),
            child: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Apply')),
      ]),
      TextButton.icon(onPressed: _pick, icon: const Icon(Icons.confirmation_number_outlined, size: 16), label: const Text('See my coupons')),
    ]);
  }
}
