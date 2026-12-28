// Bookings: Advance Sessions and Pooja (admin-portal ScheduledSessionsPage / PoojasPage).
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/forms.dart';
import '../core/ui.dart';

/// Approved, not banned astrologers as (id, label) for pickers. Cached for the app session.
List<(String, String)>? _astroCache;
Future<List<(String, String)>> approvedAstrologers() async {
  if (_astroCache != null) return _astroCache!;
  final r = await Api.get('/astrologers', {'status': 'approved', 'limit': 500});
  return _astroCache = [
    for (final a in rowsOf(r))
      if (a['is_banned'] != true)
        ('${a['id']}', '${a['display_name'] ?? a['name'] ?? 'Astrologer'}${a['is_online'] == true ? ' 🟢' : ''}${a['phone'] != null ? ' · ${a['phone']}' : ''}'),
  ];
}

// ── Advance sessions ─────────────────────────────────────────────────────────

const sessionStatus = {
  'open': ('Waiting for astrologer', Tone.warning),
  'assigned': ('Astrologer confirmed', Tone.info),
  'in_progress': ('In progress', Tone.info),
  'completed': ('Completed', Tone.success),
  'cancelled': ('Cancelled', Tone.error),
  'expired': ('Expired (no astrologer)', Tone.gray),
  'missed': ('Missed', Tone.orange),
  'paused': ('Paused', Tone.gray),
};
const sessionTypes = {'chat': 'Chat', 'voice': 'Call', 'video': 'Video'};
Widget sessionPill(Object? s) => Pill(sessionStatus[s]?.$1 ?? cap(s), tone: sessionStatus[s]?.$2 ?? Tone.gray);

class ScheduledSessionsScreen extends StatelessWidget {
  const ScheduledSessionsScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Advance Sessions'),
            bottom: const TabBar(indicatorColor: C.orange, labelColor: C.orange, tabs: [Tab(text: 'Bookings'), Tab(text: 'Session prices')]),
          ),
          body: const TabBarView(children: [_SessionBookings(), _SessionPrices()]),
        ),
      );
}

class _SessionBookings extends StatefulWidget {
  const _SessionBookings();
  @override
  State<_SessionBookings> createState() => _SessionBookingsState();
}

class _SessionBookingsState extends State<_SessionBookings> {
  String _status = '', _q = '';
  Map _stats = const {};

  @override
  Widget build(BuildContext context) => PagedList(
        path: '/scheduled-sessions',
        limit: 50,
        query: {'status': _status, 'q': _q},
        onResponse: (r) => setState(() => _stats = r['stats'] is Map ? r['stats'] as Map : const {}),
        empty: 'No bookings.',
        header: Column(children: [
          SearchBox(hint: 'Booking no, user, email or astrologer', onSearch: (v) => setState(() => _q = v)),
          const SizedBox(height: 10),
          FilterChips(
            options: [
              ('', 'All'),
              for (final s in ['open', 'assigned', 'in_progress', 'completed', 'cancelled', 'expired', 'missed'])
                (s, '${sessionStatus[s]!.$1}${(_stats[s] ?? 0) != 0 ? ' (${_stats[s]})' : ''}'),
            ],
            value: _status,
            onChanged: (v) => setState(() => _status = v),
          ),
          const SizedBox(height: 12),
        ]),
        itemBuilder: (c, s, reload) => RowCard(
          title: '${s['booking_no'] ?? ''}',
          subtitle: '${sessionTypes[s['type']] ?? cap(s['type'])} · ${s['duration_minutes']} min · ${fmtDateTime(s['scheduled_at'])}',
          status: sessionPill(s['status']),
          onTap: () async {
            await go(c, SessionDetailScreen(id: '${s['id']}'));
            reload();
          },
          lines: [
            Line('${dash(s['user_name'])} · ${s['user_email'] ?? s['user_phone'] ?? ''}', icon: Icons.person_outline),
            Line(s['astrologer_name'] == null ? 'No astrologer yet' : '${s['astrologer_name']}', icon: Icons.star_outline),
            Line('Paid ${rs(s['amount_paid'])}${numOf(s['discount']) > 0 ? ' (coupon −${rs(s['discount'])})' : ''}', icon: Icons.currency_rupee),
          ],
        ),
      );
}

