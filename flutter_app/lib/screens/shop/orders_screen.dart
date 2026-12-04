import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/shop_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shimmer.dart';
import '../../widgets/support_contact.dart';
import 'cart_screen.dart';
import 'shop_screen.dart';

String _date(dynamic iso, {bool time = false}) {
  final d = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
  if (d == null) return '';
  return DateFormat(time ? 'd MMM yyyy, h:mm a' : 'd MMM yyyy').format(d);
}

Color _statusColor(BuildContext context, String? s) {
  switch (s) {
    case 'DELIVERED':
    case 'COMPLETED':
      return context.clr.success;
    case 'CANCELLED':
    case 'REFUNDED':
    case 'FAILED_DELIVERY':
    case 'COD_REFUSED':
    case 'RETURNED':
      return context.clr.error;
    default:
      return context.clr.accent;
  }
}

class _StatusChip extends StatelessWidget {
  final String? status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    final c = _statusColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(ShopService.statusLabel(status), style: TextStyle(color: c, fontSize: AppFontSize.caption, fontWeight: FontWeight.w700)),
    );
  }
}

String? _itemImage(Map<String, dynamic> it) {
  final imgs = ((it['product'] as Map?)?['images'] as List?) ?? const [];
  for (final i in imgs) {
    final url = ((i as Map)['media'] as Map?)?['url']?.toString();
    if (url != null) return url;
  }
  return null;
}

// ── Orders list ───────────────────────────────────────────────────────────────

class ShopOrdersScreen extends StatefulWidget {
  const ShopOrdersScreen({super.key});

  @override
  State<ShopOrdersScreen> createState() => _ShopOrdersScreenState();
}

