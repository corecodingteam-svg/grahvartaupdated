import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/coupon_widgets.dart';
import '../wallet/wallet_screen.dart';
import '../booking/my_bookings_screen.dart';
import '../../models/astrologer.dart';
import '../../services/socket_service.dart';
import '../consultation/call_screen.dart';
import '../../widgets/app_shimmer.dart';
import '../../widgets/support_contact.dart';

String _d(dynamic iso, {bool withTime = false}) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final s = '${d.day} ${m[d.month]} ${d.year}';
  if (!withTime) return s;
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$s, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Pooja image at its own shape (full width, never cropped) — the banners from the
/// admin panel carry their own text. While loading, a banner-shaped box keeps the space.
Widget _poojaImage(BuildContext context, String? url, {double? height, double radius = 14}) {
  Widget box({double? h}) => Container(
        height: h,
        width: double.infinity,
        color: context.clr.accent.withValues(alpha: 0.12),
        child: Center(child: Text('🪔', style: TextStyle(fontSize: (h ?? 80) / 2.4))),
      );
  if (url == null || url.isEmpty) return ClipRRect(borderRadius: BorderRadius.circular(radius), child: box(h: height));
  return ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: CachedNetworkImage(
      imageUrl: url,
      width: double.infinity,
      fit: BoxFit.fitWidth,
      placeholder: (_, __) => AspectRatio(aspectRatio: 795 / 209, child: box()),
      errorWidget: (_, __, ___) => box(h: height),
    ),
  );
}

/// Pooja catalog (managed in the admin panel).
class PoojaListScreen extends StatefulWidget {
  const PoojaListScreen({super.key});

  @override
  State<PoojaListScreen> createState() => _PoojaListScreenState();
}

class _PoojaListScreenState extends State<PoojaListScreen> {
  List<dynamic>? _items;
  List<String> _cats = [];
  String? _cat;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ApiService.getPoojas(category: _cat);
      if (mounted) setState(() { _items = r['data'] as List; _cats = ((r['categories'] as List?) ?? []).map((e) => '$e').toList(); _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Promotional banner for Graha Shanti Puja; tapping it opens that pooja.
  Widget _banner() => GestureDetector(
        onTap: _openGrahaShanti,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: AspectRatio(
            aspectRatio: 1200 / 675,
            child: Image.asset('assets/images/banners/pooja_graha_shanti.jpg', fit: BoxFit.cover, cacheWidth: 1200),
          ),
        ),
      );

  Future<void> _openGrahaShanti() async {
    bool isIt(dynamic p) => p is Map && p['slug'] == 'graha-shanti-puja';
    var p = _items?.firstWhere(isIt, orElse: () => null);
    if (p == null) {
      // A category filter may hide it: look it up in the full catalog
      try {
        p = ((await ApiService.getPoojas())['data'] as List).firstWhere(isIt, orElse: () => null);
      } catch (_) {}
    }
    if (p == null || !mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => PoojaDetailScreen(pooja: Map<String, dynamic>.from(p as Map))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // Always show back (returns to the home screen)
        leading: const BackButton(),
        title: const Text('Book a Pooja'),
        actions: [TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyPoojaBookingsScreen())), child: const Text('My bookings'))],
      ),
      body: _items == null
          ? (_error != null ? Center(child: TextButton(onPressed: _load, child: Text('$_error\nTap to retry', textAlign: TextAlign.center))) : const ShimmerSkeleton.list())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                _banner(),
                const SizedBox(height: 14),
                Text('Traditional Vedic poojas performed by experienced pandits, with sankalp in your name and gotra.', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
                if (_cats.isNotEmpty)
                  SizedBox(
                    height: 48,
                    child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(vertical: 8), children: [
                      Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: const Text('All'), selected: _cat == null, onSelected: (_) { setState(() => _cat = null); _load(); })),
                      for (final c in _cats)
                        Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(c), selected: _cat == c, onSelected: (_) { setState(() => _cat = c); _load(); })),
                    ]),
                  ),
                const SizedBox(height: 8),
                if (_items!.isEmpty) Padding(padding: const EdgeInsets.only(top: 60), child: Center(child: Text('No poojas available right now.', style: TextStyle(color: context.clr.txtMuted)))),
                for (final p in _items!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PoojaDetailScreen(pooja: Map<String, dynamic>.from(p as Map)))),
                      child: Container(
                        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _poojaImage(context, ApiService.mediaUrl(p['image_url']), height: 140, radius: 16),
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text('${p['name']}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.bold))),
                                Text('₹${(p['price'] as num).toStringAsFixed(0)}', style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.large, fontWeight: FontWeight.bold)),
                              ]),
                              if (p['short_description'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${p['short_description']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption), maxLines: 2, overflow: TextOverflow.ellipsis)),
                              if (p['duration'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Icon(Icons.schedule, size: 14, color: context.clr.txtMuted), const SizedBox(width: 4), Text('${p['duration']}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption))])),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
    );
  }
}

