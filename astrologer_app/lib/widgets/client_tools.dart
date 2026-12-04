import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../services/chat_tools_service.dart';
import '../services/socket_service.dart';
import '../theme/app_theme.dart';

Future<T?> _sheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.clr.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => child,
    );

// ── Approach a past client ────────────────────────────────────────────────────

/// "Message client": a note (and optionally one of the astrologer's saved remedies) sent to a past
/// client as a notification. Tapping it opens the chat with this astrologer in the user app.
class ApproachUserSheet extends StatefulWidget {
  final String userId;
  final String userName;
  const ApproachUserSheet({super.key, required this.userId, required this.userName});

  static Future<void> show(BuildContext context, {required String userId, required String userName}) =>
      _sheet(context, ApproachUserSheet(userId: userId, userName: userName));

  @override
  State<ApproachUserSheet> createState() => _ApproachUserSheetState();
}

class _ApproachUserSheetState extends State<ApproachUserSheet> {
  final _msg = TextEditingController();
  List<Remedy> _remedies = const [];
  Remedy? _remedy;
  List<dynamic> _sent = const [];
  int _limit = 2;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ChatToolsService.instance.load().then((t) { if (mounted) setState(() => _remedies = t.remedies); }).catchError((_) {});
    ApiService.listApproaches(widget.userId).then((r) {
      if (mounted) setState(() { _sent = (r['data'] as List?) ?? const []; _limit = (r['per_day_limit'] as num?)?.toInt() ?? 2; });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msg.text.trim();
    if (text.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Write a message first')));
      return;
    }
    setState(() => _busy = true);
    try {
      await ApiService.approachUser(widget.userId, text, remedyId: _remedy?.id);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sent to ${widget.userName}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Message ${widget.userName}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('They get it as a notification and can tap it to chat with you. Up to $_limit messages a day per client.',
                style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
            const SizedBox(height: 14),
            TextField(
              controller: _msg,
              maxLines: 4,
              maxLength: 500,
              style: TextStyle(color: context.clr.txtPrimary),
              decoration: const InputDecoration(hintText: 'e.g. Your Shani period starts next week. Shall we talk about remedies?'),
            ),
            if (_remedies.isNotEmpty) ...[
              const SizedBox(height: 4),
              DropdownButtonFormField<Remedy?>(
                initialValue: _remedy,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Attach a remedy (optional)'),
                items: [
                  const DropdownMenuItem<Remedy?>(value: null, child: Text('No remedy')),
                  for (final r in _remedies) DropdownMenuItem<Remedy?>(value: r, child: Text(r.title, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (r) => setState(() => _remedy = r),
              ),
              if (_remedy != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_remedy!.body, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
                ),
            ],
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _busy ? null : _send,
              icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
              label: const Text('Send notification'),
            ),
            if (_sent.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text('Sent before', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
              for (final m in _sent.take(5))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('• ${m['message']}${m['remedy_title'] != null ? '  (+ ${m['remedy_title']})' : ''}',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
                ),
            ],
          ]),
        ),
      ),
    );
  }
}

// ── Pin a pooja / shop product on top of the chat ─────────────────────────────

/// Choose what the user sees pinned on top of your chat: a pooja and a product from the store.
/// Your coupon code (users get a discount on pooja bookings and store orders) is always shown there too.
class PinCardSheet extends StatefulWidget {
  final String userId;
  final String userName;
  const PinCardSheet({super.key, required this.userId, required this.userName});

  static Future<void> show(BuildContext context, {required String userId, required String userName}) =>
      _sheet(context, PinCardSheet(userId: userId, userName: userName));

