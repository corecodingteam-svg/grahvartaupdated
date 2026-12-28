// Money & offers: Transactions, Withdrawals, Coupons, Recharge Offers, Refer & Earn,
// Astrologer Coupon Codes (admin-portal pages of the same names).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api.dart';
import '../core/forms.dart';
import '../core/ui.dart';

// ── Transactions ─────────────────────────────────────────────────────────────

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _type = '';
  int? _total;
  final _list = GlobalKey<PagedListState>();

  Future<void> _manual(String type) async {
    final saved = await openForm(context,
        title: type == 'credit' ? 'Manual credit' : 'Manual debit',
        submitLabel: 'Confirm',
        fields: [
          F.text('user_id', 'User ID', hint: 'UUID (from the user’s page)', required: true),
          F.number('amount', 'Amount (₹)', required: true),
          F.text('description', 'Description', hint: 'Reason…'),
        ],
        onSubmit: (v) => Api.post('/wallet/$type', {'user_id': v['user_id'], 'amount': v['amount'], 'description': v['description']}));
    if (saved && mounted) {
      toast(context, type == 'credit' ? 'Credit successful' : 'Debit successful');
      _list.currentState?.reload();
    }
  }

  Future<void> _refund(Map t, VoidCallback reload) async {
    final reason = await promptText(context, 'Refund ${rs(t['amount'])}?', hint: 'Refund reason', ok: 'Refund');
    if (reason == null || !mounted) return;
    if (await runAction(context, () => Api.post('/transactions/${t['id']}/refund', {'reason': reason}), done: 'Refunded')) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Transactions'), actions: [
          TextButton.icon(onPressed: () => _manual('credit'), icon: const Icon(Icons.add, size: 18), label: const Text('Credit')),
          TextButton.icon(onPressed: () => _manual('debit'), icon: const Icon(Icons.remove, size: 18), label: const Text('Debit')),
        ]),
        body: PagedList(
          key: _list,
          path: '/transactions',
          limit: 50,
          query: {'type': _type},
          onTotal: (t) => setState(() => _total = t),
          empty: 'No transactions',
          header: Column(children: [
            const SizedBox(height: 12),
            FilterChips(
              options: const [('', 'All'), ('credit', 'Credit'), ('debit', 'Debit'), ('refund', 'Refund')],
              value: _type,
              onChanged: (v) => setState(() => _type = v),
            ),
            TotalLine(_total == null ? '' : '${count(_total)} transactions'),
          ]),
          itemBuilder: (c, t, reload) {
            final type = '${t['type']}';
            final color = type == 'credit' ? C.success : type == 'debit' ? C.error : C.warning;
            return RowCard(
              title: dash(t['user_name']),
              subtitle: dash(t['user_email']),
              status: Text('${type == 'debit' ? '−' : '+'}${rs(t['amount'])}', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 15)),
              lines: [
                Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Pill(cap(type), tone: type == 'credit' ? Tone.success : type == 'debit' ? Tone.error : Tone.warning),
                  statusPill(t['status']),
                  Text(fmtDateTime(t['created_at']), style: const TextStyle(color: C.muted, fontSize: 12)),
                ]),
                if ('${t['description'] ?? ''}'.isNotEmpty) Line('${t['description']}', icon: Icons.notes),
                Line('${t['payment_gateway'] ?? 'No gateway'} · #${'${t['id'] ?? ''}'.padRight(8).substring(0, 8).trim()}', icon: Icons.receipt_outlined),
              ],
              actions: [
                if (type == 'debit' && t['status'] != 'refunded')
                  Act('Refund', icon: Icons.replay, tone: Tone.warning, onTap: () => _refund(t, reload)),
              ],
            );
          },
        ),
      );
}

// ── Withdrawals ──────────────────────────────────────────────────────────────

class WithdrawalsScreen extends StatefulWidget {
  const WithdrawalsScreen({super.key});
  @override
  State<WithdrawalsScreen> createState() => _WithdrawalsScreenState();
}

class _WithdrawalsScreenState extends State<WithdrawalsScreen> {
  String _status = 'pending';
  int? _total;

