import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shimmer/shimmer.dart';
import '../../blocs/home/home_cubit.dart';
import '../../blocs/home/home_state.dart';
import '../../l10n/app_strings.dart';
import '../../models/astrologer.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import 'main_screen.dart';
import '../marketplace/astrologer_profile_screen.dart';
import '../notifications/notifications_screen.dart';
import '../wallet/wallet_screen.dart';
import '../profile/profile_screen.dart';
import '../../widgets/coupon_widgets.dart';
import '../offers/coupons_screen.dart';
import '../booking/book_session_screen.dart';
import '../booking/my_bookings_screen.dart';
import '../pooja/pooja_screens.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Key _bannerKey = UniqueKey();

  /// All available coupons; "View all coupons" opens the coupons screen.
  Widget _couponBanner() => CouponBanner(
        key: _bannerKey,
        onViewAll: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CouponsScreen())),
      );

  Widget _buildQuickActions() {
    Widget item(IconData icon, String label, Color color, Widget screen) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => screen)),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              margin: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
              child: Column(children: [
                CircleAvatar(radius: 20, backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, color: color, size: 20)),
                const SizedBox(height: 8),
                Text(label, textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 20, 15, 0),
      child: Row(children: [
        item(Icons.event_available_rounded, 'Book a\nsession', context.clr.accent, const BookSessionScreen()),
        item(Icons.local_florist_rounded, 'Book a\npooja', context.clr.mystic, const PoojaListScreen()),
        item(Icons.calendar_month_rounded, 'My\nbookings', context.clr.video, const MyBookingsScreen()),
      ]),
    );
  }

  @override
  void initState() {
    super.initState();
    context.read<HomeCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final s = context.s;

    return Scaffold(
      body: BlocBuilder<HomeCubit, HomeState>(
        builder: (context, state) {
          return RefreshIndicator(
            onRefresh: () {
              setState(() => _bannerKey = UniqueKey()); // reload the coupon banner too
              return context.read<HomeCubit>().refresh();
            },
            color: context.clr.accent,
            backgroundColor: context.clr.card,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _buildHeader(user, s)),
                // Order: offers for you (all available coupons) → horoscope → online astrologers
                // → booking tiles → love/friendship/work + "Talk to an Astrologer".
                SliverToBoxAdapter(child: _couponBanner()),
                if (state is HomeLoading)
                  SliverToBoxAdapter(child: _buildShimmer())
                else if (state is HomeError) ...[
                  SliverToBoxAdapter(child: _buildError(s)),
                  SliverToBoxAdapter(child: _buildQuickActions()),
                ] else if (state is HomeLoaded) ...[
                  SliverToBoxAdapter(child: _buildHoroscopeCard(state, s)),
                  SliverToBoxAdapter(child: _buildOnlineAstrologers(state, s)),
                  SliverToBoxAdapter(child: _buildQuickActions()),
                  const SliverToBoxAdapter(child: SizedBox(height: 100)),
                ] else ...[
                  // HomeInitial — show nothing yet
                  SliverToBoxAdapter(child: _buildShimmer()),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildError(AppStrings s) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Column(
        children: [
          Icon(Icons.error_outline, color: context.clr.error, size: 48),
          const SizedBox(height: 12),
          Text('Could not load data', style: TextStyle(color: context.clr.txtPrimary, fontSize: 16)),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => context.read<HomeCubit>().refresh(),
            style: ElevatedButton.styleFrom(backgroundColor: context.clr.accent),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmer() {
    return Shimmer.fromColors(
      baseColor: context.clr.surface,
      highlightColor: context.clr.surfaceLight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Horoscope card
            Container(height: 110, decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(20))),
            const SizedBox(height: 24),
            // Section title
            Container(height: 16, width: 160, decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(6))),
            const SizedBox(height: 14),
            // Astrologer avatars row
            SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: 5,
                itemBuilder: (_, __) => Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Column(children: [
                    Container(width: 60, height: 60, decoration: BoxDecoration(color: context.clr.card, shape: BoxShape.circle)),
                    const SizedBox(height: 6),
                    Container(height: 10, width: 48, decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(4))),
                    const SizedBox(height: 4),
                    Container(height: 9, width: 36, decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(4))),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 20),
            // Score circles row
            Row(
                children: List.generate(
                    3,
                    (i) => Expanded(
                          child: Container(
                            margin: EdgeInsets.only(right: i < 2 ? 12 : 0),
                            height: 110,
                            decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16)),
                          ),
                        ))),
            const SizedBox(height: 20),
            // CTA button
            Container(height: 52, decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16))),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(User? user, AppStrings s) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 20, 0), // below the status bar / notch
      child: Row(children: [
        GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
          child: CircleAvatar(
            radius: 20,
            backgroundImage: user?.avatarUrl != null ? NetworkImage(user!.avatarUrl!) : null,
            backgroundColor: context.clr.accent.withValues(alpha: 0.2),
            child: user?.avatarUrl == null ? Text(user?.name.isNotEmpty == true ? user!.name[0].toUpperCase() : 'U', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.bold)) : null,
          ),
        ),
        const SizedBox(width: 12),
        // One line: greeting + first name, shrunk slightly if a long name still doesn't fit
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${user?.greeting ?? 'Hi'}, ${(user?.name ?? '').trim().split(RegExp(r'\s+')).first}',
              maxLines: 1,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: context.clr.txtPrimary),
            ),
          ),
        ),
        GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen())),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.border)),
            child: Row(children: [
              Icon(Icons.account_balance_wallet_outlined, color: context.clr.accentAlt, size: 14),
              const SizedBox(width: 4),
              Text(s.wallet, style: TextStyle(color: context.clr.accentAlt, fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          child: Stack(children: [
            Container(padding: const EdgeInsets.all(8), child: Icon(Icons.notifications_outlined, color: context.clr.txtPrimary)),
            Positioned(top: 6, right: 6, child: Container(width: 8, height: 8, decoration: BoxDecoration(color: context.clr.error, shape: BoxShape.circle))),
          ]),
        ),
      ]),
    );
  }

  /// Today's horoscope from KundliPro (by Moon sign when the profile has birth details).
  Widget _buildHoroscopeCard(HomeLoaded state, AppStrings s) {
    final h = state.horoscope;
    if (h == null) return const SizedBox.shrink();
    final lucky = [
      if (h.luckyColor != null) 'Lucky colour: ${h.luckyColor}',
      if (h.luckyNumber != null) 'Number: ${h.luckyNumber}',
      if (h.luckyTime != null) 'Time: ${h.luckyTime}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [context.clr.surface, context.clr.card]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.clr.accent.withValues(alpha: 0.3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('✨', style: TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${h.zodiacSign.isNotEmpty ? h.zodiacSign : ''} ${s.todaysHoroscope}', style: TextStyle(color: context.clr.accent, fontSize: 13, fontWeight: FontWeight.w600)),
                if (h.signBasis == 'moon') Text('Moon sign (Rashi) · Vedic', style: TextStyle(color: context.clr.txtMuted, fontSize: 10.5)),
              ]),
            ),
            if (h.overallScore != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: context.clr.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text('Today ${h.overallScore}/100', style: TextStyle(color: context.clr.accent, fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
          ]),
          const SizedBox(height: 10),
          Text(h.content, style: TextStyle(color: context.clr.txtSecondary, fontSize: 13, height: 1.5), maxLines: 4, overflow: TextOverflow.ellipsis),
          if (h.dos.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('✓ ${h.dos.first}', style: TextStyle(color: context.clr.success, fontSize: 12, fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
          if (lucky.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(lucky, style: TextStyle(color: context.clr.txtMuted, fontSize: 11)),
          ],
        ]),
      ),
    );
  }

  Widget _buildOnlineAstrologers(HomeLoaded state, AppStrings s) {
    final astrologers = state.onlineAstrologers;
    final isRefreshing = state.astrologersRefreshing;
    // Same card style as the horoscope / booking tiles: white, rounded, thin border
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.clr.border)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                // Flexible + ellipsis so large system text can't push the buttons off-screen
                Flexible(
                  child: Text(s.onlineAstrologers, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: context.clr.txtPrimary)),
                ),
                Row(children: [
                  GestureDetector(
                    onTap: () => context.read<HomeCubit>().refreshAstrologers(),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: context.clr.border)),
                      child: isRefreshing
                          ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: context.clr.accent))
                          : Icon(Icons.refresh, color: context.clr.accent, size: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => mainTabNotifier.value = 1,
                    child: Text(s.seeAll, style: TextStyle(color: context.clr.accent, fontSize: 14)),
                  ),
                ]),
              ]),
            ),
            if (astrologers.isEmpty && !isRefreshing)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(children: [
                  Icon(Icons.people_outline, color: context.clr.txtMuted, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.noAstrologersOnline, style: TextStyle(color: context.clr.txtPrimary, fontSize: 14, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 2),
                    Text('Check back later or browse all astrologers', style: TextStyle(color: context.clr.txtMuted, fontSize: 12)),
                  ])),
                  GestureDetector(
                    onTap: () => mainTabNotifier.value = 1,
                    child: Text('Browse', style: TextStyle(color: context.clr.accent, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ]),
              )
            else
              SizedBox(
                height: 124,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 4, 8),
                  itemCount: astrologers.length,
                  itemBuilder: (_, i) => _buildAstrologerMini(astrologers[i]),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _buildAstrologerMini(Astrologer astrologer) {
    final initials = astrologer.displayName.isNotEmpty ? astrologer.displayName[0] : '?';
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AstrologerProfileScreen(astrologer: astrologer))),
      child: Container(
        width: 90,
        margin: const EdgeInsets.only(right: 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          Stack(children: [
            CircleAvatar(
              radius: 30,
              backgroundImage: astrologer.avatarUrl != null ? NetworkImage(astrologer.avatarUrl!) : null,
              backgroundColor: context.clr.accent.withValues(alpha: 0.2),
              child: astrologer.avatarUrl == null ? Text(initials, style: TextStyle(color: context.clr.accent, fontSize: 20, fontWeight: FontWeight.bold)) : null,
            ),
            if (astrologer.isOnline)
              Positioned(
                  bottom: 2,
                  right: 2,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(color: context.clr.success, shape: BoxShape.circle, border: Border.all(color: context.clr.card, width: 2)),
                  )),
          ]),
          const SizedBox(height: 6),
          Text(astrologer.displayName.split(' ').first,
              textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtPrimary, fontSize: 12, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis, maxLines: 1),
          Text(astrologer.specializations.isNotEmpty ? astrologer.specializations[0] : '', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: 10)),
          Text('₹${astrologer.perMinuteRateChat.toInt()}/min', textAlign: TextAlign.center, style: TextStyle(color: context.clr.accent, fontSize: 11, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}
