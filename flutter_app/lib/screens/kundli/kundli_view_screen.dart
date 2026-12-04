import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shimmer.dart';
import '../../widgets/guided_tour.dart';

/// The full kundli for the birth details shared in a consultation or an advance booking
/// (computed by the kundli engine on the server): overview, planets, divisional charts,
/// dashas, doshas & yogas, remedies.
class KundliViewScreen extends StatefulWidget {
  final String source; // 'consultation' | 'scheduled' | 'details' (birth details in [intake])
  final String id;
  final String title;
  final Map<String, dynamic>? intake;
  const KundliViewScreen({super.key, required this.source, this.id = '', this.title = 'Kundli', this.intake});

  @override
  State<KundliViewScreen> createState() => _KundliViewScreenState();
}

class _KundliViewScreenState extends State<KundliViewScreen> {
  Map<String, dynamic>? _s;
  String? _error;
  bool _loading = true;
  int _division = 1;
  final _chartPickerKey = GlobalKey();
  final _chartImageKey = GlobalKey();
  String _style = 'north';
  Map<String, String>? _headers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final d = widget.source == 'details'
          ? await ApiService.getKundliForDetails(widget.intake ?? const {})
          : widget.source == 'scheduled'
              ? await ApiService.getScheduledKundli(widget.id)
              : await ApiService.getConsultationKundli(widget.id);
      final h = await ApiService.authHeaders();
      if (!mounted) return;
      setState(() { _s = Map<String, dynamic>.from(d['summary'] as Map); _headers = h; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = const ['Overview', 'Planets', 'Charts', 'Dasha', 'Doshas & Yogas', 'Remedies'];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          bottom: _s == null ? null : TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [for (final t in tabs) Tab(text: t)]),
        ),
        body: _loading
            ? const ShimmerSkeleton.detail()
            : _error != null
                ? _ErrorView(message: _error!, onRetry: _load)
                : TabBarView(children: [_overview(), _planets(), _charts(), _dasha(), _doshasYogas(), _remedies()]),
      ),
    );
  }

  // ── helpers ─────────────────────────────────────────────────────────
  List get _l => const [];
  List _list(String k) => (_s?[k] as List?) ?? _l;
  Map _map(String k) => (_s?[k] as Map?) ?? const {};

  Widget _card({Key? key, required Widget child, EdgeInsets? padding}) => Container(
        key: key,
        margin: const EdgeInsets.only(bottom: 12),
        padding: padding ?? const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
        child: child,
      );

  Widget _h(String t) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold, fontSize: AppFontSize.medium)));

  Widget _kv(String k, dynamic v) => v == null || '$v'.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 130, child: Text(k, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary))),
            Expanded(child: Text('$v', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600))),
          ]),
        );

  String _d(String? iso) {
    if (iso == null) return '';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month]} ${d.year}';
  }

  // ── tabs ────────────────────────────────────────────────────────────
  Widget _overview() {
    final p = _map('person');
    final b = _map('basics');
    final pan = _map('panchang');
    final sum = _map('summary');
    final areas = _list('life_areas');
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (p.isNotEmpty)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p['name'] ?? ''}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text([
            if (p['gender'] != null) '${p['gender']}'[0].toUpperCase() + '${p['gender']}'.substring(1),
            if (p['age'] != null) 'Age ${p['age']}',
            _d(p['dob'] as String?),
            p['tob'] ?? 'time not known',
          ].join(' · '), style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
          Text('${p['place'] ?? ''}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
        ])),
      if (b['birth_time_known'] == false)
        _card(child: Text('Birth time is not known, so 12:00 noon was used. The ascendant, houses and divisional charts may not be exact.', style: TextStyle(color: context.clr.warning, fontSize: AppFontSize.caption))),
      _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Basics'),
        _kv('Lagna (Ascendant)', b['lagna'] == null ? null : '${b['lagna']} ${b['lagna_degree'] ?? ''}'),
        _kv('Lagna lord', b['lagna_lord']),
        _kv('Moon sign (Rashi)', b['moon_sign']),
        _kv('Sun sign', b['sun_sign']),
        _kv('Nakshatra', b['nakshatra']),
        _kv('Nakshatra lord', b['nakshatra_lord']),
        _kv('Ayanamsa', b['ayanamsa']),
      ])),
      if (pan.isNotEmpty)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Panchang at birth'),
          _kv('Day', pan['vara']),
          _kv('Tithi', [pan['paksha'], pan['tithi']].whereType<String>().join(' · ')),
          _kv('Nakshatra', pan['nakshatra']),
          _kv('Yoga', pan['yoga']),
          _kv('Karana', pan['karana']),
          _kv('Month', pan['month']),
          _kv('Sunrise / sunset', pan['sunrise'] == null ? null : '${pan['sunrise']} / ${pan['sunset']}'),
        ])),
      if (_s?['sade_sati'] != null || sum.isNotEmpty)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('At a glance'),
          if (_s?['sade_sati'] != null) Text('🪐 ${_s!['sade_sati']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
          if (sum['next_event'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('📅 Next: ${sum['next_event']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary))),
          if (sum['doshas_present'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Doshas present: ${sum['doshas_present']} · cancelled: ${sum['doshas_cancelled'] ?? 0} · Yogas: ${sum['yogas_present'] ?? 0}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary))),
        ])),
      if (areas.isNotEmpty)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Life areas'),
          for (final a in areas)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 120, child: Text('${a['name']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary))),
                Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: ((a['score'] as num?) ?? 0) / 100, minHeight: 8, color: context.clr.accent, backgroundColor: context.clr.border))),
                const SizedBox(width: 8),
                Text('${a['score']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold, fontSize: AppFontSize.caption)),
              ]),
            ),
        ])),
      _upcoming(),
      _disclaimer(),
    ]);
  }

  Widget _upcoming() {
    final ev = _list('upcoming_events');
    if (ev.isEmpty) return const SizedBox.shrink();
    return _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _h('Upcoming periods'),
      for (final e in ev)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['title']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600, fontSize: AppFontSize.secondary)),
            Text('${_d(e['start'] as String?)}${e['end'] != null ? ' – ${_d(e['end'] as String?)}' : ''}', style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.caption)),
            if (e['text'] != null) Text('${e['text']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption)),
          ]),
        ),
    ]));
  }

  Widget _disclaimer() {
    final d = _s?['disclaimer'] as String?;
    if (d == null || d.isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 4, bottom: 24), child: Text(d, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)));
  }

  Widget _planets() {
    final rows = _list('planets');
    final houses = _list('houses');
    TextStyle hs() => TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro, fontWeight: FontWeight.w700);
    TextStyle cs() => TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.caption);
    return ListView(padding: const EdgeInsets.all(16), children: [
      _card(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 16,
            headingRowHeight: 34,
            dataRowMinHeight: 34,
            dataRowMaxHeight: 40,
            columns: [for (final c in ['Planet', 'Sign', 'Degree', 'House', 'Nakshatra', 'Lord', 'Status']) DataColumn(label: Text(c, style: hs()))],
            rows: [
              for (final p in rows)
                DataRow(cells: [
                  DataCell(Text('${p['name']}${p['retrograde'] == true ? ' (R)' : ''}', style: cs().copyWith(fontWeight: FontWeight.w700))),
                  DataCell(Text('${p['sign'] ?? ''}', style: cs())),
                  DataCell(Text('${p['degree'] ?? ''}', style: cs())),
                  DataCell(Text('${p['house'] ?? ''}', style: cs())),
                  DataCell(Text('${p['nakshatra'] ?? ''}${p['pada'] != null ? ' ${p['pada']}' : ''}', style: cs())),
                  DataCell(Text('${p['nakshatra_lord'] ?? ''}', style: cs())),
                  DataCell(Text([p['dignity'], if (p['combust'] == true) 'Combust'].whereType<String>().join(', '), style: cs())),
                ]),
            ],
          ),
        ),
      ),
      if (houses.isNotEmpty)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Houses (Bhava)'),
          for (final h in houses)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('${h['number']}. ${h['sign']} · lord ${h['lord']}${(h['occupants'] as List?)?.isNotEmpty == true ? ' · ${(h['occupants'] as List).join(', ')}' : ''}',
                  style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
            ),
        ])),
      _transits(),
      _ashtakavarga(),
    ]);
  }

  Widget _transits() {
    final t = _list('transits');
    if (t.isEmpty) return const SizedBox.shrink();
    return _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _h('Transits now (Gochar)'),
      for (final p in t)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text('${p['name']}${p['retrograde'] == true ? ' (R)' : ''}: ${p['sign']} ${p['degree']} · ${p['house_from_moon']} from Moon · ${p['house_from_lagna']} from Lagna',
              style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption)),
        ),
    ]));
  }

  Widget _ashtakavarga() {
    final a = _list('ashtakavarga');
    if (a.isEmpty) return const SizedBox.shrink();
    return _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _h('Sarvashtakavarga'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final x in a)
          Container(
            width: 74,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: ((x['points'] as num?) ?? 0) >= 28 ? context.clr.success.withValues(alpha: 0.12) : context.clr.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(children: [
              Text('${x['sign']}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
              Text('${x['points']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold)),
            ]),
          ),
      ]),
    ]));
  }

  Widget _charts() {
    final vargas = _list('vargas');
    final dark = Theme.of(context).brightness == Brightness.dark;
    final url = widget.source == 'details'
        ? ApiService.kundliDetailsImageUrl(widget.intake ?? const {}, division: _division, style: _style, dark: dark)
        : ApiService.kundliImageUrl(widget.source, widget.id, division: _division, style: _style, dark: dark);
    final v = vargas.cast<Map?>().firstWhere((x) => x?['division'] == _division, orElse: () => null);
    final charts = vargas.isEmpty ? [{'division': 1, 'name': 'Rashi (D1)'}] : vargas;
    GuidedTour.showOnce(context, 'kundli_charts', [
      TourStep(target: _chartPickerKey, title: 'Pick a chart', body: 'All divisional charts are lined up here. Swipe sideways and tap one: D1 Rashi, D9 Navamsa, D10 career and more.'),
      TourStep(target: _chartImageKey, title: 'Your chart', body: 'The chart you picked. Switch between North and South Indian style above it.'),
    ]);
    return ListView(padding: const EdgeInsets.fromLTRB(0, 12, 0, 16), children: [
      // Charts side by side at the top: tap one to show it (scrolls sideways)
      SizedBox(
        height: 44,
        child: ListView.separated(
          key: _chartPickerKey,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: charts.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final x = charts[i] as Map;
            final d = x['division'] as int;
            final selected = d == _division;
            return ChoiceChip(
              label: Text('${x['name']}'),
              selected: selected,
              showCheckmark: false,
              selectedColor: context.clr.accent,
              labelStyle: TextStyle(color: selected ? context.clr.onAccent : context.clr.txtPrimary, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
              onSelected: (_) => setState(() => _division = d),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Expanded(child: Text(v == null ? '' : '${v['name']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700))),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'north', label: Text('North')), ButtonSegment(value: 'south', label: Text('South'))],
            selected: {_style},
            onSelectionChanged: (s) => setState(() => _style = s.first),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _card(
        key: _chartImageKey,
        child: AspectRatio(
          aspectRatio: 1,
          child: _headers == null
              ? const SizedBox.shrink()
              : SvgPicture.network(
                  url,
                  key: ValueKey(url),
                  headers: _headers,
                  placeholderBuilder: (_) => const AspectRatio(aspectRatio: 1, child: ShimmerBox(radius: 16)),
                  errorBuilder: (_, __, ___) => Center(child: Text('Chart image could not be loaded', style: TextStyle(color: context.clr.txtMuted))),
                ),
        ),
      ),
      if (v != null)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('${v['name']} · Lagna ${v['lagna'] ?? '-'}'),
          for (final p in (v['planets'] as List? ?? []))
            Text('${p['name']}: ${p['sign']} (house ${p['house']})', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
        ])),
        ]),
      ),
    ]);
  }

  Widget _dasha() {
    final d = _map('dasha');
    final cur = (d['current'] as List?) ?? const [];
    final mahas = (d['mahadashas'] as List?) ?? const [];
    final yog = (d['yogini_current'] as List?) ?? const [];
    return ListView(padding: const EdgeInsets.all(16), children: [
      _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Running now (Vimshottari)'),
        for (final p in cur) _kv('${p['level']}', '${p['lord']}  ·  ${_d(p['start'] as String?)} – ${_d(p['end'] as String?)}'),
      ])),
      if (yog.isNotEmpty)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _h('Yogini dasha'),
          for (final p in yog) _kv('${p['level']}', '${p['name']} (${p['lord']})  ·  ${_d(p['end'] as String?)}'),
        ])),
      _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Mahadasha timeline'),
        for (final p in mahas)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: p['current'] == true ? context.clr.accent.withValues(alpha: 0.15) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              SizedBox(width: 90, child: Text('${p['lord']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700))),
              Expanded(child: Text('${_d(p['start'] as String?)} – ${_d(p['end'] as String?)}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption))),
              if (p['current'] == true) Text('NOW', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.bold, fontSize: AppFontSize.micro)),
            ]),
          ),
      ])),
    ]);
  }

  Widget _doshasYogas() {
    final doshas = _list('doshas');
    final yogas = _list('yogas');
    Color statusColor(String? s) => s == 'present' ? context.clr.error : s == 'cancelled' || s == 'mild' ? context.clr.accent : context.clr.success;
    return ListView(padding: const EdgeInsets.all(16), children: [
      _h('Doshas'),
      for (final d in doshas)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${d['name']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold))),
            Text('${d['status_text'] ?? d['status']}', style: TextStyle(color: statusColor(d['status'] as String?), fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
          ]),
          if (d['status'] != 'absent') ...[
            for (final x in (d['details'] as List? ?? [])) Text('• $x', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption)),
            if (d['interpretation'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${d['interpretation']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption))),
          ],
        ])),
      const SizedBox(height: 8),
      _h('Yogas'),
      if (yogas.isEmpty) Text('No notable yogas.', style: TextStyle(color: context.clr.txtMuted)),
      for (final g in yogas)
        _card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${g['name']} (${g['present']})', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.bold)),
          for (final y in (g['items'] as List? ?? []))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${y['name']}${y['strength'] != null ? ' · ${y['strength']}' : ''}', style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600)),
                if (y['interpretation'] != null) Text('${y['interpretation']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption)),
              ]),
            ),
        ])),
      _disclaimer(),
    ]);
  }

  Widget _remedies() {
    final r = _list('remedies');
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (r.isEmpty) Text('No remedies suggested for this chart.', style: TextStyle(color: context.clr.txtMuted)),
      for (final x in r)
        _card(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.spa_outlined, color: context.clr.accent, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${x['kind']} ${x['for'] ?? ''}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600, fontSize: AppFontSize.secondary)),
            Text('${x['text']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption)),
          ])),
        ])),
      _disclaimer(),
    ]);
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.auto_awesome, size: 48, color: context.clr.txtMuted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtSecondary)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          ]),
        ),
      );
}