  String _payout(Map w) => switch (w['payout_method']) {
        null => '—',
        'upi' => 'UPI ${dash(w['upi_id'])}',
        'paytm' => 'Paytm ${dash(w['paytm_number'])}',
        _ => 'Bank ${dash(w['bank_account_number'])} · ${dash(w['bank_ifsc'])}${w['bank_name'] == null ? '' : ' · ${w['bank_name']}'}',
      };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Withdrawals')),
        body: PagedList(
          path: '/withdrawals',
          query: {'status': _status},
          onTotal: (t) => setState(() => _total = t),
          empty: 'No withdrawal requests',
          header: Column(children: [
            const SizedBox(height: 12),
            FilterChips(
              options: const [('pending', 'Pending'), ('processing', 'Processing'), ('completed', 'Completed'), ('rejected', 'Rejected'), ('', 'All')],
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
            TotalLine(_total == null ? '' : '${count(_total)} requests'),
          ]),
          itemBuilder: (c, w, reload) => RowCard(
            title: dash(w['astrologer_name']),
            subtitle: dash(w['astrologer_email']),
            status: Text(rs(w['amount']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            lines: [
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                statusPill(w['status']),
                Text(fmtDateTime(w['requested_at']), style: const TextStyle(color: C.muted, fontSize: 12)),
              ]),
              Line(_payout(w), icon: Icons.account_balance_outlined),
              if (w['remarks'] != null) Line('${w['remarks']}', icon: Icons.notes),
            ],
            actions: [
              if (w['status'] == 'pending') ...[
                Act('Approve', icon: Icons.check, tone: Tone.success, onTap: () async {
                  if (!await confirm(c, 'Approve ${rs(w['amount'])} for ${w['astrologer_name']}?', ok: 'Approve')) return;
                  if (c.mounted && await runAction(c, () => Api.post('/withdrawals/${w['id']}/approve'), done: 'Approved and queued for processing')) reload();
                }),
                Act('Reject', icon: Icons.close, tone: Tone.error, onTap: () async {
                  final reason = await promptText(c, 'Reject this withdrawal?', hint: 'Rejection reason', ok: 'Reject');
                  if (reason == null || !c.mounted) return;
                  if (await runAction(c, () => Api.post('/withdrawals/${w['id']}/reject', {'reason': reason}), done: 'Rejected and amount refunded to the astrologer')) {
                    reload();
                  }
                }),
              ],
            ],
          ),
        ),
      );
}

// ── Coupons & offers ─────────────────────────────────────────────────────────

const couponCategories = [
  ('general', 'General offer'),
  ('festival', 'Festival offer'),
  ('scheduled_session', 'Upcoming scheduled session offer'),
  ('new_user', 'New user offer'),
  ('special', 'Special / limited offer'),
];
const couponApplies = [
  ('recharge', 'Wallet recharge'),
  ('consultation', 'Chat / call (live)'),
  ('scheduled_session', 'Advance session booking'),
  ('pooja', 'Pooja booking'),
];
String labelOf(List<(String, String)> list, Object? key) => list.firstWhere((e) => e.$1 == key, orElse: () => ('', cap(key))).$2;

Tone couponTone(Object? s) => switch (s) {
      'live' => Tone.success,
      'upcoming' => Tone.info,
      'expired' => Tone.error,
      'exhausted' => Tone.warning,
      _ => Tone.gray,
    };

class CouponsScreen extends StatefulWidget {
  const CouponsScreen({super.key});
  @override
  State<CouponsScreen> createState() => _CouponsScreenState();
}

class _CouponsScreenState extends State<CouponsScreen> {
  String _state = '', _category = '', _applies = '', _q = '';
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();
  Map<String, int> _counts = {};
  List<(String, String)>? _astrologers;

  Future<List<(String, String)>> _loadAstrologers() async {
    if (_astrologers != null) return _astrologers!;
    try {
      final r = await Api.get('/astrologers', {'status': 'approved', 'limit': 1000});
      _astrologers = [for (final a in rowsOf(r)) ('${a['id']}', '${a['display_name'] ?? a['name'] ?? 'Astrologer'}')];
    } catch (_) {
      _astrologers = [];
    }
    return _astrologers!;
  }

