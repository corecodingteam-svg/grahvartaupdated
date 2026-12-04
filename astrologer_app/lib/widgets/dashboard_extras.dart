import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Tutorial videos for astrologers (managed in the admin panel). Hidden when there are none.
class AstroTutorialsCard extends StatefulWidget {
  const AstroTutorialsCard({super.key});

  @override
  State<AstroTutorialsCard> createState() => AstroTutorialsCardState();
}

class AstroTutorialsCardState extends State<AstroTutorialsCard> {
  List<dynamic> _videos = const [];

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final v = await ApiService.getTutorials(audience: 'astrologer');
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
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Tutorials', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        SizedBox(
          height: rowHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _videos.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final v = Map<String, dynamic>.from(_videos[i] as Map);
              final thumb = v['thumbnail_url']?.toString();
              return GestureDetector(
                onTap: () => launchUrl(Uri.parse(v['video_url'].toString()), mode: LaunchMode.externalApplication),
                child: SizedBox(
                  width: cardWidth,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(fit: StackFit.expand, children: [
                          if (thumb != null) Image.network(thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: context.clr.surface)) else Container(color: context.clr.surface),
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
                    Text(v['title'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.txtPrimary, fontSize: titleSize, fontWeight: FontWeight.w600, height: titleHeight)),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// "Message conversations are end-to-end encrypted" note.
class SecureNoteCard extends StatelessWidget {
  const SecureNoteCard({super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 20),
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
      );
}
