import 'package:flutter/material.dart';
import '../horoscope/my_horoscope_screen.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../profile/edit_profile_screen.dart';
import 'free_kundli_screen.dart';
import 'kundli_matching_screen.dart';
import 'compatibility_screen.dart';
import '../../widgets/guided_tour.dart';
import '../home/main_screen.dart';

class KundliScreen extends StatefulWidget {
  const KundliScreen({super.key});

  @override
  State<KundliScreen> createState() => _KundliScreenState();
}

class _KundliScreenState extends State<KundliScreen> {
  final _signKey = GlobalKey();
  final _freeKey = GlobalKey();
  final _matchKey = GlobalKey();
  final _compatKey = GlobalKey();

  List<TourStep> get _tour => [
        TourStep(target: _signKey, title: 'Your signs', body: 'Your Lagna (ascendant), Moon sign and Nakshatra, worked out from the birth details in your profile.'),
        TourStep(target: _freeKey, title: 'Free Kundli', body: 'Make a full birth chart for yourself or anyone: planets, houses, divisional charts, dasha, doshas and remedies.'),
        TourStep(target: _matchKey, title: 'Kundli Matching', body: 'Match two kundlis for marriage with the Ashtakoot (36 guna) method.'),
        TourStep(target: _compatKey, title: 'Compatibility', body: 'A quick zodiac check for love, friendship and work.'),
      ];

  // The tab is built at app start (kept alive in the tab stack); start the tour the first time it is opened.
  void _onTab() {
    if (mainTabNotifier.value == 4 && mounted) GuidedTour.showOnce(context, 'kundli_tab', _tour);
  }

  @override
  void initState() {
    super.initState();
    mainTabNotifier.addListener(_onTab);
    _onTab();
  }

  @override
  void dispose() {
    mainTabNotifier.removeListener(_onTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text('Kundli & Astrology', style: TextStyle(color: context.clr.onAppBar, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Show me around',
            icon: Icon(Icons.help_outline_rounded, color: context.clr.onAppBar),
            onPressed: () => GuidedTour.replay(context, _tour),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Your signs from KundliPro (Lagna, Moon sign, Nakshatra), from the profile's birth details
          _ProfileSignCard(key: _signKey),
          const SizedBox(height: 20),

          Text('Kundli Services', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600, letterSpacing: 1)),
          const SizedBox(height: 12),

          _ServiceCard(
            key: _freeKey,
            icon: '🔮',
            title: 'Free Kundli',
            subtitle: 'Get your detailed birth chart with planet positions, houses, and nakshatra',
            color: context.clr.accent,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FreeKundliScreen())),
          ),
          const SizedBox(height: 12),
          _ServiceCard(
            key: _matchKey,
            icon: '💑',
            title: 'Kundli Matching',
            subtitle: 'Match kundlis for marriage compatibility using Ashtakoot method',
            color: context.clr.accentAlt,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const KundliMatchingScreen())),
          ),
          const SizedBox(height: 12),
          _ServiceCard(
            key: _compatKey,
            icon: '❤️',
            title: 'Compatibility',
            subtitle: 'Check zodiac compatibility for love, friendship and work relationships',
            color: context.clr.love,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CompatibilityScreen())),
          ),

          const SizedBox(height: 24),
          Text('Quick Reference', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600, letterSpacing: 1)),
          const SizedBox(height: 12),
          _buildZodiacGrid(context),
        ]),
      ),
    );
  }

  Widget _buildZodiacGrid(BuildContext context) {
    final signs = [
      {'sign': 'Aries', 'symbol': '♈', 'dates': 'Mar 21–Apr 19'},
      {'sign': 'Taurus', 'symbol': '♉', 'dates': 'Apr 20–May 20'},
      {'sign': 'Gemini', 'symbol': '♊', 'dates': 'May 21–Jun 20'},
      {'sign': 'Cancer', 'symbol': '♋', 'dates': 'Jun 21–Jul 22'},
      {'sign': 'Leo', 'symbol': '♌', 'dates': 'Jul 23–Aug 22'},
      {'sign': 'Virgo', 'symbol': '♍', 'dates': 'Aug 23–Sep 22'},
      {'sign': 'Libra', 'symbol': '♎', 'dates': 'Sep 23–Oct 22'},
      {'sign': 'Scorpio', 'symbol': '♏', 'dates': 'Oct 23–Nov 21'},
      {'sign': 'Sagittarius', 'symbol': '♐', 'dates': 'Nov 22–Dec 21'},
      {'sign': 'Capricorn', 'symbol': '♑', 'dates': 'Dec 22–Jan 19'},
      {'sign': 'Aquarius', 'symbol': '♒', 'dates': 'Jan 20–Feb 18'},
      {'sign': 'Pisces', 'symbol': '♓', 'dates': 'Feb 19–Mar 20'},
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: 1.1, crossAxisSpacing: 10, mainAxisSpacing: 10),
      itemCount: signs.length,
      itemBuilder: (_, i) {
        final s = signs[i];
        // Tap a sign: its daily / weekly / monthly horoscope
        return Material(
          color: context.clr.card,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MyHoroscopeScreen(sign: s['sign']!))),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
              // Fixed-size grid cell: scale the content down rather than overflow at large text sizes
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(s['symbol']!, style: const TextStyle(fontSize: 24)),
                  const SizedBox(height: 4),
                  Text(s['sign']!, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
                  Text(s['dates']!, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro), textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final String icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ServiceCard({super.key, required this.icon, required this.title, required this.subtitle, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(14)),
            child: Center(child: Text(icon, style: const TextStyle(fontSize: 26))),
          ),
          const SizedBox(width: 14),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
          ])),
          Icon(Icons.arrow_forward_ios, color: color, size: 16),
        ]),
      ),
    );
  }
}