class SessionDetailScreen extends StatefulWidget {
  final String id;
  const SessionDetailScreen({super.key, required this.id});
  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<SessionDetailScreen> {
  Map<String, dynamic>? _s;
  Object? _error;
  List<(String, String)> _astros = const [];
  String _astro = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    approvedAstrologers().then((a) {
      if (mounted) setState(() => _astros = a);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    try {
      final r = await Api.get('/scheduled-sessions/${widget.id}');
      if (mounted) setState(() => _s = dataOf(r));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String path, Map<String, dynamic> body, String ok) async {
    setState(() => _busy = true);
    try {
      final r = await Api.post('/scheduled-sessions/${widget.id}/$path', body);
      if (mounted) {
        setState(() => _s = dataOf(r).isEmpty ? _s : dataOf(r));
        toast(context, ok);
      }
    } catch (e) {
      if (mounted) toast(context, errText(e, 'Action failed'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    if (await confirm(context, 'Mark completed and pay the astrologer?', ok: 'Mark completed')) _act('complete', {}, 'Marked completed');
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: Text(s == null ? 'Booking' : '${s['booking_no']}')),
      body: s == null
          ? (_error == null ? loader : ErrorState(errText(_error!, 'Could not load the booking.'), onRetry: _load))
          : RefreshIndicator(
              color: C.orange,
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Panel(children: [
                  Row(children: [
                    Expanded(
                      child: Text('${sessionTypes[s['type']] ?? cap(s['type'])} · ${s['duration_minutes']} min · ${fmtDateTime(s['scheduled_at'])}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    sessionPill(s['status']),
                  ]),
                  const Divider(height: 20),
                  InfoRow('User', dash(s['user_name'])),
                  InfoRow('Astrologer', s['astrologer_name'] == null ? '— not yet —' : '${s['astrologer_name']}'),
                  InfoRow('Paid',
                      '${rs(s['amount_paid'])} (price ${rs(s['price'])}${numOf(s['discount']) > 0 ? ', coupon −${rs(s['discount'])}' : ''})'),
                  InfoRow(
                      s['status'] == 'completed' ? 'Astrologer earned' : 'Astrologer will earn',
                      '${rs(s['status'] == 'completed' ? numOf(s['astrologer_earning']) : numOf(s['price']) * numOf(s['astrologer_share_percent']) / 100)}'
                          ' (${s['astrologer_share_percent']}% of price, paid on completion)'),
                  InfoRow('Topic / language', '${dash(s['topic'])} · ${s['language'] ?? 'any'}'),
                  InfoRow('Time used', '${(numOf(s['used_seconds']) / 60).ceil()} / ${s['duration_minutes']} min'),
                  if (numOf(s['refunded_amount']) > 0) InfoRow('Refunded', '${rs(s['refunded_amount'])} on ${fmtDateTime(s['refunded_at'])}'),
                ]),
                if (s['intake'] is Map) ...[
                  const SizedBox(height: 12),
                  Panel(title: 'Birth details', children: [
                    InfoRow('Name', '${dash(s['intake']['name'])} · ${s['intake']['gender'] ?? '—'} · age ${s['intake']['age'] ?? '—'}'),
                    InfoRow('Born', '${dash(s['intake']['dob'])} ${s['intake']['tob'] ?? '(time unknown)'}'),
                    InfoRow('Place', dash(s['intake']['place'])),
                    if (s['notes'] != null) InfoRow('Notes', '${s['notes']}'),
                  ]),
                ],
                const SizedBox(height: 12),
                Panel(title: 'Status timeline', children: [
                  for (final e in (s['events'] as List? ?? const []).whereType<Map>())
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Padding(padding: EdgeInsets.only(top: 5), child: Icon(Icons.circle, size: 8, color: C.orange)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              sessionPill(e['status']),
                              Text('${fmtDateTime(e['created_at'])} · ${e['actor_type'] ?? ''}', style: const TextStyle(color: C.muted, fontSize: 12)),
                            ]),
                            if (e['note'] != null) Line('${e['note']}'),
                          ]),
                        ),
                      ]),
                    ),
                ]),
                if (['open', 'assigned', 'in_progress'].contains(s['status'])) ...[
                  const SizedBox(height: 12),
                  Panel(title: 'Actions', children: [
                    if (['open', 'assigned'].contains(s['status'])) ...[
                      DropdownButtonFormField<String>(
                        initialValue: _astro.isEmpty ? null : _astro,
                        isExpanded: true,
                        dropdownColor: C.card,
                        decoration: InputDecoration(labelText: _astros.isEmpty ? 'No access to the astrologer list' : 'Choose an astrologer'),
                        items: [for (final a in _astros) DropdownMenuItem(value: a.$1, child: Text(a.$2, overflow: TextOverflow.ellipsis))],
                        onChanged: (v) => setState(() => _astro = v ?? ''),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _astro.isEmpty || _busy ? null : () => _act('assign', {'astrologer_id': _astro}, 'Astrologer assigned'),
                          child: Text(s['astrologer_id'] != null ? 'Reassign' : 'Assign'),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (['assigned', 'in_progress'].contains(s['status']))
                        Act('Mark completed', icon: Icons.check, tone: Tone.success, onTap: _busy ? null : _complete),
                      if (['open', 'assigned'].contains(s['status']))
                        Act('Cancel & refund', icon: Icons.close, tone: Tone.error, onTap: _busy
                            ? null
                            : () async {
                                final reason = await promptText(context, 'Cancel this booking?', hint: 'Reason (the user is refunded in full)', ok: 'Cancel & refund');
                                if (reason != null) _act('cancel', {'reason': reason}, 'Cancelled and refunded');
                              }),
                    ]),
                  ]),
                ],
              ]),
            ),
    );
  }
}

