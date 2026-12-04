import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'app_shimmer.dart';

/// Refer & Earn: the user's invite code, share to any app (WhatsApp, SMS, email, …), invite link, earnings and rules.
/// The reward (percent of the friend's first recharge, minimum and cap) is set in the admin panel.
class ReferEarnView extends StatefulWidget {
  const ReferEarnView({super.key});

  @override
  State<ReferEarnView> createState() => _ReferEarnViewState();
}

class _ReferEarnViewState extends State<ReferEarnView> with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ApiService.myReferral();
      if (mounted) setState(() { _data = d; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what copied'), duration: const Duration(seconds: 2)));
  }

  Future<void> _whatsApp(String text) async {
    final wa = Uri.parse('whatsapp://send?text=${Uri.encodeComponent(text)}');
    if (await canLaunchUrl(wa) && await launchUrl(wa)) return;
    final web = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    if (await launchUrl(web, mode: LaunchMode.externalApplication)) return;
    await _shareSheet(text);
  }

  Future<void> _shareSheet(String text) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
    await SharePlus.instance.share(ShareParams(text: text, subject: 'Join me on GrahVarta', sharePositionOrigin: origin));
  }

  /// Opens an sms:/mailto: link; falls back to the share sheet when no app handles it.
  Future<void> _launchOr(String url, String text) async {
    try {
      if (await launchUrl(Uri.parse(url))) return;
    } catch (_) {}
    await _shareSheet(text);
  }

  Widget _quick(IconData icon, String label, Color color, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(radius: 20, backgroundColor: color.withValues(alpha: 0.14), child: Icon(icon, color: color, size: 20)),
            const SizedBox(height: 5),
            Text(label, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.micro)),
          ]),
        ),
      );

  String _rupees(num v) => '₹${v % 1 == 0 ? v.toInt() : v.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_data == null) {
      return _error != null
          ? Center(child: TextButton(onPressed: _load, child: Text('$_error\nTap to retry', textAlign: TextAlign.center)))
          : const ShimmerSkeleton.list();
    }
    final d = _data!;
    final s = Map<String, dynamic>.from(d['settings'] as Map);
    final stats = Map<String, dynamic>.from(d['stats'] as Map);
    final code = d['code'].toString();
    final link = d['link'].toString();
    final shareText = d['share_text'].toString();
    final percent = (s['percent'] as num?) ?? 0;
    final maxReward = (s['max_reward'] as num?) ?? 0;
    final rewards = (d['rewards'] as List?) ?? const [];
    final enabled = s['enabled'] == true;

    final accent = context.clr.mystic;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [accent, Color.lerp(accent, Colors.black, 0.35)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle),
              child: const Icon(Icons.group_add_rounded, color: Colors.white, size: 32),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(enabled ? 'Earn $percent% when friends join' : 'Invite your friends',
                    style: const TextStyle(color: Colors.white, fontSize: AppFontSize.subsection, fontWeight: FontWeight.w700, height: 1.25)),
                const SizedBox(height: 6),
                Text(
                  enabled
                      ? 'Get $percent% of your friend\'s first recharge${maxReward > 0 ? ' (up to ${_rupees(maxReward)})' : ''} in your wallet.'
                      : 'Rewards are paused right now, but your friends can still join with your code.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: AppFontSize.secondary, height: 1.4),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 16),

        // Code card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: context.clr.border)),
          child: Column(children: [
            Text('Your invite code', style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                child: SelectableText(code,
                    style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.price, fontWeight: FontWeight.w700, letterSpacing: 2)),
              ),
              const SizedBox(width: 14),
              OutlinedButton.icon(
                onPressed: () => _copy(code, 'Invite code'),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy'),
              ),
            ]),
            const SizedBox(height: 14),
            // Main action: the system share sheet (WhatsApp, SMS, Telegram, Instagram, email, …)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => _shareSheet(shareText),
                icon: const Icon(Icons.share_rounded),
                label: Text(enabled ? 'Invite friends & earn $percent%' : 'Invite friends', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 14),
            // Quick shortcuts
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _quick(Icons.chat_rounded, 'WhatsApp', const Color(0xFF25D366), () => _whatsApp(shareText)),
              _quick(Icons.sms_rounded, 'SMS', context.clr.video, () => _launchOr('sms:?body=${Uri.encodeComponent(shareText)}', shareText)),
              _quick(Icons.email_rounded, 'Email', context.clr.error,
                  () => _launchOr('mailto:?subject=${Uri.encodeComponent('Join me on GrahVarta')}&body=${Uri.encodeComponent(shareText)}', shareText)),
              _quick(Icons.link_rounded, 'Copy link', context.clr.txtSecondary, () => _copy(link, 'Invite link')),
              _quick(Icons.more_horiz_rounded, 'More', accent, () => _shareSheet(shareText)),
            ]),
          ]),
        ),
        const SizedBox(height: 12),

        // Invite link
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Copy & share your invite link', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600, fontSize: AppFontSize.secondary)),
                const SizedBox(height: 4),
                Text(link, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.caption)),
              ]),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => _copy(link, 'Invite link'), child: const Text('Copy')),
          ]),
        ),
        const SizedBox(height: 16),

        // Stats
        Row(children: [
          for (final st in [
            ['Friends joined', '${stats['invited'] ?? 0}'],
            ['Rewards', '${stats['rewarded'] ?? 0}'],
            ['Earned', _rupees((stats['earned'] as num?) ?? 0)],
          ]) ...[
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
                child: Column(children: [
                  Text(st[1], style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(st[0], style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                ]),
              ),
            ),
            if (st[0] != 'Earned') const SizedBox(width: 10),
          ],
        ]),

        // Rules
        const SizedBox(height: 20),
        Text('Rules', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final r in (d['rules'] as List? ?? const []))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('•  ', style: TextStyle(color: context.clr.txtMuted)),
              Expanded(child: Text(r.toString(), style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4))),
            ]),
          ),

        if (rewards.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Your rewards', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final r in rewards)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: CircleAvatar(backgroundColor: context.clr.success.withValues(alpha: 0.15), child: Icon(Icons.card_giftcard_rounded, color: context.clr.success, size: 18)),
              title: Text('${r['friend']} recharged', style: TextStyle(color: context.clr.txtPrimary)),
              subtitle: Text(_date(r['created_at']?.toString()), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
              trailing: Text('+${_rupees((r['amount'] as num?) ?? 0)}', style: TextStyle(color: context.clr.success, fontWeight: FontWeight.w700)),
            ),
        ],
      ]),
    );
  }

  String _date(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }
}