  @override
  State<PinCardSheet> createState() => _PinCardSheetState();
}

class _PinCardSheetState extends State<PinCardSheet> {
  Map<String, dynamic>? _card;
  List<dynamic> _poojas = const [];
  List<dynamic> _products = const [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        ApiService.getChatCardFor(widget.userId),
        ApiService.getPoojaCatalogue().catchError((_) => <dynamic>[]),
        ApiService.getStoreProducts().catchError((_) => <dynamic>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _card = results[0] as Map<String, dynamic>;
        _poojas = results[1] as List<dynamic>;
        _products = results[2] as List<dynamic>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _save({Object? poojaId = _unset, Object? product = _unset}) async {
    setState(() => _busy = true);
    try {
      final c = await ApiService.setChatCard(
        widget.userId,
        poojaId: identical(poojaId, _unset) ? ApiService.keepValue : poojaId,
        product: identical(product, _unset) ? ApiService.keepValue : product,
      );
      if (mounted) setState(() => _card = c);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const Object _unset = Object();

  @override
  Widget build(BuildContext context) {
    final card = _card;
    final pooja = card?['pooja'] as Map?;
    final product = card?['product'] as Map?;
    final coupon = card?['coupon'] as Map?;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 20, 20, 20), children: [
          Text('Pin on chat with ${widget.userName}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('${widget.userName} sees these in a small card on top of your chat and can tap them to open.',
              style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
          const SizedBox(height: 14),
          if (card == null && _error == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (_error != null) Text(_error!, style: TextStyle(color: context.clr.error)),
          if (card != null) ...[
            _section(
              icon: Icons.confirmation_number_rounded,
              title: 'Your coupon code',
              value: coupon == null ? 'Coupon codes are switched off right now.' : '${coupon['code']} · ${coupon['summary'] ?? ''}',
              trailing: coupon == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: coupon['code'].toString()));
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Coupon code ${coupon['code']} copied')));
                      },
                    ),
            ),
            const SizedBox(height: 10),
            _section(
              icon: Icons.local_florist_rounded,
              title: 'Pooja',
              value: pooja == null ? 'None pinned' : '${pooja['name']} · ₹${(pooja['price'] as num?)?.toStringAsFixed(0) ?? ''}',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (pooja != null) IconButton(tooltip: 'Remove', icon: const Icon(Icons.close_rounded, size: 18), onPressed: _busy ? null : () => _save(poojaId: null)),
                TextButton(onPressed: _busy || _poojas.isEmpty ? null : _pickPooja, child: Text(pooja == null ? 'Choose' : 'Change')),
              ]),
            ),
            const SizedBox(height: 10),
            _section(
              icon: Icons.shopping_bag_rounded,
              title: 'Product from the store',
              value: product == null ? 'None pinned' : '${product['name']}${product['price'] != null ? ' · ₹${(product['price'] as num).toStringAsFixed(0)}' : ''}',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (product != null) IconButton(tooltip: 'Remove', icon: const Icon(Icons.close_rounded, size: 18), onPressed: _busy ? null : () => _save(product: null)),
                TextButton(onPressed: _busy || _products.isEmpty ? null : _pickProduct, child: Text(product == null ? 'Choose' : 'Change')),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _section({required IconData icon, required String title, required String value, Widget? trailing}) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
        child: Row(children: [
          Icon(icon, color: context.clr.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(value, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.body)),
            ]),
          ),
          if (trailing != null) trailing,
        ]),
      );

  Future<void> _pickPooja() async {
    final picked = await _pickFrom<Map>(
      'Choose a pooja',
      _poojas.cast<Map>(),
      (p) => ListTile(
        leading: const Icon(Icons.local_florist_rounded),
        title: Text('${p['name']}'),
        subtitle: Text('₹${(num.tryParse('${p['price']}') ?? 0).toStringAsFixed(0)}${p['category'] != null ? ' · ${p['category']}' : ''}'),
      ),
    );
    if (picked != null) await _save(poojaId: picked['id']);
  }

  Future<void> _pickProduct() async {
    final picked = await _pickFrom<Map>(
      'Choose a product',
      _products.cast<Map>(),
      (p) => ListTile(
        leading: p['image'] != null
            ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network('${p['image']}', width: 44, height: 44, fit: BoxFit.cover))
            : const Icon(Icons.shopping_bag_rounded),
        title: Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('₹${(p['price'] as num? ?? 0).toStringAsFixed(0)}'),
      ),
    );
    if (picked != null) {
      await _save(product: {'slug': picked['slug'], 'name': picked['name'], 'image': picked['image'], 'price': picked['price']});
    }
  }

  Future<T?> _pickFrom<T>(String title, List<T> items, Widget Function(T) tile) => showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.clr.surface,
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.all(16), child: Text(title, style: TextStyle(color: ctx.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold))),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (_, i) => InkWell(onTap: () => Navigator.pop(ctx, items[i]), child: tile(items[i])),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// Strip on top of the astrologer's chat showing what the user sees pinned (code, pooja, product).
/// Tap to change it. Stays in sync via the `chat_card_updated` socket event.
class AstroPinnedStrip extends StatefulWidget {
  final String userId;
  final String userName;
  const AstroPinnedStrip({super.key, required this.userId, required this.userName});

  @override
  State<AstroPinnedStrip> createState() => _AstroPinnedStripState();
}

class _AstroPinnedStripState extends State<AstroPinnedStrip> {
  Map<String, dynamic>? _card;

  @override
  void initState() {
    super.initState();
    _load();
    SocketService.instance.on('chat_card_updated', _onUpdate);
  }

  @override
  void dispose() {
    SocketService.instance.offHandler('chat_card_updated', _onUpdate);
    super.dispose();
  }

  void _onUpdate(dynamic d) {
    if (d is Map && d['user_id']?.toString() == widget.userId && mounted) setState(() => _card = Map<String, dynamic>.from(d));
  }

  Future<void> _load() async {
    try {
      final c = await ApiService.getChatCardFor(widget.userId);
      if (mounted) setState(() => _card = c);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = _card;
    final parts = <String>[
      if (c?['coupon'] != null) 'Code ${(c!['coupon'] as Map)['code']}',
      if (c?['pooja'] != null) '${(c!['pooja'] as Map)['name']}',
      if (c?['product'] != null) '${(c!['product'] as Map)['name']}',
    ];
    return Material(
      color: context.clr.card,
      child: InkWell(
        onTap: () async {
          await PinCardSheet.show(context, userId: widget.userId, userName: widget.userName);
          _load();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.clr.border))),
          child: Row(children: [
            Icon(Icons.push_pin_rounded, size: 16, color: context.clr.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                parts.isEmpty ? 'Pin a pooja or product for ${widget.userName}' : 'Pinned: ${parts.join(' · ')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600),
              ),
            ),
            Text(parts.isEmpty ? 'Add' : 'Edit', style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}
