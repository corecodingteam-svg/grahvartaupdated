import 'package:flutter/material.dart';
import '../core/session.dart';
import '../core/ui.dart';
import 'bookings.dart';
import 'content.dart';
import 'dashboard.dart';
import 'money.dart';
import 'people.dart';
import 'safety.dart';

/// A section of the app; [permission] null = superadmin only (same keys as the portal's sidebar).
class MenuItem {
  final IconData icon;
  final String label;
  final String? permission;
  final Widget Function() screen;
  const MenuItem(this.icon, this.label, this.permission, this.screen);
}

final menuGroups = <(String, List<MenuItem>)>[
  ('People', [
    MenuItem(Icons.inbox_outlined, 'Agent Messages', 'hirings', () => const AgentMessagesScreen()),
    MenuItem(Icons.star_outline_rounded, 'Astrologers', 'astrologers', () => const AstrologersScreen()),
    MenuItem(Icons.how_to_reg_outlined, 'Hirings', 'hirings', () => const HiringsScreen()),
    MenuItem(Icons.people_outline, 'Users', 'users', () => const UsersScreen()),
  ]),
  ('Bookings', [
    MenuItem(Icons.event_note_outlined, 'Advance Sessions', 'scheduled_sessions', () => const ScheduledSessionsScreen()),
    MenuItem(Icons.local_florist_outlined, 'Pooja', 'poojas', () => const PoojasScreen()),
  ]),
  ('Money & Offers', [
    MenuItem(Icons.confirmation_number_outlined, 'Astrologer Coupon Codes', 'coupons', () => const AstrologerCouponsScreen()),
    MenuItem(Icons.local_offer_outlined, 'Coupons & Offers', 'coupons', () => const CouponsScreen()),
    MenuItem(Icons.card_giftcard_outlined, 'Recharge Offers', 'recharge_offers', () => const RechargeOffersScreen()),
    MenuItem(Icons.share_outlined, 'Refer & Earn', 'coupons', () => const ReferralsScreen()),
    MenuItem(Icons.account_balance_wallet_outlined, 'Transactions', 'transactions', () => const TransactionsScreen()),
    MenuItem(Icons.south_west_rounded, 'Withdrawals', 'withdrawals', () => const WithdrawalsScreen()),
  ]),
  ('Content & App', [
    MenuItem(Icons.smartphone_outlined, 'App Onboarding', 'onboarding', () => const OnboardingScreen()),
    MenuItem(Icons.forum_outlined, 'Community', 'community', () => const CommunityScreen()),
    MenuItem(Icons.notifications_none_rounded, 'Notifications', 'notifications', () => const NotificationsScreen()),
    MenuItem(Icons.description_outlined, 'Reports', 'reports', () => const ReportsScreen()),
    MenuItem(Icons.play_circle_outline, 'Tutorial Videos', 'tutorials', () => const TutorialsScreen()),
  ]),
  ('Safety & Admin', [
    MenuItem(Icons.receipt_long_outlined, 'Audit Log', null, () => const AuditLogsScreen()),
    MenuItem(Icons.gpp_maybe_outlined, 'Rule Violators', 'moderation', () => const ViolatorsScreen()),
    MenuItem(Icons.admin_panel_settings_outlined, 'Sub-admins', null, () => const SubadminsScreen()),
  ]),
];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Session.instance;
    final groups = [
      for (final g in menuGroups)
        if (g.$2.any((i) => s.can(i.permission))) (g.$1, g.$2.where((i) => s.can(i.permission)).toList()),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(children: [
          Image.asset('assets/logo.png', width: 30, height: 30),
          const SizedBox(width: 10),
          const Flexible(child: Text('GrahVarta Admin', overflow: TextOverflow.ellipsis)),
        ]),
        actions: [
          PopupMenuButton<String>(
            icon: CircleAvatar(
              radius: 15,
              backgroundColor: C.orange.withValues(alpha: 0.2),
              child: Text(s.name.isEmpty ? 'A' : s.name[0].toUpperCase(), style: const TextStyle(color: C.orange, fontWeight: FontWeight.w700)),
            ),
            color: C.card,
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: const TextStyle(color: C.text, fontWeight: FontWeight.w700)),
                  Text('${s.admin?['email'] ?? ''}', style: const TextStyle(color: C.muted, fontSize: 12)),
                  const SizedBox(height: 4),
                  Pill(s.isSuper ? 'Super admin' : 'Sub-admin', tone: s.isSuper ? Tone.orange : Tone.info),
                ]),
              ),
              const PopupMenuItem(value: 'out', child: Row(children: [Icon(Icons.logout, size: 18), SizedBox(width: 10), Text('Log out')])),
            ],
            onSelected: (v) async {
              if (v == 'out' && await confirm(context, 'Log out?', ok: 'Log out')) Session.instance.signOut();
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        if (s.can('dashboard')) ...[const DashboardSummary(), const SizedBox(height: 18)],
        for (final g in groups) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
            child: Text(g.$1.toUpperCase(), style: const TextStyle(color: C.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
          ),
          Material(
            color: C.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.border)),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, item) in (g.$2..sort((a, b) => a.label.compareTo(b.label))).indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 52),
                ListTile(
                  leading: Icon(item.icon, color: C.orange, size: 22),
                  title: Text(item.label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                  trailing: const Icon(Icons.chevron_right, color: C.muted),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => item.screen())),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 18),
        ],
        if (groups.isEmpty && !s.can('dashboard')) const EmptyState('Your account has no sections yet. Ask a super admin to give you access.'),
      ]),
    );
  }
}
