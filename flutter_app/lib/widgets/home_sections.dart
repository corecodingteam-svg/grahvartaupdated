import 'package:flutter/material.dart';
import '../screens/shop/shop_screen.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/astrologer.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../screens/home/main_screen.dart';
import '../screens/horoscope/my_horoscope_screen.dart';
import '../screens/reports/unlocked_reports_screen.dart';
import '../screens/booking/book_session_screen.dart';
import '../screens/pooja/pooja_screens.dart';
import '../screens/consultation/chat_history_screen.dart';
import '../screens/consultation/thread_screen.dart';


Future<void> _openExternal(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// White rounded card with a title row, used by every home section.
class HomeSectionCard extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget child;
  final EdgeInsets padding;
  const HomeSectionCard({super.key, required this.title, required this.child, this.actionLabel, this.onAction, this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14)});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.clr.border)),
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppFontSize.subsection, fontWeight: FontWeight.w600, color: context.clr.txtPrimary))),
            if (actionLabel != null)
              GestureDetector(onTap: onAction, child: Text(actionLabel!, style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.body, fontWeight: FontWeight.w500))),
          ]),
          const SizedBox(height: 12),
          child,
        ]),
      ),
    );
  }
}

// ── 1. Quick icons: Kundli, My horoscope, My reports, Book session, Book pooja, Gemstones ──

class HomeQuickIcons extends StatelessWidget {
  const HomeQuickIcons({super.key});

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final items = <(IconData, String, Color, VoidCallback)>[
      (Icons.auto_awesome_rounded, 'Kundli', context.clr.accent, () => mainTabNotifier.value = 4),
      (Icons.wb_sunny_rounded, 'My Horoscope', const Color(0xFFF2A93B), () => push(const MyHoroscopeScreen())),
      (Icons.article_rounded, 'My Reports', context.clr.video, () => push(const UnlockedReportsScreen())),
      (Icons.event_available_rounded, 'Book Session', context.clr.success, () => push(const BookSessionScreen())),
      (Icons.local_florist_rounded, 'Book Pooja', context.clr.mystic, () => push(const PoojaListScreen())),
      (Icons.diamond_rounded, 'Gemstones', const Color(0xFF2BA6A6), () => push(const ShopScreen(categorySlug: 'gemstones'))),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.clr.border)),
        // Two rows of three
        child: Column(children: [
          for (var r = 0; r < items.length; r += 3)
            Padding(
              padding: EdgeInsets.only(top: r == 0 ? 0 : 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final it in items.skip(r).take(3))
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: it.$4,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(children: [
                          CircleAvatar(radius: 24, backgroundColor: it.$3.withValues(alpha: 0.14), child: Icon(it.$1, color: it.$3, size: 24)),
                          const SizedBox(height: 7),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(it.$2, textAlign: TextAlign.center, maxLines: 1,
                                style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600, height: 1.2)),
                          ),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ── 3. Session history (calls and chats with astrologers) ─────────────────────

class HomeRecentSessions extends StatefulWidget {
  const HomeRecentSessions({super.key});

  @override
  State<HomeRecentSessions> createState() => HomeRecentSessionsState();
}

class HomeRecentSessionsState extends State<HomeRecentSessions> {
  List<Consultation>? _items;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final all = await ApiService.getConsultationHistory(limit: 20);
      // Latest session per astrologer, newest first
      final seen = <String>{};
      final list = <Consultation>[];
      for (final c in all) {
        if (c.startedAt == null || !seen.add(c.astrologerId)) continue;
        list.add(c);
      }
      if (mounted) setState(() => _items = list.take(10).toList());
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    }
  }

  String _ago(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 60) return '${diff.inMinutes.clamp(1, 59)}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${d.day}/${d.month}';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null || items.isEmpty) return const SizedBox.shrink(); // nothing to show for new users
    return HomeSectionCard(
      title: 'Your sessions',
      actionLabel: 'See all',
      onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatHistoryScreen())),
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 12),
      child: SizedBox(
        height: 112,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final c = items[i];
            final name = (c.astrologerName ?? 'Astrologer').trim();
            final icon = c.type == 'video' ? Icons.videocam_rounded : c.type == 'voice' ? Icons.call_rounded : Icons.chat_bubble_rounded;
            final hasAvatar = (c.astrologerAvatar ?? '').isNotEmpty;
            return GestureDetector(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ThreadScreen(
                    astrologerId: c.astrologerId, astrologerName: name, astrologerAvatar: c.astrologerAvatar, rating: 0))),
              child: SizedBox(
                width: 82,
                child: Column(children: [
                  Stack(clipBehavior: Clip.none, children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: context.clr.accent.withValues(alpha: 0.15),
                      backgroundImage: hasAvatar ? NetworkImage(c.astrologerAvatar!) : null,
                      child: hasAvatar ? null : Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w700, fontSize: AppFontSize.subsection)),
                    ),
                    Positioned(
                      right: -2, bottom: -2,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: context.clr.accent, shape: BoxShape.circle, border: Border.all(color: context.clr.card, width: 2)),
                        child: Icon(icon, size: 11, color: context.clr.onAccent),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text(name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.caption, fontWeight: FontWeight.w500)),
                  Text(_ago(c.startedAt ?? c.createdAt), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ── 4. Store (products from shops.grahvarta.com) ──────────────────────────────

class HomeStoreCard extends StatefulWidget {
  const HomeStoreCard({super.key});

  @override
  State<HomeStoreCard> createState() => HomeStoreCardState();
}

class HomeStoreCardState extends State<HomeStoreCard> {
  List<dynamic>? _products;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final p = await ApiService.getStoreProducts(limit: 12);
      if (mounted) setState(() => _products = p);
    } catch (_) {
      if (mounted) setState(() => _products = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = _products;
    if (products != null && products.isEmpty) return const SizedBox.shrink();
    return HomeSectionCard(
      title: 'GrahVarta Store',
      actionLabel: 'Visit store',
      onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopScreen())),
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
      child: SizedBox(
        height: 196,
        child: products == null
            ? Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: context.clr.accent)))
            : ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: products.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final p = Map<String, dynamic>.from(products[i] as Map);
                  final price = (p['price'] as num?) ?? 0;
                  final mrp = p['compare_at_price'] as num?;
                  return GestureDetector(
                    onTap: () => p['slug'] != null
                        ? Navigator.push(context, MaterialPageRoute(builder: (_) => ShopProductScreen(slug: p['slug'].toString())))
                        : _openExternal(p['url'].toString()),
                    child: Container(
                      width: 132,
                      decoration: BoxDecoration(color: context.clr.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
                      clipBehavior: Clip.antiAlias,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        AspectRatio(
                          aspectRatio: 1.15,
                          child: p['image'] != null
                              ? Image.network(p['image'].toString(), fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(Icons.image_not_supported_outlined, color: context.clr.txtMuted))
                              : Icon(Icons.shopping_bag_outlined, color: context.clr.txtMuted),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 7, 8, 0),
                          child: Text(p['name'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                              style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600, height: 1.25)),
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text('₹${price.toStringAsFixed(0)}', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w700, fontSize: AppFontSize.secondary)),
                            if (mrp != null && mrp > price) ...[
                              const SizedBox(width: 5),
                              Text('₹${mrp.toStringAsFixed(0)}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro, decoration: TextDecoration.lineThrough)),
                            ],
                          ]),
                        ),
                      ]),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

