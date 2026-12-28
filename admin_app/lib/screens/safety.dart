// Safety & admin: Audit Log, Rule Violators, Sub-admins.
import 'dart:convert';
import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/forms.dart';
import '../core/ui.dart';

// ── Audit log (superadmin) ───────────────────────────────────────────────────

class AuditLogsScreen extends StatefulWidget {
  const AuditLogsScreen({super.key});
  @override
  State<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends State<AuditLogsScreen> {
  Map<String, dynamic> _filters = {};
  Map<String, dynamic> _options = const {};
  int? _total;

  @override
  void initState() {
    super.initState();
    Api.get('/audit-logs/filters').then((r) {
      if (mounted) setState(() => _options = dataOf(r));
    }).catchError((_) {});
  }

  Future<void> _filter() async {
    final admins = [for (final a in (_options['admins'] as List? ?? const []).whereType<Map>()) ('${a['admin_id']}', '${a['admin_name'] ?? a['admin_email']}')];
    final actions = [for (final a in listOf(_options['actions'])) (a, a)];
    final entities = [for (final a in listOf(_options['entity_types'])) (a, a)];
    Map<String, dynamic>? picked;
    await openForm(context, title: 'Filter audit log', submitLabel: 'Apply filters', initial: _filters, fields: [
      F.text('q', 'Search', hint: 'Summary, admin, path, id'),
      F.select('admin_id', 'Admin', [('', 'All admins'), ...admins]),
      F.select('action', 'Action', [('', 'All actions'), ...actions]),
      F.select('entity_type', 'Entity', [('', 'All entities'), ...entities]),
      F.select('success', 'Result', const [('', 'Any result'), ('true', 'Succeeded'), ('false', 'Failed')]),
      F.date('from', 'From'),
      F.date('to', 'To'),
    ], onSubmit: (v) async => picked = v);
    if (picked != null) setState(() => _filters = {for (final e in picked!.entries) if (e.value != null && '${e.value}'.isNotEmpty) e.key: e.value});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Audit Log'), actions: [
          if (_filters.isNotEmpty) TextButton(onPressed: () => setState(() => _filters = {}), child: const Text('Reset')),
          IconButton(
            onPressed: _filter,
            icon: Badge(isLabelVisible: _filters.isNotEmpty, label: Text('${_filters.length}'), child: const Icon(Icons.filter_list)),
            tooltip: 'Filter',
          ),
        ]),
        body: PagedList(
          path: '/audit-logs',
          limit: 50,
          query: _filters,
          onTotal: (t) => setState(() => _total = t),
          empty: 'No audit entries match these filters',
          header: TotalLine(_total == null ? '' : '${count(_total)} recorded admin actions'),
          itemBuilder: (c, log, _) => RowCard(
            title: '${log['summary'] ?? '${log['method']} ${log['path']}'}',
            subtitle: '${log['admin_name'] ?? log['admin_email'] ?? '—'}${log['admin_type'] == null ? '' : ' · ${log['admin_type']}'}',
            status: log['success'] == true ? const Pill('OK', tone: Tone.success) : Pill('${log['status_code'] ?? 'Failed'}', tone: Tone.error),
            onTap: () => go(c, AuditLogDetailScreen(log: log)),
            lines: [Line('${log['action'] ?? ''} · ${fmtDate(log['created_at'], 'd MMM yyyy, HH:mm:ss')}', icon: Icons.schedule)],
          ),
        ),
      );
}

String _fmtValue(Object? v) {
  if (v == null || v == '') return '—';
  if (v is List) return v.isEmpty ? '—' : v.join(', ');
  if (v is Map) return jsonEncode(v);
  return '$v';
}

