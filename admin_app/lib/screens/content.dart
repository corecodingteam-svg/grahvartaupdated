// Content & app: App Onboarding, Community, Notifications, Reports, Tutorial Videos.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/api.dart';
import '../core/forms.dart';
import '../core/ui.dart';

// ── App onboarding (welcome slides) ──────────────────────────────────────────

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  String _app = 'user';
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit(List<Map<String, dynamic>> list, [Map<String, dynamic>? s]) async {
    final saved = await openForm(context,
        title: s == null ? 'New slide' : 'Edit slide',
        submitLabel: s == null ? 'Add slide' : 'Save changes',
        initial: s == null ? {'icon': '✨', 'is_active': true} : {...s, 'pills': listOf(s['pills']).join(', ')},
        fields: [
          F.text('icon', 'Icon (emoji)'),
          F.multiline('title', 'Title (max 2 lines; new line for the second)', hint: 'Discover Your\nCosmic Path', required: true),
          F.multiline('subtitle', 'Description', hint: 'About 4 lines fit on a phone (max 300 characters)'),
          F.text('pills', 'Tags (comma separated, up to 4)', hint: 'Daily Horoscope, Birth Chart, Compatibility'),
          F.toggle('is_active', 'Visible in the app'),
        ],
        onSubmit: (v) async {
          final body = {
            'icon': '${v['icon'] ?? ''}'.isEmpty ? '✨' : v['icon'],
            'title': v['title'],
            'subtitle': v['subtitle'] ?? '',
            'pills': '${v['pills'] ?? ''}'.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList(),
            'is_active': v['is_active'] == true,
          };
          if (s == null) {
            await Api.post('/onboarding', {...body, 'app': _app, 'sort_order': list.length + 1});
          } else {
            await Api.put('/onboarding/${s['id']}', body);
          }
        });
    if (saved && mounted) {
      toast(context, s == null ? 'Slide added' : 'Slide updated');
      _loader.currentState?.reload();
    }
  }

  Future<void> _move(List<Map<String, dynamic>> list, int i, int dir, Future<void> Function() reload) async {
    final j = i + dir;
    if (j < 0 || j >= list.length) return;
    final order = [...list];
    final t = order[i];
    order[i] = order[j];
    order[j] = t;
    await runAction(context, () async {
      for (var k = 0; k < order.length; k++) {
        if (numOf(order[k]['sort_order']) != k + 1) await Api.put('/onboarding/${order[k]['id']}', {'sort_order': k + 1});
      }
    });
    reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('App Onboarding')),
        body: Loader<List<Map<String, dynamic>>>(
          key: _loader,
          load: () async => rowsOf(await Api.get('/onboarding')),
          builder: (c, all, reload) {
            final list = all.where((s) => s['app'] == _app).toList()..sort((a, b) => numOf(a['sort_order']).compareTo(numOf(b['sort_order'])));
            final visible = list.where((s) => s['is_active'] == true).toList();
            return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Text('Welcome slides people see the first time they open the app. Changes reach phones the next time the app opens.',
                    style: TextStyle(color: C.muted, fontSize: 12.5)),
              ),
              FilterChips(
                options: [
                  ('user', 'User app (${all.where((s) => s['app'] == 'user').length})'),
                  ('astrologer', 'Astrologer app (${all.where((s) => s['app'] == 'astrologer').length})'),
                ],
                value: _app,
                onChanged: (v) => setState(() => _app = v),
              ),
              const SizedBox(height: 12),
              if (list.length < 6)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Align(alignment: Alignment.centerLeft, child: Act('New slide', icon: Icons.add, tone: Tone.orange, onTap: () => _edit(list))),
                ),
              if (list.isEmpty) const EmptyState('No slides. The app shows its built-in welcome slides.'),
              for (final (i, s) in list.indexed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: RowCard(
                    leading: Text('${s['icon'] ?? '✨'}', style: const TextStyle(fontSize: 26)),
                    title: '${s['title'] ?? ''}'.replaceAll('\n', ' '),
                    subtitle: '${s['subtitle'] ?? ''}',
                    status: s['is_active'] == true ? null : const Pill('Hidden'),
                    lines: [if (listOf(s['pills']).isNotEmpty) Line(listOf(s['pills']).join(' · '), color: C.gold)],
                    actions: [
                      IconButton(onPressed: i == 0 ? null : () => _move(list, i, -1, reload), icon: const Icon(Icons.arrow_upward, size: 18), tooltip: 'Move up'),
                      IconButton(
                          onPressed: i == list.length - 1 ? null : () => _move(list, i, 1, reload), icon: const Icon(Icons.arrow_downward, size: 18), tooltip: 'Move down'),
                      Act(s['is_active'] == true ? 'Shown' : 'Hidden',
                          icon: s['is_active'] == true ? Icons.toggle_on : Icons.toggle_off,
                          tone: s['is_active'] == true ? Tone.success : Tone.gray, onTap: () async {
                        if (await runAction(c, () => Api.put('/onboarding/${s['id']}', {'is_active': s['is_active'] != true}))) reload();
                      }),
                      Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(list, s)),
                      Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                        if (await confirm(c, 'Delete the slide "${'${s['title']}'.replaceAll('\n', ' ')}"?', ok: 'Delete', danger: true) &&
                            c.mounted &&
                            await runAction(c, () => Api.delete('/onboarding/${s['id']}'), done: 'Slide deleted')) {
                          reload();
                        }
                      }),
                    ],
                  ),
                ),
              if (visible.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Text('What people see, in order', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                SizedBox(
                  height: 330,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => _SlidePreview(s: visible[i], last: i == visible.length - 1, index: i, total: visible.length),
                  ),
                ),
              ],
            ]);
          },
        ),
      );
}

