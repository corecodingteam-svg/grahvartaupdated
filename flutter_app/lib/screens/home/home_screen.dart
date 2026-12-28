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
import 'package:flutter/rendering.dart';
import '../../widgets/home_sections.dart';
import '../tools/free_tools_section.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Key _bannerKey = UniqueKey();
  final _sessionsKey = GlobalKey<HomeRecentSessionsState>();
  final _storeKey = GlobalKey<HomeStoreCardState>();
  final _tutorialsKey = GlobalKey<HomeTutorialsCardState>();

  /// Chat / Call buttons: hidden while scrolling down the page, shown again when scrolling up.
  bool _fabsVisible = true;

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n.direction == ScrollDirection.reverse && _fabsVisible)
      setState(() => _fabsVisible = false);
    if (n.direction == ScrollDirection.forward && !_fabsVisible)
      setState(() => _fabsVisible = true);
    return false;
  }

  /// All available coupons; "View all coupons" opens the coupons screen.
  Widget _couponBanner() => CouponBanner(
        key: _bannerKey,
        onViewAll: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const CouponsScreen())),
      );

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
      floatingActionButton: _floatingButtons(),
      body: BlocBuilder<HomeCubit, HomeState>(
        builder: (context, state) {
          return NotificationListener<UserScrollNotification>(
              onNotification: _onScroll,
              child: RefreshIndicator(
                onRefresh: () {
                  setState(() =>
                      _bannerKey = UniqueKey()); // reload the coupon banner too
                  _sessionsKey.currentState?.reload();
                  _storeKey.currentState?.reload();
                  _tutorialsKey.currentState?.reload();
                  return context.read<HomeCubit>().refresh();
                },
                color: context.clr.accent,
                backgroundColor: context.clr.card,
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _buildHeader(user, s)),
                    // Order: coupons → quick icons → free tools → astrologers → your sessions → store → tutorials → privacy note
                    SliverToBoxAdapter(child: _couponBanner()),
                    const SliverToBoxAdapter(child: HomeQuickIcons()),
                    const SliverToBoxAdapter(child: HomeFreeTools()),
                    if (state is HomeLoading || state is HomeInitial)
                      SliverToBoxAdapter(child: _buildShimmer())
                    else if (state is HomeError)
                      SliverToBoxAdapter(child: _buildError(s))
                    else if (state is HomeLoaded)
                      SliverToBoxAdapter(
                          child: _buildOnlineAstrologers(state, s)),
                    SliverToBoxAdapter(
                        child: HomeRecentSessions(key: _sessionsKey)),
                    SliverToBoxAdapter(child: HomeStoreCard(key: _storeKey)),
                    SliverToBoxAdapter(
                        child: HomeTutorialsCard(key: _tutorialsKey)),
                    const SliverToBoxAdapter(child: HomeSecureNote()),
                    const SliverToBoxAdapter(child: SizedBox(height: 110)),
                  ],
                ),
              ));
        },
      ),
    );
  }

  Widget _floatingButtons() {
    Widget fab(String tag, IconData icon, String label, Color color) =>
        FloatingActionButton.extended(
          heroTag: tag,
          onPressed: () => mainTabNotifier.value = 1,
          backgroundColor: color,
          foregroundColor: Colors.white,
          icon: Icon(icon, size: 20),
          label:
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        );
    return AnimatedSlide(
      offset: _fabsVisible ? Offset.zero : const Offset(0, 2),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: AnimatedOpacity(
        opacity: _fabsVisible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: IgnorePointer(
          ignoring: !_fabsVisible,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            fab('home_chat_fab', Icons.chat_bubble_rounded, 'Chat',
                context.clr.accent),
            const SizedBox(width: 12),
            fab('home_call_fab', Icons.call_rounded, 'Call',
                context.clr.success),
          ]),
        ),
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
          Text('Could not load data',
              style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large)),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => context.read<HomeCubit>().refresh(),
            style:
                ElevatedButton.styleFrom(backgroundColor: context.clr.accent),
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
            Container(
                height: 110,
                decoration: BoxDecoration(
                    color: context.clr.card,
                    borderRadius: BorderRadius.circular(20))),
            const SizedBox(height: 24),
            // Section title
            Container(
                height: 16,
                width: 160,
                decoration: BoxDecoration(
                    color: context.clr.card,
                    borderRadius: BorderRadius.circular(6))),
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
                    Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                            color: context.clr.card, shape: BoxShape.circle)),
                    const SizedBox(height: 6),
                    Container(
                        height: 10,
                        width: 48,
                        decoration: BoxDecoration(
                            color: context.clr.card,
                            borderRadius: BorderRadius.circular(4))),
                    const SizedBox(height: 4),
                    Container(
                        height: 9,
                        width: 36,
                        decoration: BoxDecoration(
                            color: context.clr.card,
                            borderRadius: BorderRadius.circular(4))),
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
                            decoration: BoxDecoration(
                                color: context.clr.card,
                                borderRadius: BorderRadius.circular(16)),
                          ),
                        ))),
            const SizedBox(height: 20),
            // CTA button
            Container(
                height: 52,
                decoration: BoxDecoration(
                    color: context.clr.card,
                    borderRadius: BorderRadius.circular(16))),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(User? user, AppStrings s) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12,
          20, 0), // below the status bar / notch
      child: Row(children: [
        GestureDetector(
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const ProfileScreen())),
          child: CircleAvatar(
            radius: 20,
            backgroundImage:
                user?.avatarUrl != null ? NetworkImage(user!.avatarUrl!) : null,
            backgroundColor: context.clr.accent.withValues(alpha: 0.2),
            child: user?.avatarUrl == null
                ? Text(
                    user?.name.isNotEmpty == true
                        ? user!.name[0].toUpperCase()
                        : 'U',
                    style: TextStyle(
                        color: context.clr.accent, fontWeight: FontWeight.bold))
                : null,
          ),
        ),
        const SizedBox(width: 12),
        // One line: "Hi, <first name>", shrunk slightly if a long name still doesn't fit
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Hi, ${(user?.name ?? '').trim().split(RegExp(r'\s+')).first}',
              maxLines: 1,
              style: TextStyle(
                  fontSize: AppFontSize.subsection,
                  fontWeight: FontWeight.bold,
                  color: context.clr.txtPrimary),
            ),
          ),
        ),
        GestureDetector(
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const WalletScreen())),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
                color: context.clr.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: context.clr.border)),
            child: Row(children: [
              Icon(Icons.account_balance_wallet_outlined,
                  color: context.clr.accentAlt, size: 14),
              const SizedBox(width: 4),
              Text(s.wallet,
                  style: TextStyle(
                      color: context.clr.accentAlt,
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen())),
          child: Stack(children: [
            Container(
                padding: const EdgeInsets.all(8),
                child: Icon(Icons.notifications_outlined,
                    color: context.clr.txtPrimary)),
            Positioned(
                top: 6,
                right: 6,
                child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                        color: context.clr.error, shape: BoxShape.circle))),
          ]),
        ),
      ]),
    );
  }

  Widget _buildOnlineAstrologers(HomeLoaded state, AppStrings s) {
    final astrologers = state.onlineAstrologers;
    final isRefreshing = state.astrologersRefreshing;
    // Same card style as the horoscope / booking tiles: white, rounded, thin border
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        decoration: BoxDecoration(
            color: context.clr.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.clr.border)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Flexible + ellipsis so large system text can't push the buttons off-screen
                    Flexible(
                      child: Text(s.onlineAstrologers,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: AppFontSize.subsection,
                              fontWeight: FontWeight.w600,
                              color: context.clr.txtPrimary)),
                    ),
                    Row(children: [
                      GestureDetector(
                        onTap: () =>
                            context.read<HomeCubit>().refreshAstrologers(),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                              color: context.clr.card,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: context.clr.border)),
                          child: isRefreshing
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: context.clr.accent))
                              : Icon(Icons.refresh,
                                  color: context.clr.accent, size: 16),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => mainTabNotifier.value = 1,
                        child: Text(s.seeAll,
                            style: TextStyle(
                                color: context.clr.accent, fontSize: AppFontSize.body)),
                      ),
                    ]),
                  ]),
            ),
            if (astrologers.isEmpty && !isRefreshing)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(children: [
                  Icon(Icons.people_outline,
                      color: context.clr.txtMuted, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(s.noAstrologersOnline,
                            style: TextStyle(
                                color: context.clr.txtPrimary,
                                fontSize: AppFontSize.body,
                                fontWeight: FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text('Check back later or browse all astrologers',
                            style: TextStyle(
                                color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                      ])),
                  GestureDetector(
                    onTap: () => mainTabNotifier.value = 1,
                    child: Text('Browse',
                        style: TextStyle(
                            color: context.clr.accent,
                            fontSize: AppFontSize.secondary,
                            fontWeight: FontWeight.w600)),
                  ),
                ]),
              )
            else
              SizedBox(
                // avatar + gap + bottom padding, plus three text lines (name, speciality, rate) that grow with the text size
                height: 60 + 6 + 8 + 4 + MediaQuery.textScalerOf(context).scale(AppFontSize.caption + AppFontSize.micro * 2) * 1.5,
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
    final initials =
        astrologer.displayName.isNotEmpty ? astrologer.displayName[0] : '?';
    return GestureDetector(
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => AstrologerProfileScreen(astrologer: astrologer))),
      child: Container(
        width: 90,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(children: [
                CircleAvatar(
                  radius: 30,
                  backgroundImage: astrologer.avatarUrl != null
                      ? NetworkImage(astrologer.avatarUrl!)
                      : null,
                  backgroundColor: context.clr.accent.withValues(alpha: 0.2),
                  child: astrologer.avatarUrl == null
                      ? Text(initials,
                          style: TextStyle(
                              color: context.clr.accent,
                              fontSize: AppFontSize.section,
                              fontWeight: FontWeight.bold))
                      : null,
                ),
                if (astrologer.isOnline)
                  Positioned(
                      bottom: 2,
                      right: 2,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                            color: context.clr.success,
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: context.clr.card, width: 2)),
                      )),
              ]),
              const SizedBox(height: 6),
              Text(astrologer.displayName.split(' ').first,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: context.clr.txtPrimary,
                      fontSize: AppFontSize.caption,
                      fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1),
              Text(
                  astrologer.specializations.isNotEmpty
                      ? astrologer.specializations[0]
                      : '',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
              Text('₹${astrologer.perMinuteRateChat.toInt()}/min',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: context.clr.accent,
                      fontSize: AppFontSize.micro,
                      fontWeight: FontWeight.w600)),
            ]),
      ),
    );
  }
}
