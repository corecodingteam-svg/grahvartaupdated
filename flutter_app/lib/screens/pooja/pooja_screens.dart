import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/coupon_widgets.dart';
import '../wallet/wallet_screen.dart';

String _d(dynamic iso, {bool withTime = false}) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final s = '${d.day} ${m[d.month]} ${d.year}';
  if (!withTime) return s;
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$s, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

Widget _poojaImage(BuildContext context, String? url, {double? height, double radius = 14}) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null || url.isEmpty
          ? Container(height: height, width: double.infinity, color: context.clr.accent.withValues(alpha: 0.12), child: Center(child: Text('🪔', style: TextStyle(fontSize: (height ?? 80) / 2.4))))
          : CachedNetworkImage(imageUrl: url, height: height, width: double.infinity, fit: BoxFit.cover,
              errorWidget: (_, __, ___) => Container(height: height, color: context.clr.accent.withValues(alpha: 0.12), child: const Center(child: Text('🪔', style: TextStyle(fontSize: 32))))),
    );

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book a Pooja'),
        actions: [TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyPoojaBookingsScreen())), child: const Text('My bookings'))],
      ),
      body: _items == null
          ? (_error != null ? Center(child: TextButton(onPressed: _load, child: Text('$_error\nTap to retry', textAlign: TextAlign.center))) : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                Text('Traditional Vedic poojas performed by experienced pandits, with sankalp in your name and gotra.', style: TextStyle(color: context.clr.txtSecondary, fontSize: 13)),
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
                                Expanded(child: Text('${p['name']}', style: TextStyle(color: context.clr.txtPrimary, fontSize: 16, fontWeight: FontWeight.bold))),
                                Text('₹${(p['price'] as num).toStringAsFixed(0)}', style: TextStyle(color: context.clr.accent, fontSize: 16, fontWeight: FontWeight.bold)),
                              ]),
                              if (p['short_description'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${p['short_description']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis)),
                              if (p['duration'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Icon(Icons.schedule, size: 14, color: context.clr.txtMuted), const SizedBox(width: 4), Text('${p['duration']}', style: TextStyle(color: context.clr.txtMuted, fontSize: 12))])),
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
        Text('${pooja['name']}', style: TextStyle(color: context.clr.txtPrimary, fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text([if (pooja['duration'] != null) '${pooja['duration']}', if (pooja['temple'] != null) '${pooja['temple']}'].join(' · '), style: TextStyle(color: context.clr.txtMuted, fontSize: 12)),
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
          Text('Devotee details', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold, fontSize: 15)),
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
          Text('You can cancel for a full refund until the booking is confirmed.', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: 11)),
        ]),
      ),
    );
  }
}

const _poojaStatus = {'pending': 'Received', 'confirmed': 'Confirmed', 'completed': 'Completed', 'cancelled': 'Cancelled'};

class MyPoojaBookingsScreen extends StatefulWidget {
  const MyPoojaBookingsScreen({super.key});

  @override
  State<MyPoojaBookingsScreen> createState() => _MyPoojaBookingsScreenState();
}

class _MyPoojaBookingsScreenState extends State<MyPoojaBookingsScreen> {
  List<dynamic>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await ApiService.myPoojaBookings();
      if (mounted) setState(() => _items = l);
    } catch (e) {
      if (mounted) setState(() => _items = []);
    }
  }

  Future<void> _cancel(Map b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(title: const Text('Cancel pooja booking?'), content: const Text('The full amount will be refunded to your wallet.'), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel booking')),
      ]),
    );
    if (ok != true) return;
    try {
      final msg = await ApiService.cancelPoojaBooking(b['id'] as String);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Color _color(String? s) => switch (s) { 'confirmed' => Colors.blue, 'completed' => context.clr.success, 'cancelled' => context.clr.error, _ => Colors.amber.shade700 };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My pooja bookings')),
      body: _items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _items!.isEmpty
                  ? ListView(children: [const SizedBox(height: 100), Center(child: Text('No pooja bookings yet', style: TextStyle(color: context.clr.txtMuted)))])
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _items!.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final b = _items![i] as Map;
                        final s = b['status'] as String?;
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text('${b['pooja_name']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold, fontSize: 15))),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: _color(s).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                                child: Text(_poojaStatus[s] ?? '$s', style: TextStyle(color: _color(s), fontSize: 11, fontWeight: FontWeight.w600)),
                              ),
                            ]),
                            const SizedBox(height: 6),
                            Text('For ${b['devotee_name']}${b['gotra'] != null ? ' · ${b['gotra']} gotra' : ''}', style: TextStyle(color: context.clr.txtSecondary, fontSize: 13)),
                            Text('${b['booking_no']} · Paid ₹${num.tryParse('${b['amount_paid']}')?.toStringAsFixed(0)} · Booked ${_d(b['created_at'])}', style: TextStyle(color: context.clr.txtMuted, fontSize: 11)),
                            if (b['scheduled_for'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('🪔 Pooja on ${_d(b['scheduled_for'], withTime: true)}', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w600)))
                            else if (b['preferred_date'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Preferred date: ${_d(b['preferred_date'])}', style: TextStyle(color: context.clr.txtSecondary, fontSize: 12))),
                            if (b['admin_notes'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${b['admin_notes']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: 12))),
                            if (num.tryParse('${b['refunded_amount']}') != null && num.parse('${b['refunded_amount']}') > 0)
                              Padding(padding: const EdgeInsets.only(top: 6), child: Text('₹${num.parse('${b['refunded_amount']}').toStringAsFixed(0)} refunded to your wallet', style: TextStyle(color: context.clr.success, fontSize: 12))),
                            Row(children: [
                              if (b['video_url'] != null)
                                TextButton.icon(onPressed: () => launchUrl(Uri.parse('${b['video_url']}'), mode: LaunchMode.externalApplication), icon: const Icon(Icons.play_circle_outline), label: const Text('Watch video')),
                              const Spacer(),
                              if (s == 'pending') TextButton(onPressed: () => _cancel(b), child: Text('Cancel', style: TextStyle(color: context.clr.error))),
                            ]),
                          ]),
                        );
                      },
                    ),
            ),
    );
  }
}