  Future<void> _edit([Map<String, dynamic>? c]) async {
    final astros = await _loadAstrologers();
    if (!mounted) return;
    final isEdit = c != null;
    final saved = await openForm(context,
        title: isEdit ? 'Edit coupon' : 'New coupon',
        submitLabel: isEdit ? 'Save changes' : 'Create coupon',
        initial: isEdit
            ? {
                ...c,
                'consultation_types': listOf(c['consultation_types']),
                'unlimited': c['max_uses'] == null,
                'starts_now': false,
                'no_expiry': c['expires_at'] == null,
                'banner_color': c['banner_color'] ?? '#F97316',
                'astrologer_id': c['astrologer_id'] ?? '',
              }
            : {
                'category': 'general',
                'applies_to': 'recharge',
                'discount_type': 'percent',
                'unlimited': true,
                'starts_now': true,
                'is_active': true,
                'show_on_home': true,
                'banner_color': '#F97316',
                'astrologer_id': '',
              },
        fields: [
          F.text('code', 'Coupon code', hint: 'Letters, digits, - or _. Users type this (any case).', required: true),
          F.text('title', 'Title (shown to users)', hint: 'Diwali special', required: true),
          F.multiline('description', 'Description (optional)', hint: 'Terms or a short line about the offer'),
          F.select('category', 'Offer type', couponCategories),
          F.text('festival_name', 'Festival name', hint: 'Diwali, Holi, Navratri…', visible: (v) => v['category'] == 'festival'),
          F.select('applies_to', 'Where can it be used?', couponApplies,
              hint: 'One coupon per recharge, call/chat and booking. Each user can use a coupon once.'),
          F.multi('consultation_types', 'Consultation types', const [('chat', 'Chat'), ('voice', 'Call'), ('video', 'Video')],
              hint: 'None ticked = all types', visible: (v) => v['applies_to'] == 'consultation'),
          F.select('astrologer_id', "Astrologer's own code (optional)", [('', 'Everyone (general coupon)'), ...astros],
              hint: 'Valid only with that astrologer, shown on their profile and hidden from the general list.',
              visible: (v) => v['applies_to'] == 'consultation'),
          F.select('discount_type', 'Discount type', const [('percent', 'Percent'), ('flat', 'Flat ₹')], visible: (v) => v['applies_to'] != 'consultation'),
          F.select('discount_type', 'Discount type', const [('percent', 'Percent off'), ('flat', 'Flat ₹ off'), ('free_minutes', 'Free minutes')],
              visible: (v) => v['applies_to'] == 'consultation'),
          F.number('discount_value', 'Discount value', hint: 'Percent, ₹ amount or free minutes, per the type above', required: true),
          F.number('max_discount', 'Maximum discount ₹ (optional)', hint: 'Caps the percent', visible: (v) => v['discount_type'] == 'percent'),
          F.number('min_amount', 'Minimum amount ₹ (optional)', visible: (v) => v['applies_to'] != 'consultation'),
          F.toggle('unlimited', 'Unlimited total uses'),
          F.number('max_uses', 'Total uses', decimal: false, required: true, visible: (v) => v['unlimited'] != true),
          F.toggle('starts_now', 'Starts now', hint: 'A future start makes it an upcoming offer'),
          F.dateTime('starts_at', 'Starts at', required: true, visible: (v) => v['starts_now'] != true),
          F.toggle('no_expiry', 'No expiry'),
          F.dateTime('expires_at', 'Expires at', required: true, visible: (v) => v['no_expiry'] != true),
          F.toggle('show_on_home', 'Show on home banner'),
          F.text('banner_color', 'Banner colour', hint: '#F97316'),
          F.toggle('is_active', 'Active'),
        ],
        onSubmit: (v) async {
          final consult = v['applies_to'] == 'consultation';
          var type = '${v['discount_type']}';
          if (type == 'free_minutes' && !consult) type = 'percent';
          final value = numOf(v['discount_value']);
          if (value <= 0) throw const ApiException('Enter the discount value');
          if (type == 'percent' && value > 100) throw const ApiException('Percent cannot be more than 100');
          final body = {
            'code': '${v['code']}'.toUpperCase(),
            'title': v['title'],
            'description': '${v['description'] ?? ''}'.isEmpty ? null : v['description'],
            'category': v['category'],
            'festival_name': v['category'] == 'festival' && '${v['festival_name'] ?? ''}'.isNotEmpty ? v['festival_name'] : null,
            'applies_to': v['applies_to'],
            'consultation_types': consult ? v['consultation_types'] : null,
            'discount_type': type,
            'discount_value': value,
            'max_discount': type == 'percent' && v['max_discount'] != null ? v['max_discount'] : null,
            'min_amount': v['min_amount'] ?? 0,
            'max_uses': v['unlimited'] == true ? null : (v['max_uses'] as num?)?.toInt(),
            'starts_at': v['starts_now'] == true ? DateTime.now().toUtc().toIso8601String() : v['starts_at'],
            'expires_at': v['no_expiry'] == true ? null : v['expires_at'],
            'is_active': v['is_active'],
            'show_on_home': v['show_on_home'],
            'banner_color': v['banner_color'],
            'astrologer_id': consult && '${v['astrologer_id'] ?? ''}'.isNotEmpty ? v['astrologer_id'] : null,
          };
          if (isEdit) {
            await Api.put('/coupons/${c['id']}', body);
          } else {
            await Api.post('/coupons', body);
          }
        });
    if (saved && mounted) {
      toast(context, isEdit ? 'Coupon updated' : 'Coupon created');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Coupons & Offers')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _edit(),
          backgroundColor: C.orange,
          icon: const Icon(Icons.add),
          label: const Text('New coupon'),
        ),
        body: Column(children: [
          SearchBox(hint: 'Search code, title or festival…', onSearch: (v) => setState(() => _q = v)),
          const SizedBox(height: 10),
          FilterChips(
            options: [
              ('', 'All'),
              for (final s in ['live', 'upcoming', 'expired', 'exhausted', 'inactive']) (s, '${cap(s)}${(_counts[s] ?? 0) > 0 ? ' (${_counts[s]})' : ''}'),
            ],
            value: _state,
            onChanged: (v) => setState(() => _state = v),
          ),
          const SizedBox(height: 8),
          FilterChips(options: [('', 'All offer types'), ...couponCategories], value: _category, onChanged: (v) => setState(() => _category = v)),
          const SizedBox(height: 8),
          FilterChips(options: [('', 'Used anywhere'), ...couponApplies], value: _applies, onChanged: (v) => setState(() => _applies = v)),
          const SizedBox(height: 8),
          Expanded(
            child: Loader<List<Map<String, dynamic>>>(
              key: _loader,
              load: () async {
                final rows = rowsOf(await Api.get('/coupons', {'state': _state, 'category': _category, 'applies_to': _applies, 'q': _q}));
                final counts = <String, int>{};
                for (final r in rows) {
                  counts['${r['state']}'] = (counts['${r['state']}'] ?? 0) + 1;
                }
                if (mounted && _state.isEmpty) setState(() => _counts = counts);
                return rows;
              },
              builder: (c, rows, reload) => rows.isEmpty
                  ? ListView(children: const [EmptyState('No coupons yet.')])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (c, i) => _couponCard(c, rows[i], reload),
                    ),
            ),
          ),
        ]),
      );

  // Rebuilds the list when a filter changes
  @override
  void setState(VoidCallback fn) {
    final before = '$_state|$_category|$_applies|$_q';
    super.setState(fn);
    if (before != '$_state|$_category|$_applies|$_q') _loader.currentState?.reload();
  }

  Widget _couponCard(BuildContext c, Map<String, dynamic> k, Future<void> Function() reload) => RowCard(
        title: '${k['title'] ?? ''}',
        subtitle: '${k['summary'] ?? ''}',
        status: Pill(cap(k['state']), tone: couponTone(k['state'])),
        lines: [
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: '${k['code']}'));
                toast(c, 'Code copied');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(border: Border.all(color: C.orange.withValues(alpha: 0.5)), borderRadius: BorderRadius.circular(6)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${k['code']}', style: const TextStyle(color: C.orange, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                  const SizedBox(width: 6),
                  const Icon(Icons.copy, size: 12, color: C.orange),
                ]),
              ),
            ),
            if (k['show_on_home'] == true) const Pill('On home banner', tone: Tone.info),
          ]),
          const SizedBox(height: 4),
          if (k['astrologer_name'] != null) Line("${k['astrologer_name']}'s code", icon: Icons.star_outline, color: C.gold),
          Line(
              '${k['category'] == 'festival' && k['festival_name'] != null ? '🎉 ${k['festival_name']}' : labelOf(couponCategories, k['category'])} · ${labelOf(couponApplies, k['applies_to'])}'
              '${listOf(k['consultation_types']).isEmpty ? '' : ' (${listOf(k['consultation_types']).map((t) => t == 'voice' ? 'call' : t).join(', ')})'}',
              icon: Icons.local_offer_outlined),
          Line('Used ${k['used_count'] ?? 0} / ${k['max_uses'] ?? '∞'}', icon: Icons.people_outline),
          Line('From ${fmtDateTime(k['starts_at'])} · ${k['expires_at'] == null ? 'No expiry' : 'To ${fmtDateTime(k['expires_at'])}'}', icon: Icons.schedule),
        ],
        actions: [
          Act('Used by', icon: Icons.people_outline, onTap: () => go(c, CouponRedemptionsScreen(coupon: k))),
          Act(k['is_active'] == true ? 'Switch off' : 'Switch on',
              icon: k['is_active'] == true ? Icons.toggle_on : Icons.toggle_off,
              tone: k['is_active'] == true ? Tone.success : Tone.gray, onTap: () async {
            if (await runAction(c, () => Api.put('/coupons/${k['id']}', {'is_active': k['is_active'] != true}),
                done: k['is_active'] == true ? 'Coupon switched off' : 'Coupon switched on')) {
              reload();
            }
          }),
          Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(k)),
          Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
            if (!await confirm(c, 'Delete coupon ${k['code']}?', ok: 'Delete', danger: true) || !c.mounted) return;
            try {
              final r = await Api.delete('/coupons/${k['id']}');
              if (c.mounted) toast(c, '${r['message'] ?? 'Coupon deleted'}');
              reload();
            } catch (e) {
              if (c.mounted) toast(c, errText(e, 'Delete failed'), error: true);
            }
          }),
        ],
      );
}