class AuditLogDetailScreen extends StatelessWidget {
  final Map log;
  const AuditLogDetailScreen({super.key, required this.log});
  @override
  Widget build(BuildContext context) {
    final changes = log['changes'] is Map && (log['changes'] as Map).isNotEmpty ? log['changes'] as Map : null;
    final body = log['request_body'] is Map && (log['request_body'] as Map).isNotEmpty ? log['request_body'] as Map : null;
    return Scaffold(
      appBar: AppBar(title: Text('${log['action'] ?? 'Audit entry'}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(children: [
          Text('${log['summary'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          InfoRow('Admin', '${log['admin_name'] ?? '—'} ${log['admin_email'] == null ? '' : '(${log['admin_email']})'}'),
          InfoRow('Role', dash(log['admin_type'])),
          InfoRow('Entity', '${log['entity_type'] ?? '—'} ${log['entity_id'] ?? ''}'),
          InfoRow('IP address', dash(log['ip_address'])),
          InfoRow('User agent', dash(log['user_agent'])),
          InfoRow('Time', fmtDate(log['created_at'], 'd MMM yyyy, HH:mm:ss')),
        ]),
        if (changes != null) ...[
          const SizedBox(height: 12),
          Panel(title: 'Changes', children: [
            for (final e in changes.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${e.key}', style: const TextStyle(color: C.gold, fontWeight: FontWeight.w700, fontSize: 13)),
                  Line('Before: ${_fmtValue(e.value is Map ? e.value['from'] : null)}', color: C.error),
                  Line('After: ${_fmtValue(e.value is Map ? e.value['to'] : null)}', color: C.success),
                ]),
              ),
          ]),
        ],
        const SizedBox(height: 12),
        Panel(title: 'Request', children: [
          Text('${log['method'] ?? ''} ${log['path'] ?? ''} → ${log['status_code'] ?? ''}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
          if (body != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(8)),
              child: SelectableText(const JsonEncoder.withIndent('  ').convert(body), style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: C.text2)),
            ),
          ],
        ]),
      ]),
    );
  }
}

// ── Rule violators ───────────────────────────────────────────────────────────

const _defaultWarning =
    'Sharing phone numbers, email addresses or other contact details is against Grahvarta rules. Repeated violations will lead to your account being put on hold or locked.';
String _who(Map r) => '${r['display_name'] ?? r['name'] ?? 'Unknown'}';

class ViolatorsScreen extends StatefulWidget {
  const ViolatorsScreen({super.key});
  @override
  State<ViolatorsScreen> createState() => _ViolatorsScreenState();
}

class _ViolatorsScreenState extends State<ViolatorsScreen> {
  String _role = 'astrologer', _q = '';
  Map _counts = const {};

  Future<void> _quick(String path, String ok, VoidCallback reload) async {
    if (await runAction(context, () => Api.post(path), done: ok)) reload();
  }

  Future<void> _warn(Map r, VoidCallback reload) async {
    final saved = await openForm(context, title: 'Send warning', submitLabel: 'Send warning', initial: {'message': _defaultWarning}, fields: [
      F.note('${_who(r)} · ${r['email'] ?? ''}'),
      F.multiline('message', 'Message sent to the account', required: true),
      F.note("A push notification is sent and it appears in the app's notifications."),
    ], onSubmit: (v) => Api.post('/moderation/${r['user_id']}/warn', {'message': v['message']}));
    if (saved && mounted) {
      toast(context, 'Warning sent');
      reload();
    }
  }

  Future<void> _hold(Map r, VoidCallback reload) async {
    final saved = await openForm(context, title: 'Put account on hold', submitLabel: 'Put on hold', initial: {'hours': '72'}, fields: [
      F.note('${_who(r)} · ${r['email'] ?? ''}'),
      F.select('hours', 'Hold for', const [('24', '24 hours'), ('72', '3 days'), ('168', '7 days'), ('720', '30 days')]),
      F.note(r['astrologer_id'] != null
          ? 'The astrologer is taken offline and cannot go online or take consultations until the hold ends.'
          : 'The user cannot start chats or calls until the hold ends.'),
      F.multiline('reason', 'Reason (shown to the account)', hint: 'Violation of Grahvarta communication rules'),
    ], onSubmit: (v) => Api.post('/moderation/${r['user_id']}/hold', {'hours': int.parse('${v['hours']}'), 'reason': v['reason']}));
    if (saved && mounted) {
      toast(context, 'Account put on hold');
      reload();
    }
  }