class PoojaDetailScreen extends StatelessWidget {
  final Map<String, dynamic> pooja;
  const PoojaDetailScreen({super.key, required this.pooja});

  @override
  Widget build(BuildContext context) {
    final benefits = (pooja['benefits'] as List?) ?? const [];
    final includes = (pooja['includes'] as List?) ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text('${pooja['name']}')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PoojaBookingScreen(pooja: pooja))),
            child: Text('Book now · ₹${(pooja['price'] as num).toStringAsFixed(0)}'),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _poojaImage(context, ApiService.mediaUrl(pooja['image_url']), height: 200),
        const SizedBox(height: 14),
        Text('${pooja['name']}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.section, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text([if (pooja['duration'] != null) '${pooja['duration']}', if (pooja['temple'] != null) '${pooja['temple']}'].join(' · '), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
        const SizedBox(height: 12),
        if (pooja['description'] != null) Text('${pooja['description']}', style: TextStyle(color: context.clr.txtSecondary, height: 1.4)),
        if (benefits.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Benefits', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold)),
          for (final b in benefits) Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.check_circle, size: 16, color: context.clr.success), const SizedBox(width: 8), Expanded(child: Text('$b', style: TextStyle(color: context.clr.txtSecondary)))])),
        ],
        if (includes.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text("What's included", style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold)),
          for (final b in includes) Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.star_rounded, size: 16, color: context.clr.accent), const SizedBox(width: 8), Expanded(child: Text('$b', style: TextStyle(color: context.clr.txtSecondary)))])),
        ],
      ]),
    );
  }
}

/// Devotee details for the pooja (name, gotra, birth details, family, sankalp, preferred date,
/// phone and prasad address), an optional coupon, paid from the wallet.
class PoojaBookingScreen extends StatefulWidget {
  final Map<String, dynamic> pooja;
  const PoojaBookingScreen({super.key, required this.pooja});

  @override
  State<PoojaBookingScreen> createState() => _PoojaBookingScreenState();
}