class CouponRedemptionsScreen extends StatelessWidget {
  final Map coupon;
  const CouponRedemptionsScreen({super.key, required this.coupon});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Used by: ${coupon['code']}')),
        body: Loader<List<Map<String, dynamic>>>(
          load: () async => rowsOf(await Api.get('/coupons/${coupon['id']}/redemptions')),
          builder: (c, rows, _) => rows.isEmpty
              ? ListView(children: const [EmptyState('Nobody has used this coupon yet.')])
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final r = rows[i];
                    return RowCard(
                      title: dash(r['user_name']),
                      subtitle: dash(r['user_email'] ?? r['user_phone']),
                      status: Text(rs(r['discount_amount']), style: const TextStyle(color: C.success, fontWeight: FontWeight.w800)),
                      lines: [Line('${labelOf(couponApplies, r['context'])} · ${fmtDateTime(r['created_at'])}', icon: Icons.schedule)],
                    );
                  },
                ),
        ),
      );
}

// ── Recharge offers ──────────────────────────────────────────────────────────

class RechargeOffersScreen extends StatefulWidget {
  const RechargeOffersScreen({super.key});
  @override
  State<RechargeOffersScreen> createState() => _RechargeOffersScreenState();
}

class _RechargeOffersScreenState extends State<RechargeOffersScreen> {
  final _loader = GlobalKey<LoaderState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? o]) async {
    final saved = await openForm(context,
        title: o == null ? 'New offer' : 'Edit offer',
        submitLabel: o == null ? 'Create' : 'Save changes',
        initial: o ?? {'sort_order': 0},
        fields: [
          F.number('amount', 'Recharge amount (₹)', hint: 'e.g. 100', required: true),
          F.number('bonus_percent', 'Bonus % (extra credited)', hint: 'e.g. 50', required: true),
          F.text('label', 'Label (shown in app)', hint: 'e.g. 50% Extra'),
          F.number('sort_order', 'Sort order', decimal: false),
        ],
        onSubmit: (v) async {
          final amount = numOf(v['amount']), bonus = numOf(v['bonus_percent']);
          if (amount < 1) throw const ApiException('Amount must be more than 0');
          if (bonus < 0 || bonus > 500) throw const ApiException('Bonus % must be 0–500');
          final body = {'amount': amount, 'bonus_percent': bonus, 'label': v['label'], 'sort_order': v['sort_order'] ?? 0};
          if (o == null) {
            await Api.post('/recharge-offers', body);
          } else {
            await Api.put('/recharge-offers/${o['id']}', body);
          }
        });
    if (saved && mounted) {
      toast(context, o == null ? 'Offer created' : 'Offer updated');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Recharge Offers')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(), backgroundColor: C.orange, icon: const Icon(Icons.add), label: const Text('New offer')),
        body: Loader<List<Map<String, dynamic>>>(
          key: _loader,
          load: () async => rowsOf(await Api.get('/recharge-offers')),
          builder: (c, rows, reload) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 90), children: [
            const Text('Bonus credits shown to users on wallet recharge.', style: TextStyle(color: C.muted, fontSize: 12.5)),
            const SizedBox(height: 12),
            if (rows.isEmpty) const EmptyState('No recharge offers yet. Add one to get started.', icon: Icons.card_giftcard),
            for (final o in rows) ...[
              Builder(builder: (_) {
                final credit = numOf(o['amount']) * (1 + numOf(o['bonus_percent']) / 100);
                final bonus = credit - numOf(o['amount']);
                return RowCard(
                  title: '${rs(o['amount'])}${numOf(o['bonus_percent']) > 0 ? '  +${o['bonus_percent']}%' : ''}',
                  subtitle: 'User gets ${rs(credit.round())} credited${bonus > 0 ? ' (+${rs(bonus.round())} bonus)' : ''}',
                  status: o['is_active'] == true ? Pill('#${o['sort_order'] ?? 0}') : const Pill('Disabled', tone: Tone.error),
                  lines: [if ('${o['label'] ?? ''}'.isNotEmpty) Line('Label: ${o['label']}', icon: Icons.label_outline)],
                  actions: [
                    Act(o['is_active'] == true ? 'Disable' : 'Enable', icon: o['is_active'] == true ? Icons.toggle_on : Icons.toggle_off, onTap: () async {
                      if (await runAction(c, () => Api.put('/recharge-offers/${o['id']}', {'is_active': o['is_active'] != true}),
                          done: o['is_active'] == true ? 'Offer disabled' : 'Offer enabled')) {
                        reload();
                      }
                    }),
                    Act('Edit', icon: Icons.edit_outlined, onTap: () => _edit(o)),
                    Act('Delete', icon: Icons.delete_outline, tone: Tone.error, onTap: () async {
                      if (await confirm(c, 'Delete ${rs(o['amount'])} offer?', ok: 'Delete', danger: true) &&
                          c.mounted &&
                          await runAction(c, () => Api.delete('/recharge-offers/${o['id']}'), done: 'Offer deleted')) {
                        reload();
                      }
                    }),
                  ],
                );
              }),
              const SizedBox(height: 10),
            ],
          ]),
        ),
      );
}