class _SlidePreview extends StatelessWidget {
  final Map s;
  final bool last;
  final int index, total;
  const _SlidePreview({required this.s, required this.last, required this.index, required this.total});
  @override
  Widget build(BuildContext context) => Container(
        width: 180,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A1607), C.bg]),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: C.border, width: 3),
        ),
        child: Column(children: [
          const Align(alignment: Alignment.centerRight, child: Text('Skip', style: TextStyle(color: C.muted, fontSize: 10))),
          const Spacer(),
          Text('${s['icon'] ?? '✨'}', style: const TextStyle(fontSize: 40)),
          const SizedBox(height: 10),
          Text('${s['title'] ?? ''}', textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          const SizedBox(height: 6),
          Text('${s['subtitle'] ?? ''}', textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text2, fontSize: 10.5)),
          const SizedBox(height: 8),
          Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
            for (final p in listOf(s['pills']))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(border: Border.all(color: C.orange.withValues(alpha: 0.5)), borderRadius: BorderRadius.circular(10)),
                child: Text(p, style: const TextStyle(color: C.orange, fontSize: 9)),
              ),
          ]),
          const Spacer(),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < total; i++)
              Container(
                width: i == index ? 14 : 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: i == index ? C.orange : C.border, borderRadius: BorderRadius.circular(3)),
              ),
          ]),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(color: C.orange, borderRadius: BorderRadius.circular(10)),
            child: Text(last ? 'Get Started' : 'Continue →', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}

// ── Community ────────────────────────────────────────────────────────────────

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  String _status = '';
  int? _total;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Community')),
        body: PagedList(
          path: '/community',
          query: {'status': _status},
          onTotal: (t) => setState(() => _total = t),
          empty: 'No posts found',
          header: Column(children: [
            const SizedBox(height: 12),
            FilterChips(
              options: const [('pending', 'Pending'), ('approved', 'Approved'), ('rejected', 'Rejected'), ('', 'All')],
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
            TotalLine(_total == null ? '' : '${count(_total)} posts'),
          ]),
          itemBuilder: (c, p, reload) {
            final status = p['status'] ?? 'pending';
            Future<void> act(Future<void> Function() f, String done) async {
              if (await runAction(c, f, done: done)) reload();
            }

            return RowCard(
              title: dash(p['author_name']),
              subtitle: dash(p['author_email']),
              status: statusPill(status),
              lines: [
                const SizedBox(height: 2),
                Text('${p['content'] ?? ''}', style: const TextStyle(color: C.text, height: 1.4)),
                const SizedBox(height: 6),
                Line('${p['category'] ?? 'No category'} · ${p['likes_count'] ?? 0} likes · ${fmtDateTime(p['created_at'])}', icon: Icons.info_outline),
              ],
              actions: [
                if (status != 'approved') Act('Approve', icon: Icons.check, tone: Tone.success, onTap: () => act(() => Api.post('/community/${p['id']}/approve'), 'Post approved')),
                if (status != 'rejected') Act('Reject', icon: Icons.close, tone: Tone.warning, onTap: () => act(() => Api.post('/community/${p['id']}/reject'), 'Post rejected')),
                Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                  if (await confirm(c, 'Delete this post permanently?', ok: 'Delete', danger: true)) act(() => Api.delete('/community/${p['id']}'), 'Post deleted');
                }),
              ],
            );
          },
        ),
      );
}

