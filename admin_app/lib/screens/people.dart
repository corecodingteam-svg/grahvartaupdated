// People: Users, Astrologers, Hirings, Agent Messages (admin-portal pages of the same names).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api.dart';
import '../core/forms.dart';
import '../core/ui.dart';

// ── Users ────────────────────────────────────────────────────────────────────

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  String _search = '', _filter = '';
  int? _total;

  Future<void> _toggleBan(Map u, VoidCallback reload) async {
    final banned = u['is_banned'] == true;
    if (!await confirm(context, banned ? 'Unban ${u['name']}?' : 'Ban ${u['name']}?', ok: banned ? 'Unban' : 'Ban', danger: !banned)) return;
    if (!mounted) return;
    if (await runAction(context, () => Api.post('/users/${u['id']}/${banned ? 'unban' : 'ban'}'), done: banned ? 'User unbanned' : 'User banned')) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Users')),
        body: PagedList(
          path: '/users',
          query: {'search': _search, 'is_banned': _filter},
          onTotal: (t) => setState(() => _total = t),
          empty: 'No users found',
          header: Column(children: [
            SearchBox(hint: 'Search by name or email…', onSearch: (v) => setState(() => _search = v)),
            const SizedBox(height: 10),
            FilterChips(
              options: const [('', 'All users'), ('false', 'Active'), ('true', 'Banned')],
              value: _filter,
              onChanged: (v) => setState(() => _filter = v),
            ),
            TotalLine(_total == null ? '' : '${count(_total)} users'),
          ]),
          itemBuilder: (c, u, reload) => RowCard(
            leading: avatar(u['avatar_url'], u['name']),
            title: dash(u['name']),
            subtitle: dash(u['email']),
            status: statusPill(u['is_banned'] == true ? 'banned' : 'active'),
            onTap: () => go(c, UserDetailScreen(id: '${u['id']}', name: '${u['name'] ?? 'User'}')),
            lines: [
              Line('Wallet ${rs(u['wallet_balance'])} · ${u['consultation_count'] ?? 0} consultations', icon: Icons.account_balance_wallet_outlined),
              Line(
                  '${u['sun_sign'] == null ? 'No sun sign' : cap(u['sun_sign'])} · ${u['subscription_plan'] == null ? 'No plan' : cap(u['subscription_plan'])} · Joined ${fmtDate(u['created_at'])}',
                  icon: Icons.person_outline),
            ],
            actions: [
              Act(u['is_banned'] == true ? 'Unban' : 'Ban',
                  icon: u['is_banned'] == true ? Icons.lock_open : Icons.block,
                  tone: u['is_banned'] == true ? Tone.success : Tone.error,
                  onTap: () => _toggleBan(u, reload)),
            ],
          ),
        ),
      );
}