// ── Refer & earn ─────────────────────────────────────────────────────────────

class ReferralsScreen extends StatelessWidget {
  const ReferralsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Refer & Earn')),
        body: Loader<Map<String, dynamic>>(
          load: () async => dataOf(await Api.get('/referrals')),
          builder: (c, d, reload) {
            final s = Map<String, dynamic>.from(d['settings'] as Map? ?? {});
            final t = d['totals'] as Map? ?? {};
            final top = (d['top_referrers'] as List? ?? const []).whereType<Map>().toList();
            final pct = numOf(s['percent']), min = numOf(s['min_recharge']), max = numOf(s['max_reward']);
            final example = 500.0;
            final ex = min > example ? 0 : (example * pct / 100).clamp(0, max > 0 ? max : double.infinity);
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text("Users invite friends with their code and earn a share of the friend's first recharge.", style: TextStyle(color: C.muted, fontSize: 12.5)),
              const SizedBox(height: 12),
              _Stats([('Joined with a code', count(t['referred'])), ('Rewards paid', count(t['rewards'])), ('Paid to wallets', rs(t['paid']))]),
              const SizedBox(height: 12),
              Panel(
                title: 'Reward',
                trailing: TextButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                  onPressed: () async {
                    final saved = await openForm(c, title: 'Referral reward', initial: s, fields: [
                      F.toggle('enabled', 'Rewards on'),
                      F.number('percent', "Inviter gets (% of friend's first recharge)", required: true),
                      F.number('min_recharge', "Friend's recharge must be at least (₹)", required: true),
                      F.number('max_reward', 'Maximum reward per friend (₹, 0 = no cap)'),
                    ], onSubmit: (v) async {
                      final p = numOf(v['percent']);
                      if (p < 0 || p > 100) throw const ApiException('Percent must be between 0 and 100');
                      if (numOf(v['min_recharge']) < 0) throw const ApiException('Minimum recharge must be 0 or more');
                      await Api.put('/referrals', {'enabled': v['enabled'] == true, 'percent': p, 'min_recharge': numOf(v['min_recharge']), 'max_reward': numOf(v['max_reward'])});
                    });
                    if (saved && c.mounted) {
                      toast(c, 'Referral settings saved');
                      reload();
                    }
                  },
                ),
                children: [
                  InfoRow('Rewards', s['enabled'] == true ? 'On' : 'Off', color: s['enabled'] == true ? C.success : C.error),
                  InfoRow('Inviter gets', '$pct% of first recharge'),
                  InfoRow('Minimum recharge', rs(min)),
                  InfoRow('Maximum reward', max > 0 ? rs(max) : 'No cap'),
                  const SizedBox(height: 6),
                  Text('Example: a friend recharges ${rs(example)} → the inviter gets ${rs(ex)}.', style: const TextStyle(color: C.gold, fontSize: 12.5)),
                ],
              ),
              const SizedBox(height: 12),
              Panel(title: 'Rules users see', children: [
                for (final r in [
                  'Your friend must be a new GrahVarta user and sign up with your invite code.',
                  "You get $pct% of your friend's first recharge of ₹${min.round()} or more${max > 0 ? ', up to ₹${max.round()}' : ''}.",
                  "The reward is added to your wallet as soon as your friend's recharge succeeds.",
                  'You are rewarded once per friend. Wallet rewards can be used for consultations, not withdrawn.',
                  'GrahVarta may withhold rewards for fake or duplicate accounts.',
                ])
                  Line('• $r'),
                if (s['enabled'] != true)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Rewards are off: users can still share their code, but nobody is paid.', style: TextStyle(color: C.warning, fontSize: 12.5)),
                  ),
              ]),
              const SizedBox(height: 12),
              Panel(title: 'Top referrers', children: [
                if (top.isEmpty) const Text('No rewards paid yet.', style: TextStyle(color: C.muted)),
                for (final u in top)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(dash(u['name'])),
                    subtitle: Text('${dash(u['email'])} · ${u['referral_code'] ?? ''} · ${u['rewards'] ?? 0} friends', style: const TextStyle(color: C.muted)),
                    trailing: Text(rs(u['earned']), style: const TextStyle(fontWeight: FontWeight.w700, color: C.success)),
                  ),
              ]),
            ]);
          },
        ),
      );
}