class _ShopOrdersScreenState extends State<ShopOrdersScreen> {
  final _orders = <Map<String, dynamic>>[];
  int _page = 1, _totalPages = 1;
  bool _loading = true, _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _error = null;
      }
    });
    try {
      final page = more ? _page + 1 : 1;
      final r = await ShopService.orders(page: page);
      if (!mounted) return;
      setState(() {
        if (!more) _orders.clear();
        _orders.addAll(r.items);
        _page = page;
        _totalPages = r.totalPages;
      });
    } catch (e) {
      if (mounted && !more) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My orders')),
      body: _loading
          ? const ShimmerSkeleton.list()
          : _error != null
              ? ShopMessage(icon: Icons.cloud_off_rounded, text: _error!, action: 'Retry', onAction: _load)
              : _orders.isEmpty
                  ? ShopMessage(
                      icon: Icons.receipt_long_outlined,
                      text: 'No orders yet',
                      action: 'Browse the store',
                      onAction: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ShopScreen())),
                    )
                  : RefreshIndicator(
                      onRefresh: () => _load(),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n.metrics.pixels > n.metrics.maxScrollExtent - 300 && !_loadingMore && _page < _totalPages) _load(more: true);
                          return false;
                        },
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: _orders.length + (_loadingMore ? 1 : 0),
                          itemBuilder: (_, i) => i >= _orders.length
                              ? const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
                              : _tile(_orders[i]),
                        ),
                      ),
                    ),
    );
  }

  Widget _tile(Map<String, dynamic> o) {
    final items = (o['items'] as List? ?? []).map((i) => Map<String, dynamic>.from(i as Map)).toList();
    final first = items.firstOrNull;
    final more = items.length - 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: context.clr.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => ShopOrderScreen(orderId: o['id'].toString())));
            if (mounted) _load();
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: 64, height: 64, child: ShopImage(first == null ? null : _itemImage(first)))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    '${first?['productNameSnapshot'] ?? 'Order'}${more > 0 ? ' + $more more' : ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text('#${o['orderNumber']} · ${_date(o['placedAt'])}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                  const SizedBox(height: 6),
                  Row(children: [
                    _StatusChip(o['status']?.toString()),
                    const Spacer(),
                    Text(ShopService.rupees(o['total']), style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── One order ─────────────────────────────────────────────────────────────────

class ShopOrderScreen extends StatefulWidget {
  final String orderId;
  final bool justPlaced;
  const ShopOrderScreen({super.key, required this.orderId, this.justPlaced = false});

  @override
  State<ShopOrderScreen> createState() => _ShopOrderScreenState();
}

class _ShopOrderScreenState extends State<ShopOrderScreen> {
  Map<String, dynamic>? _o;
  String? _error;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final o = await ShopService.order(widget.orderId);
      if (mounted) setState(() => _o = o);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: TextField(controller: reason, maxLength: 200, decoration: const InputDecoration(hintText: 'Reason (optional)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep order')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Cancel order', style: TextStyle(color: context.clr.error))),
        ],
      ),
    );
    final text = reason.text;
    reason.dispose();
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await ShopService.cancelOrder(widget.orderId, reason: text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Order cancelled')));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    return Scaffold(
      appBar: AppBar(title: Text(o == null ? 'Order' : 'Order #${o['orderNumber']}')),
      body: _error != null
          ? ShopMessage(icon: Icons.cloud_off_rounded, text: _error!, action: 'Retry', onAction: _load)
          : o == null
              ? const ShimmerSkeleton.detail()
              : RefreshIndicator(onRefresh: _load, child: _details(o)),
    );
  }

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
        child: child,
      );

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.large)),
      );

  Widget _details(Map<String, dynamic> o) {
    final items = (o['items'] as List? ?? []).map((i) => Map<String, dynamic>.from(i as Map)).toList();
    final history = (o['statusHistory'] as List? ?? []).map((h) => Map<String, dynamic>.from(h as Map)).toList()
      ..sort((a, b) => (a['changedAt']?.toString() ?? '').compareTo(b['changedAt']?.toString() ?? ''));
    final payment = o['payment'] is Map ? Map<String, dynamic>.from(o['payment'] as Map) : null;
    final address = o['shippingAddress'] is Map ? Map<String, dynamic>.from(o['shippingAddress'] as Map) : null;
    final status = o['status']?.toString();
    final shipped = items.where((i) => (i['trackingNumber'] ?? i['courierPartner'] ?? i['customCourierName'] ?? i['deliveryPersonName']) != null).toList();
    final isCod = payment?['method'] == 'COD';

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      if (widget.justPlaced)
        _card(
          child: Row(children: [
            Icon(Icons.check_circle_rounded, color: context.clr.success, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Order placed', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.subsection)),
                Text(isCod ? 'Pay ${ShopService.rupees(o['total'])} in cash when it arrives. We\'ll keep you updated here.' : 'We\'ll keep you updated here.',
                    style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
              ]),
            ),
          ]),
        ),
      _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _StatusChip(status),
            const Spacer(),
            Text(_date(o['placedAt'], time: true), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
          ]),
          if ((o['cancelReason'] ?? o['rejectionReason']) != null) ...[
            const SizedBox(height: 8),
            Text('Reason: ${o['cancelReason'] ?? o['rejectionReason']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
          ],
          if (history.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (var i = 0; i < history.length; i++)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Column(children: [
                  Icon(Icons.circle, size: 12, color: i == history.length - 1 ? _statusColor(context, history[i]['status']?.toString()) : context.clr.txtMuted),
                  if (i < history.length - 1) Container(width: 2, height: 30, color: context.clr.border),
                ]),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(ShopService.statusLabel(history[i]['status']?.toString()), style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600, fontSize: AppFontSize.body)),
                      Text(
                        [_date(history[i]['changedAt'], time: true), if ((history[i]['note']?.toString() ?? '').isNotEmpty) history[i]['note'].toString()].join(' · '),
                        style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption),
                      ),
                    ]),
                  ),
                ),
              ]),
          ],
        ]),
      ),
      if (shipped.isNotEmpty)
        _card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('Delivery'),
            for (final i in shipped) ...[
              if (i['dispatchMethod'] == 'SELF_DELIVERY')
                Text('Delivered by ${i['deliveryPersonName'] ?? 'the seller'}${i['deliveryPersonPhone'] != null ? ' · ${i['deliveryPersonPhone']}' : ''}',
                    style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.body))
              else
                Text('${i['customCourierName'] ?? i['courierPartner'] ?? 'Courier'}${i['trackingNumber'] != null ? ' · Tracking no. ${i['trackingNumber']}' : ''}',
                    style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.body)),
              if (i['expectedDeliveryDate'] != null)
                Text('Expected by ${_date(i['expectedDeliveryDate'])}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
              const SizedBox(height: 6),
            ],
          ]),
        ),
      _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Items'),
          for (final it in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 52, height: 52, child: ShopImage(_itemImage(it)))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(it['productNameSnapshot']?.toString() ?? '', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600, fontSize: AppFontSize.body)),
                    Builder(builder: (_) {
                      final attrs = ((it['variantSnapshot'] as Map?)?['attributes'] as List? ?? []).map((a) => (a as Map)['value']?.toString()).whereType<String>().join(' · ');
                      return Text([if (attrs.isNotEmpty) attrs, 'Qty ${it['quantity']}'].join(' · '), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption));
                    }),
                    if (it['status'] != null && it['status'] != status)
                      Padding(padding: const EdgeInsets.only(top: 4), child: _StatusChip(it['status'].toString())),
                  ]),
                ),
                Text(ShopService.rupees(it['totalPrice']), style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600)),
              ]),
            ),
          Divider(color: context.clr.divider, height: 16),
          _row('Items', ShopService.rupees(o['subtotal'])),
          if (ShopService.toNum(o['discount']) > 0) _row('Discount${o['couponCode'] != null ? ' (${o['couponCode']})' : ''}', '− ${ShopService.rupees(o['discount'])}'),
          _row('Delivery', ShopService.toNum(o['shippingFee']) > 0 ? ShopService.rupees(o['shippingFee']) : 'Free'),
          if (ShopService.toNum(o['tax']) > 0) _row('Tax', ShopService.rupees(o['tax'])),
          _row('Total', ShopService.rupees(o['total']), bold: true),
        ]),
      ),
      if (payment != null)
        _card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('Payment'),
            Text(isCod ? 'Cash on Delivery' : payment['method'].toString(), style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600)),
            Text(
              const {'PAID': 'Paid', 'CAPTURED': 'Paid', 'UNPAID': 'To be paid on delivery', 'PENDING': 'Pending', 'FAILED': 'Failed', 'REFUNDED': 'Refunded'}[payment['status']] ??
                  payment['status'].toString(),
              style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary),
            ),
          ]),
        ),
      if (address != null)
        _card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _title('Delivery address'),
            AddressText(address),
          ]),
        ),
      if (ShopService.canCancel(status))
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: context.clr.error, side: BorderSide(color: context.clr.error)),
          onPressed: _cancelling ? null : _cancel,
          child: _cancelling ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Cancel order'),
        ),
      const SizedBox(height: 8),
      const SizedBox(height: 8),
      Text('Questions about this order? Contact GrahVarta support:', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
      const SizedBox(height: 8),
      SupportContactCard(subject: 'Store order ${o['orderNumber'] ?? ''}'.trim()),
    ]);
  }

  Widget _row(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(label, style: TextStyle(color: bold ? context.clr.txtPrimary : context.clr.txtSecondary, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
          const Spacer(),
          Text(value, style: TextStyle(color: context.clr.txtPrimary, fontWeight: bold ? FontWeight.w700 : FontWeight.w600)),
        ]),
      );
}