  Future<void> _lock(Map r, VoidCallback reload) async {
    final saved = await openForm(context, title: 'Lock account', submitLabel: 'Lock account', fields: [
      F.note('${_who(r)} · ${r['email'] ?? ''}'),
      F.note('The account is signed out on every device and cannot log in until unlocked.${r['astrologer_id'] != null ? ' The astrologer is also hidden from users.' : ''}'),
      F.multiline('reason', 'Reason (shown to the account)', hint: 'Violation of Grahvarta communication rules'),
    ], onSubmit: (v) => Api.post('/moderation/${r['user_id']}/lock', {'reason': v['reason']}));
    if (saved && mounted) {
      toast(context, 'Account locked');
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Rule Violators')),
        body: PagedList(
          path: '/moderation/violators',
          query: {'role': _role, 'q': _q},
          onResponse: (r) => setState(() => _counts = r['tab_counts'] is Map ? r['tab_counts'] as Map : const {}),
          empty: 'No rule violations recorded',
          header: Column(children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text('Accounts that tried to share phone numbers or email addresses in chat.', style: TextStyle(color: C.muted, fontSize: 12.5)),
            ),
            SearchBox(hint: 'Search name or email', onSearch: (v) => setState(() => _q = v)),
            const SizedBox(height: 10),
            FilterChips(
              options: [('astrologer', 'Astrologers ${_counts['astrologer'] ?? 0}'), ('user', 'Users ${_counts['user'] ?? 0}')],
              value: _role,
              onChanged: (v) => setState(() => _role = v),
            ),
            const SizedBox(height: 12),
          ]),
          itemBuilder: (c, r, reload) {
            final locked = r['is_locked'] == true, hold = r['is_on_hold'] == true;
            return RowCard(
              title: _who(r),
              subtitle: dash(r['email']),
              status: locked
                  ? const Pill('Locked', tone: Tone.error)
                  : hold
                      ? const Pill('On hold', tone: Tone.warning)
                      : const Pill('Active', tone: Tone.success),
              onTap: () => go(c, ViolatorHistoryScreen(row: r)),
              lines: [
                Row(children: [
                  Pill('${r['violation_count'] ?? 0} violations', tone: Tone.error),
                  const SizedBox(width: 6),
                  if (numOf(r['warning_count']) > 0) Pill('${r['warning_count']} warnings', tone: Tone.warning),
                ]),
                if (hold && !locked) Line('On hold until ${fmtDateTime(r['hold_until'])}', icon: Icons.pause_circle_outline, color: C.warning),
                const SizedBox(height: 4),
                Line('Latest (${fmtDateTime(r['last_violation_at'])}): ${r['last_content'] ?? ''}', icon: Icons.block, maxLines: 3),
                if (listOf(r['last_detected']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(spacing: 4, runSpacing: 4, children: [for (final d in listOf(r['last_detected'])) Pill(d, tone: Tone.orange)]),
                  ),
              ],
              actions: [
                Act('History', icon: Icons.history, onTap: () => go(c, ViolatorHistoryScreen(row: r))),
                Act('Warn', icon: Icons.warning_amber, tone: Tone.warning, onTap: () => _warn(r, reload)),
                if (hold)
                  Act('Release hold', icon: Icons.play_circle_outline, tone: Tone.success, onTap: () => _quick('/moderation/${r['user_id']}/release', 'Hold released', reload))
                else if (!locked)
                  Act('Hold', icon: Icons.pause_circle_outline, tone: Tone.warning, onTap: () => _hold(r, reload)),
                if (locked)
                  Act('Unlock', icon: Icons.lock_open, tone: Tone.success, onTap: () async {
                    if (await confirm(c, 'Unlock ${_who(r)}?', ok: 'Unlock')) _quick('/moderation/${r['user_id']}/unlock', 'Account unlocked', reload);
                  })
                else
                  Act('Lock', icon: Icons.lock_outline, tone: Tone.error, onTap: () => _lock(r, reload)),
              ],
            );
          },
        ),
      );
}

class ViolatorHistoryScreen extends StatelessWidget {
  final Map row;
  const ViolatorHistoryScreen({super.key, required this.row});

  static const _labels = {'warn': 'Warned', 'hold': 'Put on hold', 'release': 'Hold released', 'lock': 'Locked', 'unlock': 'Unlocked'};

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_who(row))),
        body: Loader<Map<String, dynamic>>(
          load: () async => dataOf(await Api.get('/moderation/${row['user_id']}')),
          builder: (c, d, _) {
            final violations = (d['violations'] as List? ?? const []).whereType<Map>().toList();
            final actions = (d['actions'] as List? ?? const []).whereType<Map>().toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              Text('${row['email'] ?? ''}${row['phone'] == null ? '' : ' · ${row['phone']}'}', style: const TextStyle(color: C.muted)),
              const SizedBox(height: 12),
              Panel(title: 'Moderation history', children: [
                if (actions.isEmpty) const Text('No action taken yet.', style: TextStyle(color: C.muted)),
                for (final a in actions)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${_labels[a['action']] ?? a['action']}${a['hold_until'] == null ? '' : ' until ${fmtDateTime(a['hold_until'])}'}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (a['reason'] != null) Line('${a['reason']}'),
                      Text('${a['admin_name'] ?? 'Admin'} · ${fmtDateTime(a['created_at'])}', style: const TextStyle(color: C.muted, fontSize: 12)),
                    ]),
                  ),
              ]),
              const SizedBox(height: 12),
              Panel(title: 'Blocked messages (${violations.length})', children: [
                for (final v in violations)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: C.surfaceLight, borderRadius: BorderRadius.circular(10)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        for (final t in listOf(v['detected'])) Pill(t, tone: Tone.orange),
                        Text('${v['channel'] == 'live_chat' ? 'Live chat' : 'Consultation chat'} · ${fmtDateTime(v['created_at'])}',
                            style: const TextStyle(color: C.muted, fontSize: 12)),
                      ]),
                      const SizedBox(height: 6),
                      SelectableText('${v['content'] ?? ''}'),
                      if (v['counterpart_name'] != null) Line('With ${v['counterpart_name']}'),
                    ]),
                  ),
              ]),
            ]);
          },
        ),
      );
}