class _Stats extends StatelessWidget {
  final List<(String, String)> items;
  const _Stats(this.items);
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final s in items)
            Container(
              width: w,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.$2, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text(s.$1, style: const TextStyle(color: C.muted, fontSize: 12)),
              ]),
            ),
        ]);
      });
}

// ── Astrologer coupon codes ──────────────────────────────────────────────────

class AstrologerCouponsScreen extends StatelessWidget {
  const AstrologerCouponsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Astrologer Coupon Codes')),
        body: Loader<Map<String, dynamic>>(
          load: () async => dataOf(await Api.get('/astrologer-coupons')),
          builder: (c, d, reload) {
            final s = Map<String, dynamic>.from(d['settings'] as Map? ?? {});
            final t = d['totals'] as Map? ?? {};
            final astros = (d['astrologers'] as List? ?? const []).whereType<Map>().toList();
            final recent = (d['recent'] as List? ?? const []).whereType<Map>().toList();
            const example = 1000.0;
            var off = example * numOf(s['percent']) / 100;
            if (numOf(s['max_discount']) > 0) off = off.clamp(0, numOf(s['max_discount']));
            final paid = example - off;
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text("Each astrologer's code gives users a discount on pooja bookings and store orders; the astrologer earns a commission.",
                  style: TextStyle(color: C.muted, fontSize: 12.5)),
              const SizedBox(height: 12),
              _Stats([
                ('Times used', count(t['uses'])),
                ('Discount given', rs(t['discount'])),
                ('Commission paid', rs(t['commission_paid'])),
                ('Commission pending', rs(t['commission_pending'])),
              ]),
              const SizedBox(height: 12),
              Panel(
                title: 'Discount and commission',
                trailing: TextButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                  onPressed: () async {
                    final saved = await openForm(c, title: 'Coupon code settings', initial: s, fields: [
                      F.toggle('enabled', 'Codes on'),
                      F.number('percent', 'User discount (% off the pooja / order)', required: true),
                      F.number('max_discount', 'Maximum discount per booking / order (₹, 0 = no cap)'),
                      F.number('commission_percent', 'Astrologer commission (% of what the user pays)', required: true),
                    ], onSubmit: (v) async {
                      final p = numOf(v['percent']), cm = numOf(v['commission_percent']);
                      if (p < 0 || p > 100) throw const ApiException('Discount must be between 0 and 100%');
                      if (cm < 0 || cm > 100) throw const ApiException('Commission must be between 0 and 100%');
                      await Api.put('/astrologer-coupons', {'enabled': v['enabled'] == true, 'percent': p, 'max_discount': numOf(v['max_discount']), 'commission_percent': cm});
                    });
                    if (saved && c.mounted) {
                      toast(c, 'Coupon code settings saved');
                      reload();
                    }
                  },
                ),
                children: [
                  InfoRow('Codes', s['enabled'] == true ? 'On' : 'Off', color: s['enabled'] == true ? C.success : C.error),
                  InfoRow('User discount', '${numOf(s['percent'])}%'),
                  InfoRow('Maximum discount', numOf(s['max_discount']) > 0 ? rs(s['max_discount']) : 'No cap'),
                  InfoRow('Commission', '${numOf(s['commission_percent'])}% of what the user pays'),
                  const SizedBox(height: 6),
                  Text(
                      'Example: a ${rs(example)} pooja → the user pays ${rs(paid)} (${rs(off)} off) and the astrologer earns ${rs(paid * numOf(s['commission_percent']) / 100)}.',
                      style: const TextStyle(color: C.gold, fontSize: 12.5)),
                  if (s['enabled'] != true)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Codes are off: users cannot apply them.', style: TextStyle(color: C.warning, fontSize: 12.5)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Panel(title: 'How it works', children: [
                Line('• Every astrologer has a coupon code. Change it in Astrologers → Edit.'),
                Line("• Users enter it when booking a pooja or at the store checkout. It covers every seller's products."),
                Line('• A user can use a code any number of times. GrahVarta pays for the discount; sellers get their full price.'),
                Line("• The commission is added to the astrologer's earnings when the pooja is completed or the store order is delivered."),
                Line('• Store orders are checked every 15 minutes (and when this page opens).'),
              ]),
              const SizedBox(height: 12),
              Panel(title: 'Astrologers', children: [
                if (astros.isEmpty) const Text('No code has been used yet.', style: TextStyle(color: C.muted)),
                for (final a in astros)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(dash(a['display_name'])),
                    subtitle: Text('${a['code'] ?? ''} · ${a['uses'] ?? 0} uses · pending ${rs(a['pending'])}', style: const TextStyle(color: C.muted)),
                    trailing: Text(rs(a['earned']), style: const TextStyle(fontWeight: FontWeight.w700, color: C.success)),
                  ),
              ]),
              const SizedBox(height: 12),
              Panel(title: 'Recent uses', children: [
                if (recent.isEmpty) const Text('Nothing yet.', style: TextStyle(color: C.muted)),
                for (final u in recent)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(
                          child: Text('${u['source'] == 'pooja' ? 'Pooja' : 'Store'} ${u['reference_no'] ?? ''}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        statusPill(u['status']),
                      ]),
                      Line('${dash(u['user_name'])} · ${u['astrologer_name'] ?? '—'} (${u['code'] ?? ''}) · ${fmtDate(u['created_at'])}'),
                      Line('Price ${rs(u['order_amount'])} · discount ${rs(u['discount'])} · commission ${rs(u['commission'])}'),
                    ]),
                  ),
              ]),
            ]);
          },
        ),
      );
}