class _PoojaBookingScreenState extends State<PoojaBookingScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: context.read<AuthProvider>().user?.name ?? '');
  final _gotra = TextEditingController();
  late final _place = TextEditingController(text: context.read<AuthProvider>().user?.birthPlace ?? '');
  final _family = TextEditingController();
  final _sankalp = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  DateTime? _dob;
  TimeOfDay? _tob;
  DateTime? _preferred;
  AppliedCoupon? _coupon;
  bool _busy = false;

  double get _price => (widget.pooja['price'] as num).toDouble();
  double get _discount => ((_coupon?.benefit['discount'] as num?) ?? 0).toDouble();

  @override
  void initState() {
    super.initState();
    _dob = DateTime.tryParse(context.read<AuthProvider>().user?.dateOfBirth ?? '');
  }

  String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final payable = _price - _discount;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm pooja booking'),
        content: Text('${widget.pooja['name']} for ${_name.text.trim()}\n\n₹${payable.toStringAsFixed(0)} will be paid from your wallet.${_discount > 0 ? ' (₹${_discount.toStringAsFixed(0)} coupon discount)' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Pay ₹${payable.toStringAsFixed(0)}')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ApiService.bookPooja(widget.pooja['id'] as int, {
        'devotee_name': _name.text.trim(),
        if (_gotra.text.trim().isNotEmpty) 'gotra': _gotra.text.trim(),
        if (_dob != null) 'date_of_birth': _iso(_dob!),
        if (_tob != null) 'birth_time': '${_tob!.hour.toString().padLeft(2, '0')}:${_tob!.minute.toString().padLeft(2, '0')}',
        if (_place.text.trim().isNotEmpty) 'birth_place': _place.text.trim(),
        if (_family.text.trim().isNotEmpty) 'family_members': _family.text.trim(),
        if (_sankalp.text.trim().isNotEmpty) 'sankalp': _sankalp.text.trim(),
        if (_preferred != null) 'preferred_date': _iso(_preferred!),
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
        if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
        if (_coupon != null) 'coupon_code': _coupon!.code,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pooja booked 🙏 We will confirm the date soon.')));
      Navigator.of(context)
        ..pop()
        ..pop();
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MyPoojaBookingsScreen()));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 402) {
        final add = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(title: const Text('Low balance'), content: Text(e.message), actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add money')),
          ]),
        );
        if (add == true && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _pick(String label, String? value, IconData icon, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          onTap: onTap,
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), isDense: true),
            child: Text(value ?? 'Choose', style: TextStyle(color: value == null ? context.clr.txtMuted : context.clr.txtPrimary)),
          ),
        ),
      );

  Widget _field(TextEditingController c, String label, {IconData? icon, int lines = 1, bool required = false, TextInputType? type, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          maxLines: lines,
          keyboardType: type,
          style: TextStyle(color: context.clr.txtPrimary),
          decoration: InputDecoration(labelText: label, hintText: hint, prefixIcon: icon == null ? null : Icon(icon), isDense: true),
          validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Book ${widget.pooja['name']}')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Devotee details', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold, fontSize: AppFontSize.medium)),
          const SizedBox(height: 10),
          _field(_name, 'Devotee name', icon: Icons.person_outline, required: true),
          _field(_gotra, 'Gotra (optional)', icon: Icons.family_restroom),
          _pick('Date of birth (optional)', _dob == null ? null : _d(_dob!.toIso8601String()), Icons.cake_outlined, () async {
            final d = await showDatePicker(context: context, initialDate: _dob ?? DateTime(1990), firstDate: DateTime(1900), lastDate: DateTime.now());
            if (d != null) setState(() => _dob = d);
          }),
          _pick('Time of birth (optional)', _tob?.format(context), Icons.schedule, () async {
            final t = await showTimePicker(context: context, initialTime: _tob ?? const TimeOfDay(hour: 12, minute: 0));
            if (t != null) setState(() => _tob = t);
          }),
          _field(_place, 'Place of birth (optional)', icon: Icons.location_on_outlined),
          _field(_family, 'Family members to include (optional)', icon: Icons.groups_outlined, lines: 2, hint: 'Names, one per line'),
          _field(_sankalp, 'Sankalp / your wish (optional)', icon: Icons.spa_outlined, lines: 3),
          _pick('Preferred date (optional)', _preferred == null ? null : _d(_preferred!.toIso8601String()), Icons.event, () async {
            final now = DateTime.now();
            final d = await showDatePicker(context: context, initialDate: _preferred ?? now.add(const Duration(days: 3)), firstDate: now, lastDate: now.add(const Duration(days: 180)));
            if (d != null) setState(() => _preferred = d);
          }),
          _field(_phone, 'Phone (so the pandit can call)', icon: Icons.phone_outlined, type: TextInputType.phone),
          _field(_address, 'Address for prasad (optional)', icon: Icons.home_outlined, lines: 2),
          const SizedBox(height: 4),
          Text('Coupon', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          CouponField(couponContext: 'pooja', amount: _price, onChanged: (c) => setState(() => _coupon = c)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
            child: Column(children: [
              Row(children: [Text('Price', style: TextStyle(color: context.clr.txtSecondary)), const Spacer(), Text('₹${_price.toStringAsFixed(0)}')]),
              if (_discount > 0) Row(children: [Text('Coupon', style: TextStyle(color: context.clr.txtSecondary)), const Spacer(), Text('−₹${_discount.toStringAsFixed(0)}', style: TextStyle(color: context.clr.success))]),
              const Divider(),
              Row(children: [Text('You pay', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold)), const Spacer(), Text('₹${(_price - _discount).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.bold))]),
            ]),
          ),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _busy ? null : _submit, child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text('Book & pay ₹${(_price - _discount).toStringAsFixed(0)}')),
          const SizedBox(height: 8),
          Text('You can cancel for a full refund until the booking is confirmed.', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
        ]),
      ),
    );
  }
}

/// Minutes → '2 hr 30 min'.
String _dur(dynamic m) {
  final n = int.tryParse('$m') ?? 0;
  if (n <= 0) return '';
  final h = n ~/ 60, r = n % 60;
  return [if (h > 0) '$h hr', if (r > 0) '$r min'].join(' ');
}

const _poojaStatus = {'pending': 'Received', 'confirmed': 'Confirmed', 'completed': 'Completed', 'cancelled': 'Cancelled'};

/// Pooja bookings now live in the shared My bookings screen (sessions + poojas, same tabs).
class MyPoojaBookingsScreen extends StatelessWidget {
  const MyPoojaBookingsScreen({super.key});

  @override
  Widget build(BuildContext context) => const MyBookingsScreen();
}

/// One pooja booking in My bookings: status, devotee, date, assigned astrologer, message, refund
/// and Cancel (while still pending, full refund).
class PoojaBookingCard extends StatelessWidget {
  final Map b;
  final VoidCallback onChanged;
  const PoojaBookingCard({super.key, required this.b, required this.onChanged});

