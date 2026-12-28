import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'tools_common.dart';

/// Today's Panchang (grahvarta.com, same as the website).
class PanchangScreen extends StatefulWidget {
  const PanchangScreen({super.key});
  @override
  State<PanchangScreen> createState() => _PanchangScreenState();
}

class _PanchangScreenState extends State<PanchangScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await ToolsApi.get('panchang');
      if (mounted) setState(() => _data = d);
    } on ToolsApiError {
      if (mounted) setState(() => _data = null);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final d = _data;
    final gold = context.clr.accentAlt;
    return ToolScaffold(title: 'Today’s Panchang', children: [
      ToolIntro(
        icon: Icons.calendar_month_rounded,
        color: const Color(0xFFF2A93B),
        text: '${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]} ${now.year}. Tithi, Nakshatra, Yoga, Karana and the day’s key timings.',
      ),
      if (_loading)
        const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: Center(child: CircularProgressIndicator()))
      else if (d == null)
        ToolUnavailable(message: 'Today’s Panchang couldn’t be loaded right now. Please try again in a little while.', onRetry: _load)
      else ...[
        // Two rows of two; each pair as tall as its longer name
        for (final pair in const [[('Tithi', 'tithi'), ('Nakshatra', 'nakshatra')], [('Yoga', 'yoga'), ('Karana', 'karana')]])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final f in pair) ...[
              if (f != pair.first) const SizedBox(width: 10),
              Expanded(child: ToolCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(f.$1, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(toolText(d[f.$2]), style: TextStyle(color: gold, fontSize: AppFontSize.body, fontWeight: FontWeight.w700)),
                ]),
              )),
            ],
              ]),
            ),
          ),
        const SizedBox(height: 2),
        ToolCard(
          child: Column(children: [
            for (final t in [
              (Icons.wb_sunny_outlined, 'Sunrise', 'sunrise', context.clr.accent),
              (Icons.nights_stay_outlined, 'Sunset', 'sunset', context.clr.mystic),
              (Icons.do_not_disturb_on_outlined, 'Rahu Kaal (avoid new starts)', 'rahuKaal', context.clr.error),
              (Icons.star_outline_rounded, 'Abhijit Muhurat (auspicious)', 'abhijitMuhurat', context.clr.success),
            ])
              if (toolText(d[t.$3]).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Icon(t.$1, size: 19, color: t.$4),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t.$2, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary))),
                    Text(toolText(d[t.$3]), style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w700)),
                  ]),
                ),
          ]),
        ),
        if (toolText(d['dayQuality']).isNotEmpty) ...[
          const SizedBox(height: 12),
          ToolCard(
            color: context.clr.accent.withValues(alpha: 0.07),
            child: Text.rich(toolSparkle(toolText(d['dayQuality']), context.clr.accentAlt), style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, height: 1.45)),
          ),
        ],
        const SizedBox(height: 16),
        const TalkToAstrologerButton(filled: true),
      ],
    ]);
  }
}

/// Subh Muhurat: auspicious dates per event (grahvarta.com, same as the website).
class MuhuratScreen extends StatefulWidget {
  const MuhuratScreen({super.key});
  @override
  State<MuhuratScreen> createState() => _MuhuratScreenState();
}

/// The event types and their descriptions (as on the website). Dates come from the server.
const muhuratEvents = [
  ('marriage', 'Marriage', Icons.favorite_rounded, 'Traditionally favoured wedding dates based on planetary alignment, avoiding inauspicious periods.'),
  ('griha-pravesh', 'Griha Pravesh', Icons.home_rounded, 'Housewarming muhurat for moving into a new home, chosen to invite positive energy into the household.'),
  ('vehicle-purchase', 'Car / Bike Purchase', Icons.directions_car_rounded, 'Auspicious slots considered favourable for booking or taking delivery of a new vehicle.'),
  ('bhoomi-pujan', 'Bhoomi Pujan', Icons.foundation_rounded, 'Ground-breaking ceremony timings believed to bring stability and prosperity to a new construction.'),
  ('naamkaran', 'Naamkaran', Icons.child_care_rounded, 'Favourable windows for the naming ceremony, typically observed on or after the 11th day after birth.'),
  ('annaprashan', 'Annaprashan', Icons.rice_bowl_rounded, 'Auspicious timings for a baby’s first solid-food ceremony, chosen to support healthy growth and good fortune.'),
  ('mundan', 'Mundan', Icons.content_cut_rounded, 'Auspicious dates for a child’s first hair-cutting ceremony, an important rite of passage.'),
];

class _MuhuratScreenState extends State<MuhuratScreen> {
  Map<String, List<Map>>? _dates; // slug → dates
  bool _loading = true, _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final d = await ToolsApi.get('muhurat');
      final map = <String, List<Map>>{};
      for (final c in (d['categories'] as List? ?? const [])) {
        if (c is Map && c['slug'] != null) map['${c['slug']}'] = [for (final x in (c['dates'] as List? ?? const [])) if (x is Map) x];
      }
      if (mounted) setState(() => _dates = map);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(title: 'Subh Muhurat', children: [
      ToolIntro(icon: Icons.event_available_rounded, color: context.clr.success, text: 'Upcoming auspicious dates and times for important events and ceremonies.'),
      if (_loading)
        const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: Center(child: CircularProgressIndicator()))
      else ...[
        if (_failed) ...[
          ToolUnavailable(message: 'Upcoming muhurat dates couldn’t be loaded right now. An astrologer can find the right date for you.', onRetry: _load),
          const SizedBox(height: 12),
        ],
        for (final e in muhuratEvents) ...[
          _event(e, _dates?[e.$1] ?? const []),
          const SizedBox(height: 10),
        ],
      ],
    ]);
  }

  Widget _event((String, String, IconData, String) e, List<Map> dates) => ToolCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(radius: 17, backgroundColor: context.clr.success.withValues(alpha: 0.12), child: Icon(e.$3, size: 17, color: context.clr.success)),
            const SizedBox(width: 10),
            Expanded(child: Text(e.$2, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.body))),
          ]),
          const SizedBox(height: 6),
          Text(e.$4, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, height: 1.4)),
          if (dates.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final d in dates)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: context.clr.surface, borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  Expanded(
                    child: Text('${toolText(d['date'])}${toolText(d['day']).isEmpty ? '' : ' · ${toolText(d['day'])}'}',
                        style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 10),
                  Text(toolText(d['time']), style: TextStyle(color: context.clr.accentAlt, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
                ]),
              ),
          ],
        ]),
      );
}