class _SessionPrices extends StatefulWidget {
  const _SessionPrices();
  @override
  State<_SessionPrices> createState() => _SessionPricesState();
}

class _SessionPricesState extends State<_SessionPrices> {
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final saved = await openForm(context,
        title: p == null ? 'New price' : 'Edit price',
        initial: p ?? {'type': 'chat', 'duration_minutes': 30, 'astrologer_share_percent': 80, 'sort_order': 0},
        fields: [
          F.select('type', 'Type', [for (final e in sessionTypes.entries) (e.key, e.value)], required: true),
          F.number('duration_minutes', 'Duration (minutes)', decimal: false, required: true),
          F.number('price', 'Price ₹', required: true),
          F.number('astrologer_share_percent', 'Astrologer share %'),
          F.number('sort_order', 'Sort order', decimal: false),
        ],
        onSubmit: (v) async {
          final body = {
            'type': v['type'],
            'duration_minutes': v['duration_minutes'],
            'price': v['price'],
            'astrologer_share_percent': v['astrologer_share_percent'] ?? 80,
            'sort_order': v['sort_order'] ?? 0,
          };
          if (p == null) {
            await Api.post('/session-prices', body);
          } else {
            await Api.put('/session-prices/${p['id']}', body);
          }
        });
    if (saved && mounted) {
      toast(context, 'Saved');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => Loader<List<Map<String, dynamic>>>(
        key: _loader,
        load: () async => rowsOf(await Api.get('/session-prices')),
        builder: (c, rows, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Fixed prices users pay upfront when booking an advance session. The astrologer gets their share when the session is completed.',
              style: TextStyle(color: C.muted, fontSize: 12.5)),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Act('Add price', icon: Icons.add, tone: Tone.orange, onTap: () => _edit())),
          const SizedBox(height: 12),
          if (rows.isEmpty) const EmptyState('No session prices yet.'),
          for (final p in rows) ...[
            RowCard(
              title: '${sessionTypes[p['type']] ?? cap(p['type'])} · ${p['duration_minutes']} min',
              subtitle: 'Astrologer gets ${p['astrologer_share_percent']}% (${rs((numOf(p['price']) * numOf(p['astrologer_share_percent']) / 100).round())})',
              status: Text(rs(p['price']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              actions: [
                Act(p['is_active'] == true ? 'On' : 'Off',
                    icon: p['is_active'] == true ? Icons.toggle_on : Icons.toggle_off,
                    tone: p['is_active'] == true ? Tone.success : Tone.gray, onTap: () async {
                  if (await runAction(c, () => Api.put('/session-prices/${p['id']}', {'is_active': p['is_active'] != true}))) reload();
                }),
                Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(p)),
                Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                  if (await confirm(c, 'Delete this price?', message: 'Existing bookings keep their price.', ok: 'Delete', danger: true) &&
                      c.mounted &&
                      await runAction(c, () => Api.delete('/session-prices/${p['id']}'), done: 'Deleted')) {
                    reload();
                  }
                }),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ]),
      );
}

// ── Pooja ────────────────────────────────────────────────────────────────────