  void _join(BuildContext context) {
    final astro = Astrologer.fromJson({'id': b['astrologer_id'], 'display_name': b['astrologer_name'] ?? 'Astrologer', 'avatar_url': b['astrologer_avatar'], 'is_online': true});
    SocketService.pendingExtras[astro.id] = {'pooja_booking_id': b['id']};
    Navigator.push(context, MaterialPageRoute(builder: (_) => CallScreen(astrologer: astro, callType: 'video'))).then((_) => onChanged());
  }

  Future<void> _cancel(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(title: const Text('Cancel pooja booking?'), content: const Text('The full amount will be refunded to your wallet.'), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel booking')),
      ]),
    );
    if (ok != true || !context.mounted) return;
    try {
      final msg = await ApiService.cancelPoojaBooking(b['id'] as String);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      onChanged();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = b['status'] as String?;
    final color = switch (s) { 'confirmed' => Colors.blue, 'completed' => context.clr.success, 'cancelled' => context.clr.error, _ => Colors.amber.shade700 };
    final refunded = num.tryParse('${b['refunded_amount']}') ?? 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(radius: 18, backgroundColor: context.clr.mystic.withValues(alpha: 0.15), child: Icon(Icons.local_florist_rounded, color: context.clr.mystic, size: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${b['pooja_name']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold, fontSize: AppFontSize.medium)),
              Text('Pooja booking', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
            child: Text(_poojaStatus[s] ?? '$s', style: TextStyle(color: color, fontSize: AppFontSize.micro, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 8),
        Text('For ${b['devotee_name']}${b['gotra'] != null ? ' · ${b['gotra']} gotra' : ''}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
        Text('${b['booking_no']} · Paid ₹${num.tryParse('${b['amount_paid']}')?.toStringAsFixed(0)} · Booked ${_d(b['created_at'])}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
        if (b['scheduled_for'] != null)
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('🪔 Pooja on ${_d(b['scheduled_for'], withTime: true)}${_dur(b['duration_minutes']).isNotEmpty ? ' · ${_dur(b['duration_minutes'])}' : ''}',
                  style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w600)))
        else if (b['preferred_date'] != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('Preferred date: ${_d(b['preferred_date'])}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption))),
        if (b['astrologer_name'] != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('Performed by ${b['astrologer_name']}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600))),
        if (b['admin_notes'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${b['admin_notes']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption))),
        if (refunded > 0)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('₹${refunded.toStringAsFixed(0)} refunded to your wallet', style: TextStyle(color: context.clr.success, fontSize: AppFontSize.caption))),
        // The pooja's video call: the user joins at the pooja time and the assigned astrologer accepts
        if (b['can_join'] == true) ...[
          const SizedBox(height: 10),
          ElevatedButton.icon(onPressed: () => _join(context), icon: const Icon(Icons.videocam_rounded), label: const Text('Join pooja (video call)')),
          if (b['join_closes_at'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Video call open until ${_d(b['join_closes_at'], withTime: true)}', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
            ),
        ] else if (b['astrologer_id'] != null && (s == 'pending' || s == 'confirmed') && b['join_opens_at'] != null) ...[
          const SizedBox(height: 6),
          Text('Video call opens ${_d(b['join_opens_at'], withTime: true)}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
        ],
        const SizedBox(height: 8),
        Divider(height: 1, color: context.clr.border),
        // Feedback (after the pooja is completed) and Support (any time). Only the admin team sees these.
        Row(children: [
          if (s == 'completed')
            TextButton.icon(
              onPressed: () => PoojaCareSheet.show(context, b, feedback: true),
              icon: Icon(Icons.star_rounded, size: 18, color: Colors.amber.shade700),
              label: Text('Give feedback', style: TextStyle(color: context.clr.txtPrimary)),
            ),
          TextButton.icon(
            onPressed: () => PoojaCareSheet.show(context, b),
            icon: Icon(Icons.support_agent_rounded, size: 18, color: context.clr.accent),
            label: Text('Support', style: TextStyle(color: context.clr.txtPrimary)),
          ),
          const Spacer(),
          if (s == 'pending') TextButton(onPressed: () => _cancel(context), child: Text('Cancel', style: TextStyle(color: context.clr.error))),
        ]),
      ]),
    );
  }
}

/// Feedback and support for one pooja booking. Feedback can be given once, after completion;
/// support requests can be raised any time and are answered by the admin team.
class PoojaCareSheet extends StatefulWidget {
  final Map booking;
  final bool feedback;
  const PoojaCareSheet({super.key, required this.booking, this.feedback = false});

  static Future<void> show(BuildContext context, Map booking, {bool feedback = false}) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.clr.card,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (_) => PoojaCareSheet(booking: booking, feedback: feedback),
      );

  @override
  State<PoojaCareSheet> createState() => _PoojaCareSheetState();
}

class _PoojaCareSheetState extends State<PoojaCareSheet> {
  Map<String, dynamic>? _care;
  String? _error;
  int _rating = 0;
  bool _busy = false;
  final _comment = TextEditingController();
  final _message = TextEditingController();

  String get _id => widget.booking['id'].toString();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await ApiService.getPoojaCare(_id);
      if (mounted) setState(() { _care = c; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final care = _care;
    final fb = care?['feedback'] as Map?;
    final canFeedback = care?['can_give_feedback'] == true;
    final support = (care?['support'] as List?) ?? const [];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: widget.feedback ? 0.55 : 0.75,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: context.clr.border, borderRadius: BorderRadius.circular(4)))),
          const SizedBox(height: 14),
          Text('${widget.booking['pooja_name']}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.w700)),
          Text('${widget.booking['booking_no'] ?? ''}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
          const SizedBox(height: 16),
          if (care == null && _error == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (_error != null) Center(child: TextButton(onPressed: _load, child: Text('$_error\nTap to retry', textAlign: TextAlign.center))),
          if (care != null) ...[
            // ── Feedback (opened from "Give feedback" only)
            if (widget.feedback && fb != null) ...[
              Text('Your feedback', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(children: [for (var i = 1; i <= 5; i++) Icon(i <= (fb['rating'] as num? ?? 0) ? Icons.star_rounded : Icons.star_outline_rounded, color: Colors.amber.shade700)]),
              if ((fb['comment'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${fb['comment']}', style: TextStyle(color: context.clr.txtSecondary))),
              const SizedBox(height: 20),
            ] else if (widget.feedback && canFeedback) ...[
              Text('How was your pooja?', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    onPressed: () => setState(() => _rating = i),
                    icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded, color: Colors.amber.shade700, size: 32),
                  ),
              ]),
              TextField(controller: _comment, maxLines: 3, maxLength: 1000, decoration: const InputDecoration(hintText: 'Tell us about your experience (optional)')),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: _busy || _rating == 0 ? null : () => _run(() => ApiService.submitPoojaFeedback(_id, _rating, _comment.text), 'Thank you for your feedback'),
                  child: const Text('Submit feedback'),
                ),
              ),
              const SizedBox(height: 20),
            ] else if (widget.feedback) ...[
              Text('You can give feedback once the pooja is completed.', style: TextStyle(color: context.clr.txtMuted)),
              const SizedBox(height: 20),
            ],

            // ── Support (opened from "Support" only)
            if (!widget.feedback) ...[
            Row(children: [
              Icon(Icons.support_agent_rounded, color: context.clr.accent),
              const SizedBox(width: 8),
              Text('Support', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 4),
            Text('Questions about this booking? Our team usually replies within a few hours.', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
            const SizedBox(height: 10),
            // Email / call GrahVarta support directly
            SupportContactCard(subject: 'Pooja booking ${widget.booking['booking_no'] ?? ''}'.trim()),
            const SizedBox(height: 12),
            for (final r in support) _supportItem(Map<String, dynamic>.from(r as Map)),
            TextField(controller: _message, maxLines: 3, maxLength: 2000, decoration: const InputDecoration(hintText: 'Describe your question or problem')),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _busy
                    ? null
                    : () {
                        if (_message.text.trim().length < 5) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please describe the problem in a few words')));
                          return;
                        }
                        _run(() async {
                          await ApiService.createPoojaSupport(_id, _message.text);
                          _message.clear();
                        }, 'Sent. Our team will reply soon.');
                      },
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('Send to support'),
              ),
            ),
            ],
          ],
        ]),
      ),
    );
  }

  Widget _supportItem(Map<String, dynamic> r) {
    final resolved = r['status'] == 'resolved';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.clr.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(_d(r['created_at'], withTime: true), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro))),
          Text(resolved ? 'Resolved' : 'Open', style: TextStyle(color: resolved ? context.clr.success : Colors.amber.shade700, fontSize: AppFontSize.micro, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 4),
        Text('${r['message']}', style: TextStyle(color: context.clr.txtPrimary)),
        if ((r['admin_reply'] ?? '').toString().isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: context.clr.accent.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
            child: Text('GrahVarta team: ${r['admin_reply']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
          ),
        ],
      ]),
    );
  }
}
