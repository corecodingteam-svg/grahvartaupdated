import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../services/socket_service.dart';
import '../theme/app_theme.dart';
import '../utils/deep_links.dart';

/// Small sticky card on top of a chat with an astrologer: their coupon code ("Use coupon code …"),
/// the pooja they suggested and a shop product they picked. Every item is a deep link.
/// Updates live when the astrologer changes it (socket `chat_card_updated`).
class ChatPinnedCard extends StatefulWidget {
  final String astrologerId;
  const ChatPinnedCard({super.key, required this.astrologerId});

  @override
  State<ChatPinnedCard> createState() => _ChatPinnedCardState();
}

class _ChatPinnedCardState extends State<ChatPinnedCard> {
  Map<String, dynamic>? _card;
  bool _collapsed = false;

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

  void _onUpdate(dynamic data) {
    if (data is! Map || data['astrologer_id']?.toString() != widget.astrologerId || !mounted) return;
    setState(() { _card = Map<String, dynamic>.from(data); _collapsed = false; });
  }

  Future<void> _load() async {
    try {
      final c = await ApiService.getChatCard(widget.astrologerId);
      if (mounted) setState(() => _card = c);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = _card;
    if (c == null || c['empty'] == true) return const SizedBox.shrink();
    final coupon = c['coupon'] as Map?;
    final pooja = c['pooja'] as Map?;
    final product = c['product'] as Map?;

    final chips = <Widget>[
      if (coupon != null)
        _chip(
          icon: Icons.confirmation_number_rounded,
          color: context.clr.success,
          title: 'Use coupon code ${coupon['code']}',
          subtitle: '${coupon['summary'] ?? ''}',
          onTap: () {
            Clipboard.setData(ClipboardData(text: coupon['code'].toString()));
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Code ${coupon['code']} copied. Enter it when you start a chat or call.')));
          },
        ),
      if (pooja != null)
        _chip(
          icon: Icons.local_florist_rounded,
          color: context.clr.mystic,
          title: '${pooja['name']}',
          subtitle: 'Suggested pooja · ₹${(pooja['price'] as num?)?.toStringAsFixed(0) ?? ''}',
          onTap: () => DeepLinks.open(context, DeepLinks.link('pooja', pooja['id'].toString())),
        ),
      if (product != null)
        _chip(
          icon: Icons.shopping_bag_rounded,
          color: context.clr.accent,
          image: product['image']?.toString(),
          title: '${product['name']}',
          subtitle: product['price'] != null ? 'From the store · ₹${(product['price'] as num).toStringAsFixed(0)}' : 'From the store',
          onTap: () => DeepLinks.open(context, product['url'].toString()),
        ),
    ];

    return Material(
      color: context.clr.card,
      elevation: 1,
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.clr.border))),
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.push_pin_rounded, size: 14, color: context.clr.txtMuted),
            const SizedBox(width: 4),
            Expanded(child: Text('Recommended by your astrologer', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600))),
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              onPressed: () => setState(() => _collapsed = !_collapsed),
              icon: Icon(_collapsed ? Icons.expand_more_rounded : Icons.expand_less_rounded, color: context.clr.txtMuted),
            ),
          ]),
          if (!_collapsed)
            SizedBox(
              height: 56,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: chips.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => chips[i],
              ),
            ),
        ]),
      ),
    );
  }

  Widget _chip({required IconData icon, required Color color, required String title, required String subtitle, required VoidCallback onTap, String? image}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 240),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.3))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (image != null && image.isNotEmpty)
            ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(image, width: 38, height: 38, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(icon, color: color)))
          else
            Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Flexible(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w700)),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
            ]),
          ),
        ]),
      ),
    );
  }
}