// ── Sub-admins (superadmin) ──────────────────────────────────────────────────

const adminPermissions = [
  ('dashboard', 'Dashboard'),
  ('users', 'Users'),
  ('astrologers', 'Astrologers'),
  ('withdrawals', 'Withdrawals'),
  ('reports', 'Reports'),
  ('transactions', 'Transactions'),
  ('community', 'Community'),
  ('notifications', 'Notifications'),
  ('hirings', 'Hirings'),
  ('recharge_offers', 'Recharge Offers'),
  ('moderation', 'Rule Violators'),
  ('coupons', 'Coupons & Offers'),
  ('scheduled_sessions', 'Advance Sessions'),
  ('poojas', 'Pooja'),
  ('tutorials', 'Tutorial Videos'),
  ('onboarding', 'App Onboarding'),
];

class SubadminsScreen extends StatefulWidget {
  const SubadminsScreen({super.key});
  @override
  State<SubadminsScreen> createState() => _SubadminsScreenState();
}

class _SubadminsScreenState extends State<SubadminsScreen> {
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? a]) async {
    final saved = await openForm(context,
        title: a == null ? 'Create sub-admin' : 'Edit sub-admin',
        initial: a == null ? {'permissions': <String>[], 'is_active': true} : {...a, 'permissions': listOf(a['permissions']), 'password': ''},
        fields: [
          F.text('name', 'Name', hint: 'John Doe', required: true),
          F.text('email', 'Email', hint: 'john@example.com', required: true),
          F.password('password', a == null ? 'Password' : 'Password (leave blank to keep)', required: a == null),
          F.multi('permissions', 'Permissions', adminPermissions),
          if (a != null) F.toggle('is_active', 'Active'),
        ],
        onSubmit: (v) async {
          final body = {
            'name': v['name'],
            'email': v['email'],
            'permissions': v['permissions'],
            if (a != null) 'is_active': v['is_active'] == true,
            if ('${v['password'] ?? ''}'.isNotEmpty) 'password': v['password'],
          };
          if (a == null) {
            await Api.post('/sub-admins', body);
          } else {
            await Api.put('/sub-admins/${a['id']}', body);
          }
        });
    if (saved && mounted) {
      toast(context, a == null ? 'Sub-admin created' : 'Sub-admin updated');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sub-admins')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(), backgroundColor: C.orange, icon: const Icon(Icons.add), label: const Text('Create sub-admin')),
        body: Loader<List<Map<String, dynamic>>>(
          key: _loader,
          load: () async => rowsOf(await Api.get('/sub-admins')),
          builder: (c, rows, reload) => rows.isEmpty
              ? ListView(children: const [EmptyState('No sub-admins yet. Create one to get started.')])
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (c, i) {
                    final a = rows[i];
                    final perms = listOf(a['permissions']);
                    return RowCard(
                      leading: avatar(null, a['name']),
                      title: dash(a['name']),
                      subtitle: dash(a['email']),
                      status: statusPill(a['is_active'] == true ? 'active' : 'inactive', a['is_active'] == true ? 'Active' : 'Inactive'),
                      lines: [
                        const SizedBox(height: 2),
                        if (perms.isEmpty) const Line('No permissions'),
                        Wrap(spacing: 4, runSpacing: 4, children: [for (final p in perms) Pill(labelOfPerm(p), tone: Tone.orange)]),
                      ],
                      actions: [
                        Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(a)),
                        Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                          if (await confirm(c, 'Delete ${a['name']}?', ok: 'Delete', danger: true) &&
                              c.mounted &&
                              await runAction(c, () => Api.delete('/sub-admins/${a['id']}'), done: 'Sub-admin deleted')) {
                            reload();
                          }
                        }),
                      ],
                    );
                  },
                ),
        ),
      );
}

String labelOfPerm(String p) => adminPermissions.firstWhere((e) => e.$1 == p, orElse: () => (p, p)).$2;