const poojaStatus = {
  'pending': ('New', Tone.warning),
  'confirmed': ('Confirmed', Tone.info),
  'completed': ('Completed', Tone.success),
  'cancelled': ('Cancelled', Tone.error),
};
Widget poojaPill(Object? s) => Pill(poojaStatus[s]?.$1 ?? cap(s), tone: poojaStatus[s]?.$2 ?? Tone.gray);

class PoojasScreen extends StatelessWidget {
  const PoojasScreen({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Pooja'),
            bottom: const TabBar(indicatorColor: C.orange, labelColor: C.orange, tabs: [Tab(text: 'Bookings'), Tab(text: 'Pooja catalog')]),
          ),
          body: const TabBarView(children: [_PoojaBookings(), _PoojaCatalog()]),
        ),
      );
}

class _PoojaBookings extends StatefulWidget {
  const _PoojaBookings();
  @override
  State<_PoojaBookings> createState() => _PoojaBookingsState();
}

class _PoojaBookingsState extends State<_PoojaBookings> {
  String _status = '', _q = '';
  Map _stats = const {};
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  void _set(VoidCallback f) {
    setState(f);
    _loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        SearchBox(hint: 'Booking no, devotee, user or phone', onSearch: (v) => _set(() => _q = v)),
        const SizedBox(height: 10),
        FilterChips(
          options: [
            ('', 'All'),
            for (final s in poojaStatus.keys) (s, '${poojaStatus[s]!.$1}${(_stats[s] ?? 0) != 0 ? ' (${_stats[s]})' : ''}'),
          ],
          value: _status,
          onChanged: (v) => _set(() => _status = v),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Loader<List<Map<String, dynamic>>>(
            key: _loader,
            load: () async {
              final r = await Api.get('/pooja-bookings', {'status': _status, 'q': _q});
              if (mounted) setState(() => _stats = r['stats'] is Map ? r['stats'] as Map : const {});
              return rowsOf(r);
            },
            builder: (c, rows, reload) => rows.isEmpty
                ? ListView(children: const [EmptyState('No pooja bookings.')])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (c, i) {
                      final b = rows[i];
                      return RowCard(
                        title: dash(b['pooja_name']),
                        subtitle: '${b['booking_no'] ?? ''}',
                        status: poojaPill(b['status']),
                        onTap: () async {
                          if (await go<bool>(c, PoojaBookingScreen(b: b)) == true) reload();
                        },
                        lines: [
                          Line('${dash(b['devotee_name'])} · booked by ${dash(b['user_name'])}', icon: Icons.person_outline),
                          Line(b['scheduled_for'] != null ? fmtDateTime(b['scheduled_for']) : 'Preferred ${fmtDate(b['preferred_date'])}', icon: Icons.event),
                          Line(b['astrologer_name'] == null ? 'Not assigned' : '${b['astrologer_name']}',
                              icon: Icons.star_outline, color: b['astrologer_name'] == null ? C.warning : null),
                          Row(children: [
                            Text('Paid ${rs(b['amount_paid'])}', style: const TextStyle(color: C.text2, fontSize: 13)),
                            const Spacer(),
                            if (numOf(b['open_support']) > 0) Pill('${b['open_support']} support', tone: Tone.warning),
                            if (b['feedback_rating'] != null) ...[const SizedBox(width: 6), Pill('★${b['feedback_rating']}', tone: Tone.orange)],
                          ]),
                        ],
                      );
                    },
                  ),
          ),
        ),
      ]);
}

class PoojaBookingScreen extends StatefulWidget {
  final Map<String, dynamic> b;
  const PoojaBookingScreen({super.key, required this.b});
  @override
  State<PoojaBookingScreen> createState() => _PoojaBookingScreenState();
}

const _durations = [5, 10, 15, 20, 30, 45, 60, 90, 120, 150, 180, 240, 300, 360];

class _PoojaBookingScreenState extends State<PoojaBookingScreen> {
  late final b = widget.b;
  late String _status = '${b['status']}';
  late String? _when = b['scheduled_for'] as String?;
  late String _duration = '${b['duration_minutes'] ?? b['catalog_duration_minutes'] ?? ''}';
  late String _astro = '${b['astrologer_id'] ?? ''}';
  late final _notes = TextEditingController(text: '${b['admin_notes'] ?? ''}');
  List<(String, String)> _astros = const [];
  Map<String, dynamic>? _care;
  final _replies = <String, TextEditingController>{};
  bool _saving = false;
  String? _busySupport;

  bool get _cancelled => b['status'] == 'cancelled';