// ── Push notifications ───────────────────────────────────────────────────────

const _signs = ['Aries', 'Taurus', 'Gemini', 'Cancer', 'Leo', 'Virgo', 'Libra', 'Scorpio', 'Sagittarius', 'Capricorn', 'Aquarius', 'Pisces'];
const _app = 'https://grahvarta.com/app';
const _links = [
  ('', 'Just open the app'),
  ('$_app/coupons', 'Coupons & Offers'),
  ('$_app/refer', 'Refer & Earn'),
  ('$_app/poojas', 'Book a pooja'),
  ('$_app/book-session', 'Book a session'),
  ('$_app/kundli', 'Free Kundli'),
  ('$_app/horoscope', 'My horoscope'),
  ('$_app/reports', 'My reports'),
  ('$_app/wallet', 'Wallet / recharge'),
  ('$_app/notifications', 'Notifications'),
  ('https://shops.grahvarta.com', 'Store (shops.grahvarta.com)'),
  ('https://shops.grahvarta.com/c/gemstones', 'Store: Gemstones'),
  ('custom', 'Custom link…'),
];

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _mode = 'broadcast', _link = '', _plan = '', _sign = '';
  final _title = TextEditingController(), _body = TextEditingController(), _custom = TextEditingController(text: 'https://');
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _custom.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      toast(context, 'Title and message are required', error: true);
      return;
    }
    final link = _link == 'custom' ? _custom.text.trim() : _link;
    if (link.isNotEmpty && !RegExp(r'^(https://|grahvarta://)\S+$', caseSensitive: false).hasMatch(link)) {
      toast(context, 'Link must start with https:// or grahvarta://', error: true);
      return;
    }
    final who = _mode == 'broadcast' ? 'every user' : 'the chosen segment';
    if (!await confirm(context, 'Send this notification to $who?', message: _title.text.trim(), ok: 'Send')) return;
    setState(() => _sending = true);
    try {
      final payload = <String, dynamic>{'title': _title.text.trim(), 'body': _body.text.trim(), if (link.isNotEmpty) 'link': link};
      if (_mode == 'segment') {
        payload['segment'] = {if (_plan.isNotEmpty) 'subscription_plan': _plan, if (_sign.isNotEmpty) 'sun_sign': _sign};
      }
      final r = await Api.post(_mode == 'broadcast' ? '/notifications/broadcast' : '/notifications/segment', payload);
      if (!mounted) return;
      toast(context, 'Sent to ${r['sent'] ?? 0} device(s)');
      _title.clear();
      _body.clear();
      setState(() => _link = '');
    } catch (e) {
      if (mounted) toast(context, errText(e, 'Failed to send'), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Push Notifications')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'broadcast', label: Text('All users'), icon: Icon(Icons.campaign_outlined)),
              ButtonSegment(value: 'segment', label: Text('Segment'), icon: Icon(Icons.filter_alt_outlined)),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 16),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title', hintText: 'Notification title')),
          const SizedBox(height: 12),
          TextField(controller: _body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'Message', hintText: 'Notification body…', alignLabelWithHint: true)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _link,
            isExpanded: true,
            dropdownColor: C.card,
            decoration: const InputDecoration(labelText: 'Open on tap (optional)'),
            items: [for (final l in _links) DropdownMenuItem(value: l.$1, child: Text(l.$2))],
            onChanged: (v) => setState(() => _link = v ?? ''),
          ),
          if (_link == 'custom') ...[
            const SizedBox(height: 12),
            TextField(controller: _custom, decoration: const InputDecoration(labelText: 'Custom link', hintText: 'https://grahvarta.com/app/pooja/<id>')),
          ],
          const SizedBox(height: 6),
          const Text("GrahVarta links open the matching screen in the app (or the website if the app isn't installed). Other https links open in the browser.",
              style: TextStyle(color: C.muted, fontSize: 12)),
          if (_mode == 'segment') ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _plan,
              dropdownColor: C.card,
              decoration: const InputDecoration(labelText: 'Subscription plan'),
              items: const [
                DropdownMenuItem(value: '', child: Text('All plans')),
                DropdownMenuItem(value: 'free', child: Text('Free')),
                DropdownMenuItem(value: 'basic', child: Text('Basic')),
                DropdownMenuItem(value: 'premium', child: Text('Premium')),
              ],
              onChanged: (v) => setState(() => _plan = v ?? ''),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _sign,
              dropdownColor: C.card,
              decoration: const InputDecoration(labelText: 'Sun sign'),
              items: [const DropdownMenuItem(value: '', child: Text('All signs')), for (final s in _signs) DropdownMenuItem(value: s.toLowerCase(), child: Text(s))],
              onChanged: (v) => setState(() => _sign = v ?? ''),
            ),
            const SizedBox(height: 6),
            const Text('Filters are combined (users must match all of them).', style: TextStyle(color: C.muted, fontSize: 12)),
          ],
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _sending ? null : _send,
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
            label: Text(_mode == 'broadcast' ? 'Send to all users' : 'Send to segment'),
          ),
        ]),
      );
}