class UserDetailScreen extends StatelessWidget {
  final String id, name;
  const UserDetailScreen({super.key, required this.id, required this.name});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(name)),
        body: Loader<Map<String, dynamic>>(
          load: () async => dataOf(await Api.get('/users/$id')),
          builder: (c, d, _) {
            final w = d['wallet'] is Map ? d['wallet'] as Map : null;
            final consults = (d['consultations'] as List? ?? const []).whereType<Map>().toList();
            final reports = (d['reports_unlocked'] as List? ?? const []).whereType<Map>().toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              Panel(children: [
                Row(children: [
                  avatar(d['avatar_url'], d['name'], size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(dash(d['name']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(dash(d['email']), style: const TextStyle(color: C.text2)),
                      if (d['phone'] != null) Text('${d['phone']}', style: const TextStyle(color: C.text2)),
                    ]),
                  ),
                  statusPill(d['is_banned'] == true ? 'banned' : 'active'),
                ]),
                const Divider(height: 24),
                InfoRow('Sun sign', d['sun_sign'] == null ? '—' : cap(d['sun_sign'])),
                InfoRow('Plan', d['subscription_plan'] == null ? '—' : cap(d['subscription_plan'])),
                InfoRow('Joined', fmtDate(d['created_at'])),
              ]),
              if (w != null) ...[
                const SizedBox(height: 12),
                Panel(title: 'Wallet', children: [
                  InfoRow('Balance', rs(w['balance']), color: C.success),
                  InfoRow('Total added', rs(w['total_added'])),
                  InfoRow('Total spent', rs(w['total_spent'])),
                  InfoRow('Total refunded', rs(w['total_refunded'])),
                ]),
              ],
              const SizedBox(height: 12),
              Panel(title: 'Recent consultations', children: [
                if (consults.isEmpty) const Text('No consultations yet', style: TextStyle(color: C.muted)),
                for (final c in consults)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(dash(c['astrologer_name'])),
                    subtitle: Text('${cap(c['type'])} · ${cap(c['status'])} · ${fmtDate(c['created_at'])}', style: const TextStyle(color: C.muted)),
                    trailing: Text(rs(c['total_amount']), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
              ]),
              const SizedBox(height: 12),
              Panel(title: 'Reports unlocked', children: [
                if (reports.isEmpty) const Text('No reports unlocked', style: TextStyle(color: C.muted)),
                for (final r in reports) InfoRow(fmtDate(r['created_at']), dash(r['report_name'])),
              ]),
            ]);
          },
        ),
      );
}

// ── Astrologers ──────────────────────────────────────────────────────────────

class AstrologersScreen extends StatefulWidget {
  const AstrologersScreen({super.key});
  @override
  State<AstrologersScreen> createState() => _AstrologersScreenState();
}

String _joinList(Object? v) => v is List ? v.join(', ') : '${v ?? ''}';
List<String> _splitList(Object? v) => '${v ?? ''}'.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

class _AstrologersScreenState extends State<AstrologersScreen> {
  String _status = '';
  int? _total;

  Future<void> _post(String path, VoidCallback reload, String done, [Map<String, dynamic>? body]) async {
    if (await runAction(context, () => Api.post(path, body), done: done)) reload();
  }

  Future<void> _rates(Map a, VoidCallback reload) async {
    final saved = await openForm(context, title: 'Rates: ${a['display_name']}', initial: {
      'chat': a['per_minute_rate_chat'],
      'call': a['per_minute_rate_call'],
      'video': a['per_minute_rate_video'],
    }, fields: [
      F.number('chat', 'Chat (₹/min)', required: true),
      F.number('call', 'Call (₹/min)', required: true),
      F.number('video', 'Video (₹/min)', required: true),
    ], onSubmit: (v) => Api.put('/astrologers/${a['id']}/rates', {
          'per_minute_rate_chat': v['chat'],
          'per_minute_rate_call': v['call'],
          'per_minute_rate_video': v['video'],
        }));
    if (saved && mounted) {
      toast(context, 'Rates updated');
      reload();
    }
  }