  @override
  void initState() {
    super.initState();
    approvedAstrologers().then((a) {
      if (mounted) setState(() => _astros = a);
    }).catchError((_) {});
    _loadCare();
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final c in _replies.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCare() async {
    try {
      final r = await Api.get('/pooja-bookings/${b['id']}/care');
      if (mounted) setState(() => _care = dataOf(r));
    } catch (_) {
      if (mounted) setState(() => _care = {'feedback': null, 'support': []});
    }
  }

  Future<void> _sendSupport(Map s, String status) async {
    final reply = _replies[s['id']]?.text.trim() ?? '';
    if (status == 'resolved' && reply.isEmpty && s['admin_reply'] == null && !await confirm(context, 'Resolve without replying?', ok: 'Resolve')) return;
    setState(() => _busySupport = '${s['id']}');
    if (!mounted) return;
    final ok = await runAction(context, () => Api.patch('/pooja-support/${s['id']}', {if (reply.isNotEmpty) 'reply': reply, 'status': status}),
        done: reply.isNotEmpty ? 'Reply sent: the user is notified' : 'Updated');
    if (!mounted) return;
    setState(() => _busySupport = null);
    if (ok) {
      _replies[s['id']]?.clear();
      _loadCare();
    }
  }

  Future<void> _save() async {
    if (_status == 'cancelled' && !_cancelled && !await confirm(context, "Cancel and refund ${rs(b['amount_paid'])} to the user's wallet?", ok: 'Cancel & refund', danger: true)) {
      return;
    }
    setState(() => _saving = true);
    if (!mounted) return;
    final ok = await runAction(
        context,
        () => Api.patch('/pooja-bookings/${b['id']}', {
              'status': _status,
              'scheduled_for': _when,
              'admin_notes': _notes.text,
              'astrologer_id': _astro.isEmpty ? null : _astro,
              'duration_minutes': _duration.isEmpty ? null : int.tryParse(_duration),
            }),
        done: 'Booking updated: the user is notified');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _pickWhen() async {
    final cur = dateOf(_when) ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute).toUtc().toIso8601String());
  }