/// Lagna, Moon sign (Rashi), Nakshatra and Vedic Sun sign from KundliPro for the signed-in
/// user's profile birth details. Without a birth date and place it shows the Sun sign from the
/// profile and asks the user to add the details.
class _ProfileSignCard extends StatefulWidget {
  const _ProfileSignCard({super.key});

  @override
  State<_ProfileSignCard> createState() => _ProfileSignCardState();
}

class _ProfileSignCardState extends State<_ProfileSignCard> {
  Map<String, dynamic>? _basics;
  String? _forKey; // which profile details _basics belongs to
  bool _loading = false;

  Future<void> _load(String key, Map<String, dynamic> intake) async {
    _forKey = key;
    setState(() => _loading = true);
    try {
      final d = await ApiService.getKundliForDetails(intake);
      final b = (d['summary'] as Map?)?['basics'];
      if (mounted && _forKey == key) setState(() => _basics = b is Map ? Map<String, dynamic>.from(b) : null);
    } catch (_) {
      if (mounted && _forKey == key) setState(() => _basics = null);
    } finally {
      if (mounted && _forKey == key) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = context.watch<AuthProvider>().user;
    final dob = (u?.dateOfBirth ?? '').length >= 10 ? u!.dateOfBirth!.substring(0, 10) : null;
    final place = (u?.birthPlace ?? '').trim();
    final tob = RegExp(r'^\d{2}:\d{2}').hasMatch(u?.timeOfBirth ?? '') ? u!.timeOfBirth!.substring(0, 5) : null;
    final hasDetails = dob != null && place.isNotEmpty;
    if (hasDetails) {
      final key = '$dob|$tob|$place';
      if (_forKey != key) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _forKey != key) _load(key, {'name': u?.name ?? 'Me', 'dob': dob, 'tob': tob, 'place': place});
        });
      }
    }

    final b = hasDetails ? _basics : null;
    Widget cell(String label, String? value) => Expanded(
          child: Column(children: [
            Text(label, textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
            const SizedBox(height: 3),
            Text(value ?? '—', textAlign: TextAlign.center, maxLines: 2, style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
          ]),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [context.clr.surface, context.clr.surfaceLight]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.clr.accent.withValues(alpha: 0.3)),
      ),
      child: b != null
          ? Column(children: [
              Row(children: [
                const Text('🪐', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 8),
                Expanded(child: Text('Your Vedic signs', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700))),
                if (_loading) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                cell('Lagna (Ascendant)', b['birth_time_known'] == false ? 'Needs birth time' : b['lagna'] as String?),
                cell('Moon sign (Rashi)', b['moon_sign'] as String?),
                cell('Sun sign', b['sun_sign'] as String?),
              ]),
              const SizedBox(height: 12),
              Text('Nakshatra: ${b['nakshatra'] ?? '—'}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('Born in $place', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
            ])
          : Row(children: [
              const Text('☀️', style: TextStyle(fontSize: 32)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u?.sunSign != null ? 'Your Sun Sign' : 'Your Vedic signs', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                  if (u?.sunSign != null) Text(u!.sunSign!, style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.section, fontWeight: FontWeight.bold)),
                  if (hasDetails && _loading)
                    Text('Reading your chart…', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption))
                  else if (!hasDetails)
                    GestureDetector(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EditProfileScreen())),
                      child: Text('Add your birth date, time and place in your profile to see your Lagna, Moon sign and Nakshatra ›',
                          style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
                    )
                  else if (place.isNotEmpty)
                    Text('Born in $place', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption)),
                ]),
              ),
            ]),
    );
  }
}