  Future<void> _edit(Map a, VoidCallback reload) async {
    String? msg;
    final saved = await openForm(context, title: 'Edit ${a['display_name']}', initial: {
      ...a,
      'languages': _joinList(a['languages']),
      'specializations': _joinList(a['specializations']),
      'expertise_areas': _joinList(a['expertise_areas']),
      'referral_code': a['referral_code'] ?? '',
      'is_verified': a['is_verified'] == true,
      'is_chat_available': a['is_chat_available'] != false,
      'is_call_available': a['is_call_available'] != false,
      'is_video_available': a['is_video_available'] != false,
    }, fields: [
      F.text('display_name', 'Display name', required: true),
      F.number('experience_years', 'Experience (years)', decimal: false),
      F.text('email', 'Login email'),
      F.text('phone', 'Phone'),
      F.text('referral_code', 'Coupon code (pooja & store)', hint: 'e.g. ACHARYA108'),
      F.note('4–16 letters or numbers. Changing it stops the old code (and links already shared with it) from working; friends who already joined stay linked.'),
      F.text('avatar_url', 'Avatar image URL', hint: 'https://…'),
      F.multiline('bio', 'Bio'),
      F.text('languages', 'Languages (comma separated)', hint: 'Hindi, English'),
      F.text('specializations', 'Specializations (comma separated)', hint: 'Vedic, Tarot'),
      F.text('expertise_areas', 'Expertise areas (comma separated)', hint: 'Career, Marriage'),
      F.number('per_minute_rate_chat', 'Chat ₹/min'),
      F.number('per_minute_rate_call', 'Call ₹/min'),
      F.number('per_minute_rate_video', 'Video ₹/min'),
      F.toggle('is_verified', 'Verified badge'),
      F.toggle('is_chat_available', 'Chat available'),
      F.toggle('is_call_available', 'Voice call available'),
      F.toggle('is_video_available', 'Video call available'),
      F.note('Every change is recorded in the audit log with its before and after values.'),
    ], onSubmit: (v) async {
      final code = '${v['referral_code'] ?? ''}'.trim();
      final r = await Api.put('/astrologers/${a['id']}', {
        'display_name': v['display_name'],
        'email': v['email'],
        'bio': v['bio'],
        'experience_years': (v['experience_years'] as num?)?.toInt() ?? 0,
        'languages': _splitList(v['languages']),
        'specializations': _splitList(v['specializations']),
        'expertise_areas': _splitList(v['expertise_areas']),
        'per_minute_rate_chat': v['per_minute_rate_chat'],
        'per_minute_rate_call': v['per_minute_rate_call'],
        'per_minute_rate_video': v['per_minute_rate_video'],
        'avatar_url': '${v['avatar_url'] ?? ''}'.isEmpty ? null : v['avatar_url'],
        'phone': '${v['phone'] ?? ''}'.isEmpty ? null : v['phone'],
        if (code.isNotEmpty) 'referral_code': code.toUpperCase(),
        'is_verified': v['is_verified'],
        'is_chat_available': v['is_chat_available'],
        'is_call_available': v['is_call_available'],
        'is_video_available': v['is_video_available'],
      });
      msg = r['message'] == 'No changes' ? 'No changes to save' : 'Profile updated';
    });
    if (saved && mounted) {
      toast(context, msg ?? 'Profile updated');
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Astrologers')),
        body: PagedList(
          path: '/astrologers',
          query: {'status': _status},
          onTotal: (t) => setState(() => _total = t),
          empty: 'No astrologers found',
          header: Column(children: [
            const SizedBox(height: 12),
            FilterChips(
              options: const [('', 'All'), ('pending', 'Pending'), ('approved', 'Approved'), ('rejected', 'Rejected'), ('banned', 'Banned')],
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
            TotalLine(_total == null ? '' : '${count(_total)} astrologers'),
          ]),
          itemBuilder: (c, a, reload) {
            final banned = a['is_banned'] == true;
            final name = '${a['display_name'] ?? 'Astrologer'}';
            return RowCard(
              leading: avatar(a['avatar_url'], name),
              title: name,
              subtitle: dash(a['email']),
              status: statusPill(banned ? 'banned' : a['status']),
              lines: [
                if (a['referral_code'] != null) Line('Coupon code: ${a['referral_code']}', icon: Icons.confirmation_number_outlined, color: C.gold),
                Line(listOf(a['specializations']).take(3).join(', ').isEmpty ? 'No specializations' : listOf(a['specializations']).take(3).join(', '),
                    icon: Icons.auto_awesome_outlined),
                Line('Earned ${rs(a['total_earnings'])} · ${a['total_consultations'] ?? 0} consultations · Joined ${fmtDate(a['created_at'])}',
                    icon: Icons.insights),
                Line('Chat ${rs(a['per_minute_rate_chat'])} · Call ${rs(a['per_minute_rate_call'])} · Video ${rs(a['per_minute_rate_video'])} per min',
                    icon: Icons.sell_outlined),
                if (banned && a['ban_reason'] != null) Line('Ban reason: ${a['ban_reason']}', icon: Icons.block, color: C.error),
                if (!banned)
                  Row(children: [
                    const Icon(Icons.circle, size: 9, color: C.muted),
                    const SizedBox(width: 8),
                    Text(a['is_online'] == true ? 'Online' : 'Offline', style: TextStyle(color: a['is_online'] == true ? C.success : C.text2, fontSize: 13)),
                    const Spacer(),
                    SizedBox(
                      height: 30,
                      child: Switch(
                        value: a['is_online'] == true,
                        onChanged: (_) => _post('/astrologers/${a['id']}/toggle-online', reload, 'Online status changed'),
                      ),
                    ),
                  ]),
              ],
              actions: [
                Act('Edit', icon: Icons.manage_accounts_outlined, onTap: () => _edit(a, reload)),
                Act('Rates', icon: Icons.currency_rupee, onTap: () => _rates(a, reload)),
                if (!banned && (a['status'] == 'pending' || a['status'] == 'rejected'))
                  Act(a['status'] == 'rejected' ? 'Re-approve' : 'Approve',
                      icon: Icons.check, tone: Tone.success, onTap: () => _post('/astrologers/${a['id']}/approve', reload, 'Approved')),
                if (!banned && a['status'] == 'pending')
                  Act('Reject', icon: Icons.close, tone: Tone.error, onTap: () async {
                    final reason = await promptText(c, 'Reject $name?', hint: 'Reason (optional)', ok: 'Reject');
                    if (reason != null) _post('/astrologers/${a['id']}/reject', reload, 'Rejected', {'reason': reason});
                  }),
                if (banned)
                  Act('Unban', icon: Icons.verified_user_outlined, tone: Tone.success, onTap: () async {
                    if (await confirm(c, 'Unban $name?', message: 'They will become visible to users again.', ok: 'Unban')) {
                      _post('/astrologers/${a['id']}/unban', reload, '$name has been unbanned');
                    }
                  })
                else
                  Act('Ban', icon: Icons.block, tone: Tone.error, onTap: () async {
                    final reason = await promptText(c, 'Ban $name?', hint: 'Reason (optional)', ok: 'Ban');
                    if (reason != null) _post('/astrologers/${a['id']}/ban', reload, '$name has been banned', {'reason': reason});
                  }),
              ],
            );
          },
        ),
      );
}

// ── Hirings ──────────────────────────────────────────────────────────────────

const hiringStatuses = [
  ('pending', 'Pending'),
  ('shortlisted', 'Shortlisted'),
  ('round1', 'Round 1'),
  ('round2', 'Round 2'),
  ('activated', 'Activated'),
  ('rejected', 'Rejected'),
];
String hiringLabel(Object? s) => hiringStatuses.firstWhere((e) => e.$1 == s, orElse: () => ('$s', cap(s))).$2;
Widget hiringPill(Object? s) => Pill(hiringLabel(s), tone: switch (s) {
      'shortlisted' => Tone.warning,
      'round1' || 'round2' => Tone.info,
      'activated' => Tone.success,
      'rejected' => Tone.error,
      _ => Tone.gray,
    });

const _languages = [
  'Assamese', 'Bengali', 'Bodo', 'Dogri', 'English', 'Gujarati', 'Hindi', 'Kannada', 'Kashmiri', 'Konkani', 'Maithili', //
  'Malayalam', 'Manipuri', 'Marathi', 'Nepali', 'Odia', 'Punjabi', 'Sanskrit', 'Santali', 'Sindhi', 'Tamil', 'Telugu', 'Urdu',
];
const _skills = [
  'Signature Reading', 'Tarot', 'Vedic', 'KP', 'Numerology', 'Lal Kitab', 'Psychic', 'Palmistry', 'Cartomancy', 'Prashana', //
  'Loshu Grid', 'Nadi', 'Face Reading', 'Horary', 'Life Coach', 'Western', 'Gemology', 'Vastu',
];

class HiringsScreen extends StatefulWidget {
  const HiringsScreen({super.key});
  @override
  State<HiringsScreen> createState() => _HiringsScreenState();
}

class _HiringsScreenState extends State<HiringsScreen> {
  String _status = 'pending';
  int? _total;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Agent Hirings')),
        body: PagedList(
          path: '/hirings',
          query: {'status': _status},
          onTotal: (t) => setState(() => _total = t),
          empty: 'No applications found',
          header: Column(children: [
            const SizedBox(height: 12),
            FilterChips(options: [...hiringStatuses, ('', 'All')], value: _status, onChanged: (v) => setState(() => _status = v)),
            TotalLine(_total == null ? '' : '${count(_total)} applications'),
          ]),
          itemBuilder: (c, h, reload) {
            final langs = listOf(h['languages']), skills = listOf(h['skills']);
            return RowCard(
              leading: avatar(h['profile_picture_url'], h['name']),
              title: dash(h['name']),
              subtitle: [if (h['token_no'] != null) '${h['token_no']}', dash(h['phone'])].join(' · '),
              status: hiringPill(h['status']),
              onTap: () async {
                await go(c, HiringDetailScreen(app: h));
                reload();
              },
              lines: [
                if (langs.isNotEmpty) Line(langs.take(3).join(', ') + (langs.length > 3 ? ' +${langs.length - 3}' : ''), icon: Icons.translate),
                if (skills.isNotEmpty) Line(skills.take(3).join(', ') + (skills.length > 3 ? ' +${skills.length - 3}' : ''), icon: Icons.auto_awesome_outlined),
                Line('Applied ${fmtDate(h['created_at'])}', icon: Icons.schedule),
                if (h['status'] == 'activated')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      h['converted_to_astrologer'] == true ? const Pill('Added as astrologer', tone: Tone.success) : const Pill('Not added yet', tone: Tone.warning),
                      if (h['converted_to_astrologer'] == true)
                        h['welcome_email_sent'] == true ? const Pill('Email sent', tone: Tone.success) : const Pill('Email not sent', tone: Tone.error),
                    ]),
                  ),
              ],
            );
          },
        ),
      );
}

