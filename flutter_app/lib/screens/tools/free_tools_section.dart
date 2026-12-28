import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'blog_screens.dart';
import 'calendar_screens.dart';
import 'love_vastu_screens.dart';
import 'numerology_screen.dart';
import 'tarot_tool_screen.dart';

/// Home screen card with the free tools that are also on grahvarta.com.
class HomeFreeTools extends StatelessWidget {
  const HomeFreeTools({super.key});

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final items = <(IconData, String, Color, VoidCallback)>[
      (Icons.calendar_month_rounded, 'Panchang', const Color(0xFFF2A93B), () => push(const PanchangScreen())),
      (Icons.style_rounded, 'Tarot', context.clr.mystic, () => push(const TarotToolScreen())),
      (Icons.pin_rounded, 'Numerology', context.clr.video, () => push(const NumerologyScreen())),
      (Icons.favorite_rounded, 'Love Match', const Color(0xFFE0457B), () => push(const LoveCalculatorScreen())),
      (Icons.event_available_rounded, 'Subh Muhurat', context.clr.success, () => push(const MuhuratScreen())),
      (Icons.explore_rounded, 'Vastu', const Color(0xFF2BA6A6), () => push(const VastuScreen())),
      (Icons.menu_book_rounded, 'Blog', context.clr.accent, () => push(const BlogListScreen())),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 14, 6, 10),
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.clr.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
            child: Text('Free tools',
                style: TextStyle(fontSize: AppFontSize.subsection, fontWeight: FontWeight.w600, color: context.clr.txtPrimary)),
          ),
          // Rows of four
          for (var r = 0; r < items.length; r += 4)
            Padding(
              padding: EdgeInsets.only(top: r == 0 ? 0 : 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = r; i < r + 4; i++)
                  Expanded(
                    child: i >= items.length
                        ? const SizedBox()
                        : InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: items[i].$4,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(children: [
                                CircleAvatar(
                                    radius: 21,
                                    backgroundColor: items[i].$3.withValues(alpha: 0.13),
                                    child: Icon(items[i].$1, color: items[i].$3, size: 21)),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(items[i].$2,
                                      maxLines: 1,
                                      style: TextStyle(
                                          color: context.clr.txtPrimary, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600, height: 1.2)),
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
