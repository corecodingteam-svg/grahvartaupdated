import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/shop_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shimmer.dart';
import 'orders_screen.dart';
import 'shop_screen.dart';

/// Centered icon + message (+ optional button), for empty and error states.
class ShopMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const ShopMessage({super.key, required this.icon, required this.text, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: context.clr.txtMuted),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.medium, height: 1.4)),
          if (action != null) ...[
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onAction, child: Text(action!)),
          ],
        ]),
      ),
    );
  }
}

Widget _summaryRow(BuildContext context, String label, String value, {bool bold = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Text(label, style: TextStyle(color: bold ? context.clr.txtPrimary : context.clr.txtSecondary, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, fontSize: bold ? AppFontSize.large : AppFontSize.body)),
        const Spacer(),
        Text(value, style: TextStyle(color: color ?? context.clr.txtPrimary, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, fontSize: bold ? AppFontSize.subsection : AppFontSize.body)),
      ]),
    );

// ── Cart ──────────────────────────────────────────────────────────────────────

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  Map<String, dynamic>? _cart;
  String? _error;
  final _busyItems = <String>{};
  final _coupon = TextEditingController();
  bool _couponBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _coupon.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final c = await ShopService.cart();
      if (mounted) setState(() => _cart = c);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _run(String itemId, Future<Map<String, dynamic>> Function() f) async {
    setState(() => _busyItems.add(itemId));
    try {
      final c = await f();
      if (mounted) setState(() => _cart = c);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busyItems.remove(itemId));
    }
  }

  Future<void> _applyCoupon({bool remove = false}) async {
    if (!remove && _coupon.text.trim().isEmpty) return;
    setState(() => _couponBusy = true);
    try {
      final c = remove ? await ShopService.removeCoupon() : await ShopService.applyCoupon(_coupon.text);
      if (!mounted) return;
      setState(() => _cart = c);
      if (!remove) {
        _coupon.clear();
        FocusScope.of(context).unfocus();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coupon applied')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _couponBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = _cart;
    final items = (cart?['items'] as List? ?? []).map((i) => Map<String, dynamic>.from(i as Map)).toList();
    final blocked = items.any((i) => i['isAvailable'] == false || ShopService.toNum(i['availableStock']) < ShopService.toNum(i['quantity']));
    return Scaffold(
      appBar: AppBar(title: const Text('Cart')),
      body: _error != null
          ? ShopMessage(icon: Icons.cloud_off_rounded, text: _error!, action: 'Retry', onAction: _load)
          : cart == null
              ? const ShimmerSkeleton.list()
              : items.isEmpty
                  ? ShopMessage(
                      icon: Icons.shopping_bag_outlined,
                      text: 'Your cart is empty',
                      action: 'Browse the store',
                      onAction: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ShopScreen())),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                        for (final it in items) _item(it),
                        const SizedBox(height: 8),
                        _couponBox(cart),
                        const SizedBox(height: 16),
                        _summary(cart),
                      ]),
                    ),
      bottomNavigationBar: cart == null || items.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (blocked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('Remove or reduce the items marked above to continue', style: TextStyle(color: context.clr.error, fontSize: AppFontSize.secondary)),
                    ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: context.clr.accent, foregroundColor: context.clr.onAccent),
                    onPressed: blocked
                        ? null
                        : () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const CheckoutScreen()));
                            if (mounted) _load();
                          },
                    child: Text('Checkout · ${ShopService.rupees(cart['total'])}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppFontSize.large)),
                  ),
                ]),
              ),
            ),
    );
  }

  Widget _item(Map<String, dynamic> it) {
    final id = it['id'].toString();
    final product = Map<String, dynamic>.from(it['product'] as Map? ?? {});
    final variant = Map<String, dynamic>.from(it['variant'] as Map? ?? {});
    final attrs = (variant['attributeValues'] as List? ?? []).map((a) => (a as Map)['value']?.toString()).whereType<String>().join(' · ');
    final qty = ShopService.toNum(it['quantity']).toInt();
    final stock = ShopService.toNum(it['availableStock']).toInt();
    final unavailable = it['isAvailable'] == false || stock <= 0;
    final busy = _busyItems.contains(id);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: unavailable ? context.clr.error.withValues(alpha: 0.5) : context.clr.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onTap: product['slug'] == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ShopProductScreen(slug: product['slug'].toString()))),
          child: ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: 76, height: 76, child: ShopImage(product['image']?.toString()))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(product['name']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600)),
            if (attrs.isNotEmpty) Text(attrs, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
            const SizedBox(height: 4),
            Text(ShopService.rupees(it['currentPrice']), style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w700)),
            if (it['priceChanged'] == true)
              Text('Price changed from ${ShopService.rupees(it['priceSnapshot'])}', style: TextStyle(color: context.clr.accentAlt, fontSize: AppFontSize.caption)),
            if (unavailable)
              Text('No longer available', style: TextStyle(color: context.clr.error, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600))
            else if (stock < qty)
              Text('Only $stock left', style: TextStyle(color: context.clr.error, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(children: [
              if (!unavailable)
                QuantityStepper(
                  value: qty,
                  max: stock.clamp(1, 10),
                  enabled: !busy,
                  onChanged: (q) => _run(id, () => ShopService.updateCartItem(id, q)),
                ),
              const Spacer(),
              if (busy)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              else
                TextButton.icon(
                  onPressed: () => _run(id, () => ShopService.removeCartItem(id)),
                  icon: Icon(Icons.delete_outline, size: 18, color: context.clr.txtMuted),
                  label: Text('Remove', style: TextStyle(color: context.clr.txtMuted)),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _couponBox(Map<String, dynamic> cart) {
    final applied = cart['appliedCoupon'] is Map ? Map<String, dynamic>.from(cart['appliedCoupon'] as Map) : null;
    final removedReason = cart['couponRemovedReason']?.toString();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
      child: applied != null
          ? Row(children: [
              Icon(Icons.local_offer, color: context.clr.success, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${applied['code']} applied · you save ${ShopService.rupees(applied['discountAmount'])}',
                    style: TextStyle(color: context.clr.success, fontWeight: FontWeight.w600)),
              ),
              TextButton(onPressed: _couponBusy ? null : () => _applyCoupon(remove: true), child: const Text('Remove')),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (removedReason != null && removedReason.isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(removedReason, style: TextStyle(color: context.clr.accentAlt, fontSize: AppFontSize.secondary))),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _coupon,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(hintText: 'Coupon code', isDense: true, prefixIcon: Icon(Icons.local_offer_outlined)),
                    onSubmitted: (_) => _applyCoupon(),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: _couponBusy ? null : _applyCoupon,
                  child: _couponBusy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Apply'),
                ),
              ]),
            ]),
    );
  }

  Widget _summary(Map<String, dynamic> cart) {
    final discount = ShopService.toNum(cart['discount']);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
      child: Column(children: [
        _summaryRow(context, 'Items', ShopService.rupees(cart['subtotal'])),
        if (discount > 0) _summaryRow(context, 'Coupon discount', '− ${ShopService.rupees(discount)}', color: context.clr.success),
        _summaryRow(context, 'Delivery', 'Free', color: context.clr.success),
        Divider(color: context.clr.divider, height: 20),
        _summaryRow(context, 'Total', ShopService.rupees(cart['total']), bold: true),
      ]),
    );
  }
}