class HiringDetailScreen extends StatefulWidget {
  final Map<String, dynamic> app;
  const HiringDetailScreen({super.key, required this.app});
  @override
  State<HiringDetailScreen> createState() => _HiringDetailScreenState();
}

class _HiringDetailScreenState extends State<HiringDetailScreen> {
  late Map<String, dynamic> a = widget.app;
  late String _status = '${a['status']}';
  late final _notes = TextEditingController(text: '${a['admin_notes'] ?? ''}');
  String? _password;
  bool _showPw = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _password = a['temp_password'] as String?;
    // An onboarded agent with no stored password gets a fresh one (as in the portal)
    if (a['converted_to_astrologer'] == true && _password == null) {
      Api.post('/hirings/${a['id']}/reset-password').then((r) {
        if (mounted) setState(() => _password = '${dataOf(r)['password'] ?? ''}');
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _do(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _do(() async {
        if (await runAction(context, () => Api.patch('/hirings/${a['id']}', {'status': _status, 'admin_notes': _notes.text}),
                done: 'Status updated to ${hiringLabel(_status)}') &&
            mounted) {
          Navigator.pop(context);
        }
      });

  Future<void> _activate() async {
    if (!await confirm(context, 'Add ${a['name']} as an astrologer?', message: 'A welcome email will be sent to ${a['email']}.', ok: 'Add')) return;
    await _do(() async {
      try {
        final r = await Api.post('/hirings/${a['id']}/activate-as-astrologer');
        if (!mounted) return;
        toast(context, r['email_sent'] == true ? 'Astrologer account created! Welcome email sent.' : 'Account created, but the email failed. Please resend it.');
        Navigator.pop(context);
      } catch (e) {
        if (mounted) toast(context, errText(e, 'Failed to create astrologer account'), error: true);
      }
    });
  }

  Future<void> _resend() async {
    if (!await confirm(context, 'Resend welcome email to ${a['email']}?', message: 'A new temporary password will be generated.', ok: 'Resend')) return;
    await _do(() async {
      if (await runAction(context, () => Api.post('/hirings/${a['id']}/resend-email'), done: 'Welcome email resent to ${a['email']}') && mounted) {
        Navigator.pop(context);
      }
    });
  }

  Future<void> _edit() async {
    String? msg;
    final converted = a['converted_to_astrologer'] == true;
    final saved = await openForm(context, title: 'Edit profile', initial: {
      ...a,
      'dob': a['dob'] == null ? null : fmtDate(a['dob'], 'yyyy-MM-dd'),
      'gender': a['gender'] ?? '',
      'phone_type': a['phone_type'] ?? '',
      'languages': listOf(a['languages']),
      'skills': listOf(a['skills']),
      'works_online': a['works_online'] == true,
      'hours_available': a['hours_available'] ?? 4,
      'sync': true,
    }, fields: [
      F.text('name', 'Full name', required: true),
      F.text('phone', 'Mobile'),
      F.text('email', 'Email'),
      F.date('dob', 'Date of birth'),
      F.select('gender', 'Gender', const [('', '—'), ('Male', 'Male'), ('Female', 'Female'), ('Other', 'Other')]),
      F.select('phone_type', 'Phone type', const [('', '—'), ('android', 'Android'), ('ios', 'iOS')]),
      F.number('hours_available', 'Hours per day', decimal: false),
      F.text('profile_picture_url', 'Profile picture path / URL'),
      F.multi('languages', 'Languages', [for (final l in {..._languages, ...listOf(a['languages'])}) (l, l)]),
      F.multi('skills', 'Skills', [for (final s in {..._skills, ...listOf(a['skills'])}) (s, s)]),
      F.toggle('works_online', 'Works on other online platforms'),
      F.text('online_platforms', 'Online platforms', hint: 'e.g. AstroTalk, AstroSage', required: true, visible: (v) => v['works_online'] == true),
      F.multiline('about_me', 'About me'),
      if (converted) F.toggle('sync', 'Also update the live astrologer profile', hint: 'Name, photo, about, languages, skills'),
    ], onSubmit: (v) async {
      final r = await Api.put('/hirings/${a['id']}/profile', {
        'name': v['name'],
        'phone': v['phone'],
        'email': v['email'],
        'dob': v['dob'],
        'gender': v['gender'],
        'phone_type': v['phone_type'],
        'languages': v['languages'],
        'skills': v['skills'],
        'works_online': v['works_online'],
        'online_platforms': v['works_online'] == true ? v['online_platforms'] : null,
        'hours_available': (v['hours_available'] as num?)?.toInt() ?? 0,
        'about_me': v['about_me'],
        'profile_picture_url': v['profile_picture_url'],
        if (converted) 'sync_astrologer': v['sync'],
      });
      msg = r['message'] == 'No changes'
          ? 'No changes to save'
          : r['astrologer_synced'] == true
              ? 'Profile updated (astrologer profile synced)'
              : 'Profile updated';
    });
    if (saved && mounted) {
      toast(context, msg ?? 'Profile updated');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final langs = listOf(a['languages']), skills = listOf(a['skills']);
    final converted = a['converted_to_astrologer'] == true;
    final changed = _status != a['status'] || _notes.text != '${a['admin_notes'] ?? ''}';
    return Scaffold(
      appBar: AppBar(title: const Text('Application'), actions: [
        TextButton.icon(onPressed: _busy ? null : _edit, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Panel(children: [
          Row(children: [
            avatar(a['profile_picture_url'], a['name'], size: 56),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(dash(a['name']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                if (a['token_no'] != null) Text('Token ${a['token_no']}', style: const TextStyle(color: C.muted)),
                const SizedBox(height: 4),
                hiringPill(a['status']),
              ]),
            ),
          ]),
        ]),
        const SizedBox(height: 12),
        Panel(title: 'Contact', children: [
          InfoRow('Phone', dash(a['phone'])),
          InfoRow('Email', dash(a['email'])),
          InfoRow('Phone type', a['phone_type'] == null ? '—' : cap(a['phone_type'])),
          if (converted)
            Row(children: [
              const SizedBox(width: 120, child: Text('Password', style: TextStyle(color: C.muted, fontSize: 13))),
              Expanded(
                child: Text(_password == null ? 'Generating…' : (_showPw ? _password! : '••••••••'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5)),
              ),
              if (_password != null) ...[
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(_showPw ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                  onPressed: () => setState(() => _showPw = !_showPw),
                ),
                if (_showPw)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _password!));
                      toast(context, 'Copied');
                    },
                  ),
              ],
            ]),
        ]),
        const SizedBox(height: 12),
        Panel(title: 'Personal', children: [
          InfoRow('Date of birth', a['dob'] == null ? '—' : fmtDate(a['dob'])),
          InfoRow('Gender', a['gender'] == null ? '—' : cap(a['gender'])),
          InfoRow('Works online', a['works_online'] == true ? 'Yes' : 'No'),
          if (a['works_online'] == true) InfoRow('Platforms', dash(a['online_platforms'])),
          InfoRow('Hours / day', dash(a['hours_available'])),
          InfoRow('Email verified', a['email_verified_at'] == null ? 'No' : fmtDateTime(a['email_verified_at'])),
          if (a['device_platform'] != null) InfoRow('Registered on', cap(a['device_platform'])),
          InfoRow('Applied', fmtDateTime(a['created_at'])),
        ]),
        if (langs.isNotEmpty || skills.isNotEmpty) ...[
          const SizedBox(height: 12),
          Panel(children: [
            if (langs.isNotEmpty) ...[
              const Text('Languages', style: TextStyle(color: C.muted, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final l in langs) Pill(l, tone: Tone.info)]),
              const SizedBox(height: 12),
            ],
            if (skills.isNotEmpty) ...[
              const Text('Skills', style: TextStyle(color: C.muted, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final s in skills) Pill(s, tone: Tone.orange)]),
            ],
          ]),
        ],
        if ('${a['about_me'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 12),
          Panel(title: 'About me', children: [Text('${a['about_me']}', style: const TextStyle(color: C.text2, height: 1.4))]),
        ],
        const SizedBox(height: 12),
        Panel(title: 'Update status', children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in hiringStatuses)
              ChoiceChip(
                label: Text(s.$2),
                selected: _status == s.$1,
                showCheckmark: false,
                onSelected: (_) => setState(() => _status = s.$1),
                selectedColor: C.orange.withValues(alpha: 0.18),
                side: BorderSide(color: _status == s.$1 ? C.orange : C.border),
                labelStyle: TextStyle(color: _status == s.$1 ? C.orange : C.text2, fontWeight: FontWeight.w600),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Admin notes', hintText: 'Optional notes about this application…', alignLabelWithHint: true),
          ),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _busy || !changed ? null : _save, child: const Text('Save changes'))),
        ]),
        const SizedBox(height: 12),
        if (a['status'] == 'activated' && !converted)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: C.success),
              onPressed: _busy ? null : _activate,
              icon: const Icon(Icons.star_rounded),
              label: const Text('Add as astrologer & send welcome email'),
            ),
          ),
        if (converted) ...[
          const Center(child: Pill('Already added as astrologer', tone: Tone.success)),
          if (a['welcome_email_sent'] != true) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(onPressed: _busy ? null : _resend, icon: const Icon(Icons.mail_outline), label: const Text('Resend welcome email')),
            ),
          ],
        ],
      ]),
    );
  }
}