// ── 5. Tutorial videos (managed in the admin panel) ───────────────────────────

class HomeTutorialsCard extends StatefulWidget {
  final String audience; // 'user' | 'astrologer'
  const HomeTutorialsCard({super.key, this.audience = 'user'});

  @override
  State<HomeTutorialsCard> createState() => HomeTutorialsCardState();
}

class HomeTutorialsCardState extends State<HomeTutorialsCard> {
  List<dynamic> _videos = const [];

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final v = await ApiService.getTutorials(audience: widget.audience);
      if (mounted) setState(() => _videos = v);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_videos.isEmpty) return const SizedBox.shrink();
    // Card = 16:9 thumbnail (200 wide) + gap + up to two title lines, sized
    // from the real font scale so large system text doesn't overflow.
    const cardWidth = 200.0, titleSize = AppFontSize.secondary, titleHeight = 1.3;
    final titleLine = MediaQuery.textScalerOf(context).scale(titleSize) * titleHeight;
    final rowHeight = cardWidth * 9 / 16 + 6 + titleLine * 2 + 4;
    return HomeSectionCard(
      title: 'How to use GrahVarta',
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
      child: SizedBox(
        height: rowHeight,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _videos.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final v = Map<String, dynamic>.from(_videos[i] as Map);
            final thumb = v['thumbnail_url']?.toString();
            return GestureDetector(
              onTap: () => _openExternal(v['video_url'].toString()),
              child: SizedBox(
                width: cardWidth,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(fit: StackFit.expand, children: [
                        if (thumb != null)
                          Image.network(thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: context.clr.surface))
                        else
                          Container(color: context.clr.surface),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), shape: BoxShape.circle),
                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 26),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(v['title'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.clr.txtPrimary, fontSize: titleSize, fontWeight: FontWeight.w600, height: titleHeight)),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ── 6. Privacy note ───────────────────────────────────────────────────────────

class HomeSecureNote extends StatelessWidget {
  const HomeSecureNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: context.clr.success.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.clr.success.withValues(alpha: 0.3)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_rounded, color: context.clr.success, size: 22),
          const SizedBox(width: 12),
          Flexible(
            child: Text('Message conversations are end-to-end encrypted, with secure data support.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4, fontWeight: FontWeight.w500)),
          ),
        ]),
      ),
    );
  }
}