// ── Checkout ──────────────────────────────────────────────────────────────────

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  Map<String, dynamic>? _cart;
  List<Map<String, dynamic>>? _addresses;
  String? _addressId;
  String? _error;
  bool _placing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final results = await Future.wait([ShopService.cart(), ShopService.addresses()]);
      final addresses = results[1] as List<Map<String, dynamic>>;
      if (!mounted) return;
      setState(() {
        _cart = results[0] as Map<String, dynamic>;
        _addresses = addresses;
        if (!addresses.any((a) => a['id'] == _addressId)) {
          _addressId = (addresses.where((a) => a['isDefault'] == true).firstOrNull ?? addresses.firstOrNull)?['id']?.toString();
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _editAddress([Map<String, dynamic>? a]) async {
    final saved = await Navigator.push<Map<String, dynamic>>(context, MaterialPageRoute(builder: (_) => AddressFormScreen(address: a)));
    if (saved == null || !mounted) return;
    _addressId = saved['id']?.toString() ?? _addressId;
    _load();
  }

  Future<void> _place() async {
    final id = _addressId;
    if (id == null || _placing) return;
    setState(() => _placing = true);
    try {
      final order = await ShopService.checkout(id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      // Leave the cart/checkout pages; show the new order
      Navigator.of(context).popUntil((r) => r.isFirst);
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ShopOrderScreen(orderId: order['id'].toString(), justPlaced: true)));
    } catch (e) {
      if (mounted) {
        setState(() => _placing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
        _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = _cart;
    final items = (cart?['items'] as List? ?? []).map((i) => Map<String, dynamic>.from(i as Map)).toList();
    final ready = cart != null && _addresses != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: _error != null
          ? ShopMessage(icon: Icons.cloud_off_rounded, text: _error!, action: 'Retry', onAction: _load)
          : !ready
              ? const ShimmerSkeleton.detail()
              : items.isEmpty
                  ? const ShopMessage(icon: Icons.shopping_bag_outlined, text: 'Your cart is empty')
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                      _section('Deliver to', trailing: TextButton.icon(onPressed: () => _editAddress(), icon: const Icon(Icons.add, size: 18), label: const Text('New address'))),
                      if (_addresses!.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
                          child: Column(children: [
                            Text('Add a delivery address to continue', style: TextStyle(color: context.clr.txtSecondary)),
                            const SizedBox(height: 10),
                            ElevatedButton.icon(onPressed: () => _editAddress(), icon: const Icon(Icons.add_location_alt_outlined), label: const Text('Add address')),
                          ]),
                        ),
                      for (final a in _addresses!) _addressTile(a),
                      const SizedBox(height: 18),
                      _section('Payment'),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.accent)),
                        child: Row(children: [
                          Icon(Icons.radio_button_checked, color: context.clr.accent),
                          const SizedBox(width: 10),
                          Icon(Icons.payments_outlined, color: context.clr.txtSecondary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Cash on Delivery', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
                              Text('Pay when your order arrives', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
                            ]),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 18),
                      _section('Order summary'),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
                        child: Column(children: [
                          for (final it in items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(children: [
                                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 44, height: 44, child: ShopImage((it['product'] as Map?)?['image']?.toString()))),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text('${(it['product'] as Map?)?['name'] ?? ''} × ${it['quantity']}',
                                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.body)),
                                ),
                                const SizedBox(width: 8),
                                Text(ShopService.rupees(ShopService.toNum(it['currentPrice']) * ShopService.toNum(it['quantity'])),
                                    style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600)),
                              ]),
                            ),
                          Divider(color: context.clr.divider, height: 16),
                          _summaryRow(context, 'Items', ShopService.rupees(cart['subtotal'])),
                          if (ShopService.toNum(cart['discount']) > 0)
                            _summaryRow(context, 'Coupon discount', '− ${ShopService.rupees(cart['discount'])}', color: context.clr.success),
                          _summaryRow(context, 'Delivery', 'Free', color: context.clr.success),
                          Divider(color: context.clr.divider, height: 20),
                          _summaryRow(context, 'To pay on delivery', ShopService.rupees(cart['total']), bold: true),
                        ]),
                      ),
                    ]),
      bottomNavigationBar: !ready || items.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: context.clr.accent, foregroundColor: context.clr.onAccent),
                  onPressed: _addressId == null || _placing ? null : _place,
                  child: _placing
                      ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: context.clr.onAccent))
                      : Text('Place order · ${ShopService.rupees(cart['total'])}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppFontSize.large)),
                ),
              ),
            ),
    );
  }

  Widget _section(String title, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Text(title, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.large)),
          const Spacer(),
          if (trailing != null) trailing,
        ]),
      );

  Widget _addressTile(Map<String, dynamic> a) {
    final selected = a['id'] == _addressId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.clr.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _addressId = a['id']?.toString()),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 12, 4, 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: selected ? context.clr.accent : context.clr.border, width: selected ? 1.5 : 1)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? context.clr.accent : context.clr.txtMuted),
              const SizedBox(width: 10),
              Expanded(child: AddressText(a)),
              IconButton(tooltip: 'Edit', icon: Icon(Icons.edit_outlined, size: 20, color: context.clr.txtMuted), onPressed: () => _editAddress(a)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Name, phone and address lines.
class AddressText extends StatelessWidget {
  final Map<String, dynamic> a;
  const AddressText(this.a, {super.key});

  @override
  Widget build(BuildContext context) {
    final lines = [
      a['line1'],
      a['line2'],
      [a['city'], a['state']].where((x) => (x?.toString() ?? '').isNotEmpty).join(', ') + ((a['postalCode']?.toString() ?? '').isNotEmpty ? ' – ${a['postalCode']}' : ''),
    ].map((x) => x?.toString() ?? '').where((x) => x.trim().isNotEmpty).join('\n');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Flexible(child: Text(a['fullName']?.toString() ?? '', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700))),
        if ((a['label']?.toString() ?? '').isNotEmpty) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: context.clr.surfaceLight, borderRadius: BorderRadius.circular(6)),
            child: Text(a['label'].toString(), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
          ),
        ],
      ]),
      const SizedBox(height: 2),
      Text(lines, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4)),
      if ((a['phone']?.toString() ?? '').isNotEmpty) Text('Phone: ${a['phone']}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
    ]);
  }
}