// ── Agent messages ───────────────────────────────────────────────────────────

class AgentMessagesScreen extends StatefulWidget {
  const AgentMessagesScreen({super.key});
  @override
  State<AgentMessagesScreen> createState() => _AgentMessagesScreenState();
}

class _AgentMessagesScreenState extends State<AgentMessagesScreen> {
  String _tab = 'open';
  Map counts = const {};

  @override
  Widget build(BuildContext context) {
    int n(String k) => (counts[k] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Agent Messages')),
      body: PagedList(
        path: '/agent-messages',
        query: {'status': _tab},
        onResponse: (r) => setState(() => counts = r['tab_counts'] is Map ? r['tab_counts'] as Map : const {}),
        empty: 'No ${_tab.isEmpty ? '' : '$_tab '}messages',
        header: Column(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Text('Sent from "Write to Us" in the agent onboarding app (also emailed to support).', style: TextStyle(color: C.muted, fontSize: 12.5)),
          ),
          FilterChips(
            options: [
              ('open', 'Open ${n('open')}'),
              ('replied', 'Replied ${n('replied')}'),
              ('closed', 'Closed ${n('closed')}'),
              ('', 'All ${n('open') + n('replied') + n('closed')}'),
            ],
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
          ),
          const SizedBox(height: 12),
        ]),
        itemBuilder: (c, m, reload) => _AgentMessageCard(m: m, onChanged: reload),
      ),
    );
  }
}