  @override
  Widget build(BuildContext context) {
    final rows = <(String, Object?)>[
      ('Booked by', '${dash(b['user_name'])} (${b['user_email'] ?? b['user_phone'] ?? '—'})'),
      ('Devotee', b['devotee_name']),
      ('Gotra', b['gotra']),
      ('Date of birth', b['date_of_birth'] == null ? null : '${fmtDate(b['date_of_birth'])} ${b['birth_time'] ?? ''}'),
      ('Birth place', b['birth_place']),
      ('Family members', b['family_members']),
      ('Sankalp / wish', b['sankalp']),
      ('Preferred date', b['preferred_date'] == null ? null : fmtDate(b['preferred_date'])),
      ('Phone', b['phone']),
      ('Address (prasad)', b['address']),
      ('Paid', '${rs(b['amount_paid'])}${numOf(b['discount']) > 0 ? ' (price ${rs(b['price'])}, coupon −${rs(b['discount'])})' : ''}'),
      if (numOf(b['refunded_amount']) > 0) ('Refunded', rs(b['refunded_amount'])),
    ];
    final durations = {..._durations.map((m) => '$m'), if (_duration.isNotEmpty) _duration};
    final care = _care;
    return Scaffold(
      appBar: AppBar(title: Text(dash(b['pooja_name']))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${b['booking_no'] ?? ''} · booked ${fmtDateTime(b['created_at'])}', style: const TextStyle(color: C.muted, fontSize: 12.5)),
        const SizedBox(height: 10),
        Panel(children: [for (final r in rows) if (r.$2 != null && '${r.$2}'.trim().isNotEmpty) InfoRow(r.$1, '${r.$2}')]),
        const SizedBox(height: 12),
        Panel(title: 'User feedback', children: [
          if (care == null)
            const LinearProgressIndicator(color: C.orange)
          else if (care['feedback'] is Map) ...[
            Text('${'★' * numOf(care['feedback']['rating']).round()}${'☆' * (5 - numOf(care['feedback']['rating']).round())}',
                style: const TextStyle(color: C.gold, fontSize: 18)),
            if (care['feedback']['comment'] != null) Line('${care['feedback']['comment']}'),
            Text(fmtDateTime(care['feedback']['created_at']), style: const TextStyle(color: C.muted, fontSize: 12)),
          ] else
            const Text('No feedback yet (the user can rate once the pooja is completed).', style: TextStyle(color: C.muted)),
        ]),
        if (care != null) ...[
          const SizedBox(height: 12),
          Panel(title: 'Support requests (${(care['support'] as List? ?? const []).length})', children: [
            if ((care['support'] as List? ?? const []).isEmpty) const Text('None.', style: TextStyle(color: C.muted)),
            for (final s in (care['support'] as List? ?? const []).whereType<Map>()) ...[
              Builder(builder: (_) {
                final ctrl = _replies.putIfAbsent('${s['id']}', () => TextEditingController());
                final typed = ctrl.text.trim().isNotEmpty;
                final busy = _busySupport == '${s['id']}';
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: C.surfaceLight, borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(fmtDateTime(s['created_at']), style: const TextStyle(color: C.muted, fontSize: 12))),
                      Pill(s['status'] == 'open' ? 'Open' : 'Resolved', tone: s['status'] == 'open' ? Tone.warning : Tone.success),
                    ]),
                    const SizedBox(height: 6),
                    Text('${s['message'] ?? ''}'),
                    if (s['admin_reply'] != null) Line('↳ ${s['admin_reply']}${s['resolved_by'] == null ? '' : ' (${s['resolved_by']})'}', color: C.orange),
                    const SizedBox(height: 8),
                    TextField(
                      controller: ctrl,
                      minLines: 1,
                      maxLines: 3,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(hintText: 'Reply to the user (sent as a notification)'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (s['status'] == 'resolved')
                        Act(typed ? 'Reopen & reply' : 'Reopen', onTap: busy ? null : () => _sendSupport(s, 'open'))
                      else if (typed)
                        Act('Reply, keep open', onTap: busy ? null : () => _sendSupport(s, 'open')),
                      Act(typed ? 'Reply & resolve' : 'Mark resolved', tone: Tone.success, onTap: busy ? null : () => _sendSupport(s, 'resolved')),
                    ]),
                  ]),
                );
              }),
            ],
          ]),
        ],
        const SizedBox(height: 12),
        Panel(title: 'Update booking', children: [
          DropdownButtonFormField<String>(
            initialValue: _status,
            dropdownColor: C.card,
            decoration: const InputDecoration(labelText: 'Status'),
            items: [
              if (!poojaStatus.containsKey(_status)) DropdownMenuItem(value: _status, child: Text(cap(_status))),
              for (final e in poojaStatus.entries) DropdownMenuItem(value: e.key, child: Text(e.value.$1)),
            ],
            onChanged: _cancelled ? null : (v) => setState(() => _status = v ?? _status),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickWhen,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Pooja date & time (shown to the user)',
                suffixIcon: _when == null ? const Icon(Icons.event, size: 18) : IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _when = null)),
              ),
              child: Text(_when == null ? 'Not set' : fmtDateTime(_when)),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _duration,
            isExpanded: true,
            dropdownColor: C.card,
            decoration: const InputDecoration(labelText: 'Pooja duration', helperText: 'The video call opens 15 min before the start and closes 15 min after the end', helperMaxLines: 2),
            items: [
              const DropdownMenuItem(value: '', child: Text('Not set (4 hours)')),
              for (final m in durations)
                DropdownMenuItem(
                  value: m,
                  child: Text('${int.parse(m) < 60 ? '$m min' : '${int.parse(m) / 60} hour${m == '60' ? '' : 's'}'.replaceAll('.0 ', ' ')}'
                      '${'${b['catalog_duration_minutes']}' == m ? ' (catalog)' : ''}'),
                ),
            ],
            onChanged: (v) => setState(() => _duration = v ?? ''),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Message to the user', hintText: 'e.g. Pandit ji will call you before the pooja', alignLabelWithHint: true),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _astro,
            isExpanded: true,
            dropdownColor: C.card,
            decoration: const InputDecoration(labelText: 'Assign astrologer', helperText: "They see it in their app's bookings and get notified"),
            items: [
              const DropdownMenuItem(value: '', child: Text('Not assigned')),
              if (_astro.isNotEmpty && !_astros.any((a) => a.$1 == _astro))
                DropdownMenuItem(value: _astro, child: Text('${b['astrologer_name'] ?? 'Current astrologer'}')),
              for (final a in _astros) DropdownMenuItem(value: a.$1, child: Text(a.$2, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: _cancelled ? null : (v) => setState(() => _astro = v ?? ''),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(onPressed: _saving || _cancelled ? null : _save, child: const Text('Save & notify')),
          ),
        ]),
      ]),
    );
  }
}