// ── Address form ──────────────────────────────────────────────────────────────

const _indianStates = [
  'Andaman and Nicobar Islands', 'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chandigarh', 'Chhattisgarh',
  'Dadra and Nagar Haveli and Daman and Diu', 'Delhi', 'Goa', 'Gujarat', 'Haryana', 'Himachal Pradesh', 'Jammu and Kashmir',
  'Jharkhand', 'Karnataka', 'Kerala', 'Ladakh', 'Lakshadweep', 'Madhya Pradesh', 'Maharashtra', 'Manipur', 'Meghalaya',
  'Mizoram', 'Nagaland', 'Odisha', 'Puducherry', 'Punjab', 'Rajasthan', 'Sikkim', 'Tamil Nadu', 'Telangana', 'Tripura',
  'Uttar Pradesh', 'Uttarakhand', 'West Bengal',
];

class AddressFormScreen extends StatefulWidget {
  final Map<String, dynamic>? address;
  const AddressFormScreen({super.key, this.address});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.address?['fullName']?.toString());
  late final _phone = TextEditingController(text: widget.address?['phone']?.toString());
  late final _line1 = TextEditingController(text: widget.address?['line1']?.toString());
  late final _line2 = TextEditingController(text: widget.address?['line2']?.toString());
  late final _city = TextEditingController(text: widget.address?['city']?.toString());
  late final _pin = TextEditingController(text: widget.address?['postalCode']?.toString());
  late String? _state = _indianStates.contains(widget.address?['state']) ? widget.address!['state'].toString() : null;
  late String _label = widget.address?['label']?.toString() ?? 'Home';
  late bool _default = widget.address?['isDefault'] == true || widget.address == null;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.address == null) {
      // Start with the account holder's name
      _name.text = context.read<AuthProvider>().user?.name ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _line1, _line2, _city, _pin]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final saved = await ShopService.saveAddress({
        'label': _label,
        'fullName': _name.text.trim(),
        'phone': _phone.text.trim(),
        'line1': _line1.text.trim(),
        if (_line2.text.trim().isNotEmpty || widget.address != null) 'line2': _line2.text.trim(),
        'city': _city.text.trim(),
        'state': _state,
        'postalCode': _pin.text.trim(),
        'country': 'India',
        'type': 'BOTH',
        'isDefault': _default,
      }, id: widget.address?['id']?.toString());
      if (mounted) Navigator.pop(context, saved.isEmpty ? {'id': widget.address?['id']} : saved);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this address?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Delete', style: TextStyle(color: context.clr.error))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ShopService.deleteAddress(widget.address!['id'].toString());
      if (mounted) Navigator.pop(context, <String, dynamic>{});
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final editing = widget.address != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit address' : 'New address'),
        actions: [if (editing) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete)],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name'), validator: _required),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Mobile number'),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(15)],
            validator: (v) => RegExp(r'^\+?[0-9 ]{10,15}$').hasMatch(v?.trim() ?? '') ? null : 'Enter a valid mobile number',
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _line1, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'House no., building, street'), validator: _required),
          const SizedBox(height: 12),
          TextFormField(controller: _line2, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Area, landmark (optional)')),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: TextFormField(controller: _city, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'City'), validator: _required)),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _pin,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                decoration: const InputDecoration(labelText: 'PIN code'),
                validator: (v) => RegExp(r'^[1-9][0-9]{5}$').hasMatch(v?.trim() ?? '') ? null : 'Enter a 6-digit PIN',
              ),
            ),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _state,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'State'),
            items: [for (final s in _indianStates) DropdownMenuItem(value: s, child: Text(s))],
            onChanged: (v) => setState(() => _state = v),
            validator: (v) => v == null ? 'Choose your state' : null,
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 8, children: [
            for (final l in const ['Home', 'Work', 'Other'])
              ChoiceChip(label: Text(l), selected: _label == l, onSelected: (_) => setState(() => _label = l)),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _default,
            activeTrackColor: context.clr.accent,
            onChanged: (v) => setState(() => _default = v),
            title: Text('Use as my default address', style: TextStyle(color: context.clr.txtPrimary)),
          ),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: context.clr.accent, foregroundColor: context.clr.onAccent),
            onPressed: _saving ? null : _save,
            child: _saving
                ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: context.clr.onAccent))
                : const Text('Save address', style: TextStyle(fontWeight: FontWeight.w700, fontSize: AppFontSize.large)),
          ),
        ),
      ),
    );
  }
}