class _AgentMessageCard extends StatefulWidget {
  final Map<String, dynamic> m;
  final VoidCallback onChanged;
  const _AgentMessageCard({required this.m, required this.onChanged});
  @override
  State<_AgentMessageCard> createState() => _AgentMessageCardState();
}

class _AgentMessageCardState extends State<_AgentMessageCard> {
  final _reply = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _update(Map<String, dynamic> body, String ok) async {
    setState(() => _busy = true);
    final done = await runAction(context, () => Api.patch('/agent-messages/${widget.m['id']}', body), done: ok);
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) {
      _reply.clear();
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final closed = m['status'] == 'closed';
    return RowCard(
      leading: avatar(m['profile_picture_url'], m['agent_name']),
      title: '${m['agent_name'] ?? 'Agent'}',
      subtitle: [dash(m['phone']), if (m['agent_email'] != null) '${m['agent_email']}', if (m['token_no'] != null) '${m['token_no']}'].join(' · '),
      status: Pill(cap(m['status']), tone: m['status'] == 'open' ? Tone.warning : m['status'] == 'replied' ? Tone.success : Tone.gray),
      lines: [
        Text(fmtDateTime(m['created_at']), style: const TextStyle(color: C.muted, fontSize: 12)),
        const SizedBox(height: 6),
        SelectableText('${m['message'] ?? ''}', style: const TextStyle(color: C.text, height: 1.4)),
        if (m['admin_reply'] != null) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: C.orange.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Reply by ${m['replied_by'] ?? 'Admin'}${m['replied_at'] == null ? '' : ' · ${fmtDateTime(m['replied_at'])}'}',
                  style: const TextStyle(color: C.orange, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('${m['admin_reply']}', style: const TextStyle(color: C.text2, height: 1.4)),
            ]),
          ),
        ],
        if (!closed) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _reply,
            enabled: !_busy,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: m['admin_reply'] != null ? 'Send another reply…' : 'Write a reply: the agent sees it in the app under "Write to Us"'),
          ),
        ],
      ],
      actions: closed
          ? [Act('Reopen', icon: Icons.restart_alt, onTap: _busy ? null : () => _update({'status': 'open'}, 'Reopened'))]
          : [
              Act('Close', icon: Icons.check_circle_outline, onTap: _busy ? null : () => _update({'status': 'closed'}, 'Marked as closed')),
              Act('Reply',
                  icon: Icons.send,
                  tone: Tone.orange,
                  onTap: _busy || _reply.text.trim().isEmpty ? null : () => _update({'reply': _reply.text.trim()}, 'Reply saved')),
            ],
    );
  }
}