// ── Reports (report catalog) ─────────────────────────────────────────────────

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? r]) async {
    final saved = await openForm(context,
        title: r == null ? 'Add report' : 'Edit report',
        submitLabel: r == null ? 'Create report' : 'Save changes',
        initial: r == null ? {'icon': '📄', 'sort_order': 0} : {...r, 'inclusions': listOf(r['inclusions']).join('\n')},
        fields: [
          F.text('icon', 'Icon (emoji)'),
          F.text('name', 'Name', hint: 'e.g. Career (Salaried Employee)', required: true),
          F.text('category', 'Category', hint: 'e.g. Plan Your Professional Roadmap', required: true),
          F.number('sort_order', 'Sort order', decimal: false),
          F.multiline('description', 'Description', hint: 'Short description shown to users'),
          F.multiline('inclusions', 'Inclusions (one per line)', hint: 'Life purpose & soul mission\nKey life themes'),
        ],
        onSubmit: (v) async {
          final body = {
            'name': v['name'],
            'category': v['category'],
            'icon': v['icon'],
            'description': v['description'],
            'inclusions': '${v['inclusions'] ?? ''}'.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
            'sort_order': (v['sort_order'] as num?)?.toInt() ?? 0,
          };
          if (r == null) {
            await Api.post('/reports', body);
          } else {
            await Api.put('/reports/${r['id']}', body);
          }
        });
    if (saved && mounted) {
      toast(context, r == null ? 'Report created' : 'Report updated');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(), backgroundColor: C.orange, icon: const Icon(Icons.add), label: const Text('Add report')),
        body: Loader<List<Map<String, dynamic>>>(
          key: _loader,
          load: () async => rowsOf(await Api.get('/reports')),
          builder: (c, rows, reload) => rows.isEmpty
              ? ListView(children: const [EmptyState('No reports yet')])
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (c, i) {
                    final r = rows[i];
                    return RowCard(
                      leading: Text('${r['icon'] ?? '📄'}', style: const TextStyle(fontSize: 24)),
                      title: dash(r['name']),
                      subtitle: dash(r['category']),
                      status: statusPill(r['is_active'] == true ? 'active' : 'inactive', r['is_active'] == true ? 'Active' : 'Inactive'),
                      lines: [Line('${count(r['total_unlocks'])} unlocks · ★ ${r['avg_rating'] ?? '—'} · sort ${r['sort_order'] ?? 0}', icon: Icons.insights)],
                      actions: [
                        Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(r)),
                        Act(r['is_active'] == true ? 'Turn off' : 'Turn on', icon: r['is_active'] == true ? Icons.toggle_on : Icons.toggle_off, onTap: () async {
                          if (await runAction(c, () => Api.post('/reports/${r['id']}/toggle'))) reload();
                        }),
                        Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                          if (await confirm(c, 'Delete "${r['name']}"?', message: 'This cannot be undone.', ok: 'Delete', danger: true) &&
                              c.mounted &&
                              await runAction(c, () => Api.delete('/reports/${r['id']}'), done: 'Report deleted')) {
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

// ── Tutorial videos ──────────────────────────────────────────────────────────

String? youTubeId(String url) =>
    RegExp(r'(?:youtu\.be/|youtube\.com/(?:watch\?(?:.*&)?v=|embed/|shorts/|live/))([\w-]{11})').firstMatch(url)?.group(1);

class TutorialsScreen extends StatefulWidget {
  const TutorialsScreen({super.key});
  @override
  State<TutorialsScreen> createState() => _TutorialsScreenState();
}

class _TutorialsScreenState extends State<TutorialsScreen> {
  String _tab = 'user';
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? v0]) async {
    final saved = await openForm(context,
        title: v0 == null ? 'New tutorial video' : 'Edit video',
        submitLabel: v0 == null ? 'Add video' : 'Save changes',
        initial: v0 == null
            ? {'audience': _tab, 'sort_order': 0, 'is_active': true}
            : {...v0, 'thumbnail_url': '${v0['thumbnail_url'] ?? ''}'.contains('img.youtube.com') ? '' : v0['thumbnail_url']},
        fields: [
          F.select('audience', 'Show to', const [('user', 'User app & website'), ('astrologer', 'Astrologer app & portal')]),
          F.text('title', 'Title', hint: 'e.g. How to book a pooja', required: true),
          F.text('video_url', 'Video link', hint: 'https://youtu.be/…', required: true),
          F.note('YouTube links show their thumbnail automatically. The app opens the video when tapped.'),
          F.text('thumbnail_url', 'Thumbnail image link (optional)', hint: 'Leave empty for YouTube'),
          F.multiline('description', 'Description (optional)'),
          F.number('sort_order', 'Order (lower shows first)', decimal: false),
          F.toggle('is_active', 'Visible'),
        ],
        onSubmit: (v) async {
          final url = '${v['video_url']}'.trim();
          if (!RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(url)) throw const ApiException('Enter a video link (YouTube or https://…)');
          final body = {
            'audience': v['audience'],
            'title': v['title'],
            'description': '${v['description'] ?? ''}'.isEmpty ? null : v['description'],
            'video_url': url,
            'thumbnail_url': '${v['thumbnail_url'] ?? ''}'.isEmpty ? null : v['thumbnail_url'],
            'sort_order': v['sort_order'] ?? 0,
            'is_active': v['is_active'] == true,
          };
          if (v0 == null) {
            await Api.post('/tutorials', body);
          } else {
            await Api.put('/tutorials/${v0['id']}', body);
          }
        });
    if (saved && mounted) {
      toast(context, v0 == null ? 'Video added' : 'Video updated');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tutorial Videos')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(), backgroundColor: C.orange, icon: const Icon(Icons.add), label: const Text('New video')),
        body: Loader<List<Map<String, dynamic>>>(
          key: _loader,
          load: () async => rowsOf(await Api.get('/tutorials')),
          builder: (c, all, reload) {
            final list = all.where((v) => v['audience'] == _tab).toList();
            return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Text('How-to videos on the home screen of the user app / website and the astrologer app / portal.', style: TextStyle(color: C.muted, fontSize: 12.5)),
              ),
              FilterChips(
                options: [
                  ('user', 'User app & website (${all.where((v) => v['audience'] == 'user').length})'),
                  ('astrologer', 'Astrologer app & portal (${all.where((v) => v['audience'] == 'astrologer').length})'),
                ],
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
              const SizedBox(height: 12),
              if (list.isEmpty) const EmptyState('No videos yet. The tutorials section stays hidden in the app until you add one.', icon: Icons.play_circle_outline),
              for (final v in list)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Builder(builder: (_) {
                    final yt = youTubeId('${v['video_url'] ?? ''}');
                    final thumb = '${v['thumbnail_url'] ?? ''}'.isNotEmpty ? '${v['thumbnail_url']}' : (yt == null ? null : 'https://img.youtube.com/vi/$yt/hqdefault.jpg');
                    return RowCard(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 80,
                          height: 46,
                          color: C.surfaceLight,
                          child: thumb == null
                              ? const Icon(Icons.play_circle_outline, color: C.muted)
                              : CachedNetworkImage(imageUrl: thumb, fit: BoxFit.cover, errorWidget: (_, _, _) => const Icon(Icons.play_circle_outline, color: C.muted)),
                        ),
                      ),
                      title: dash(v['title']),
                      subtitle: '${v['description'] ?? ''}',
                      status: v['is_active'] == true ? Pill('#${v['sort_order'] ?? 0}') : const Pill('Hidden'),
                      lines: [Line('${v['video_url'] ?? ''}', icon: Icons.link, maxLines: 1)],
                      actions: [
                        Act(v['is_active'] == true ? 'Shown' : 'Hidden',
                            icon: v['is_active'] == true ? Icons.toggle_on : Icons.toggle_off,
                            tone: v['is_active'] == true ? Tone.success : Tone.gray, onTap: () async {
                          if (await runAction(c, () => Api.put('/tutorials/${v['id']}', {'is_active': v['is_active'] != true}))) reload();
                        }),
                        Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(v)),
                        Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                          if (await confirm(c, 'Delete "${v['title']}"?', ok: 'Delete', danger: true) &&
                              c.mounted &&
                              await runAction(c, () => Api.delete('/tutorials/${v['id']}'), done: 'Video deleted')) {
                            reload();
                          }
                        }),
                      ],
                    );
                  }),
                ),
            ]);
          },
        ),
      );
}