class _PoojaCatalog extends StatefulWidget {
  const _PoojaCatalog();
  @override
  State<_PoojaCatalog> createState() => _PoojaCatalogState();
}

class _PoojaCatalogState extends State<_PoojaCatalog> {
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final saved = await openForm(context,
        title: p == null ? 'New pooja' : 'Edit pooja',
        initial: p ?? {'sort_order': 0, 'is_active': true},
        fields: [
          F.text('name', 'Name', hint: 'Rudrabhishek', required: true),
          F.text('category', 'Category', hint: 'Shiva, Graha Shanti, Lakshmi…'),
          F.number('price', 'Price (₹)', required: true),
          F.text('duration', 'Duration', hint: '2 hours'),
          F.text('temple', 'Temple / venue (optional)'),
          F.number('sort_order', 'Sort order', decimal: false),
          F.text('short_description', 'Short description (list card)'),
          F.multiline('description', 'Full description'),
          F.multiline('benefits', 'Benefits (one per line)'),
          F.multiline('includes', "What's included (one per line)", hint: 'Sankalp in your name\nVideo of the pooja\nPrasad by post'),
          F.image('image_url', 'Image', uploadPath: '/poojas/upload-image', hint: 'JPEG, PNG or WebP'),
          F.toggle('is_active', 'Visible to users'),
        ],
        onSubmit: (v) async {
          if (numOf(v['price']) < 0) throw const ApiException('Enter the price');
          final body = {
            for (final k in ['name', 'category', 'short_description', 'description', 'benefits', 'includes', 'image_url', 'duration', 'temple', 'is_active']) k: v[k] ?? '',
            'price': v['price'],
            'sort_order': v['sort_order'] ?? 0,
            if (p != null && p['slug'] != null) 'slug': p['slug'],
          };
          if (p == null) {
            await Api.post('/poojas', body);
          } else {
            await Api.put('/poojas/${p['id']}', body);
          }
        });
    if (saved && mounted) {
      toast(context, 'Saved');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => Loader<List<Map<String, dynamic>>>(
        key: _loader,
        load: () async => rowsOf(await Api.get('/poojas')),
        builder: (c, rows, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          Align(alignment: Alignment.centerLeft, child: Act('New pooja', icon: Icons.add, tone: Tone.orange, onTap: () => _edit())),
          const SizedBox(height: 12),
          if (rows.isEmpty) const EmptyState('No poojas yet. Add the first one.', icon: Icons.local_florist_outlined),
          for (final p in rows) ...[
            RowCard(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 64,
                  height: 48,
                  color: C.surfaceLight,
                  child: '${p['image_url'] ?? ''}'.isEmpty
                      ? const Icon(Icons.local_florist_outlined, color: C.muted)
                      : CachedNetworkImage(imageUrl: mediaUrl('${p['image_url']}'), fit: BoxFit.cover, errorWidget: (_, _, _) => const Icon(Icons.broken_image, color: C.muted)),
                ),
              ),
              title: dash(p['name']),
              subtitle: '${p['category'] ?? 'Uncategorised'} · ${p['duration'] ?? '—'}',
              status: p['is_active'] == true ? null : const Pill('Hidden', tone: Tone.gray),
              lines: [Line('${rs(p['price'])} · ${p['bookings'] ?? 0} booking(s)', icon: Icons.currency_rupee)],
              actions: [
                Act(p['is_active'] == true ? 'Visible' : 'Hidden',
                    icon: p['is_active'] == true ? Icons.toggle_on : Icons.toggle_off,
                    tone: p['is_active'] == true ? Tone.success : Tone.gray, onTap: () async {
                  if (await runAction(c, () => Api.put('/poojas/${p['id']}', {'is_active': p['is_active'] != true}))) reload();
                }),
                Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(p)),
                Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                  if (!await confirm(c, 'Delete ${p['name']}?', ok: 'Delete', danger: true) || !c.mounted) return;
                  try {
                    final r = await Api.delete('/poojas/${p['id']}');
                    if (c.mounted) toast(c, '${r['message'] ?? 'Deleted'}');
                    reload();
                  } catch (e) {
                    if (c.mounted) toast(c, errText(e, 'Delete failed'), error: true);
                  }
                }),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ]),
      );
}
