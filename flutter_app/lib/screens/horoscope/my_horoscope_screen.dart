import 'package:flutter/material.dart';
import '../../models/user.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shimmer.dart';

/// Daily, weekly and monthly horoscope. Without [sign]: the signed-in user's own
/// (Moon sign when birth details are saved). With [sign] (e.g. 'Leo'): that sign's.
class MyHoroscopeScreen extends StatelessWidget {
  final String? sign;
  const MyHoroscopeScreen({super.key, this.sign});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(sign == null ? 'My Horoscope' : '$sign Horoscope'),
          bottom: TabBar(
            labelColor: context.clr.accent,
            unselectedLabelColor: context.clr.txtMuted,
            indicatorColor: context.clr.accent,
            tabs: const [Tab(text: 'Today'), Tab(text: 'This week'), Tab(text: 'This month')],
          ),
        ),
        body: TabBarView(children: [
          _HoroscopePeriod(period: 'daily', sign: sign),
          _HoroscopePeriod(period: 'weekly', sign: sign),
          _HoroscopePeriod(period: 'monthly', sign: sign),
        ]),
      ),
    );
  }
}

class _HoroscopePeriod extends StatefulWidget {
  final String period;
  final String? sign;
  const _HoroscopePeriod({required this.period, this.sign});

  @override
  State<_HoroscopePeriod> createState() => _HoroscopePeriodState();
}

class _HoroscopePeriodState extends State<_HoroscopePeriod> with AutomaticKeepAliveClientMixin {
  late Future<Horoscope> _future = _load();

  Future<Horoscope> _load() => widget.sign == null
      ? ApiService.getMyHoroscope(period: widget.period)
      : ApiService.getHoroscope(widget.sign!, widget.period);

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<Horoscope>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const ShimmerSkeleton.list();
        if (snap.hasError || snap.data == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.cloud_off_rounded, color: context.clr.txtMuted, size: 44),
                const SizedBox(height: 12),
                Text(widget.sign == null ? 'Could not load your horoscope' : 'Could not load the horoscope', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => setState(() => _future = _load()),
                  child: const Text('Retry'),
                ),
              ]),
            ),
          );
        }
        final h = snap.data!;
        Widget score(String label, int v, Color c) => Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
                child: Column(children: [
                  Text('$v%', style: TextStyle(color: c, fontSize: AppFontSize.section, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(label, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                ]),
              ),
            );
        return RefreshIndicator(
          onRefresh: () async {
            setState(() => _future = _load());
            await _future.catchError((_) => h);
          },
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              const Text('✨', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(h.zodiacSign.isEmpty ? 'Your horoscope' : h.zodiacSign, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.section, fontWeight: FontWeight.w700)),
                  Text(h.signBasis == 'moon' ? 'Moon sign (Rashi) · Vedic' : h.signBasis == 'sign' ? 'Rashi · Vedic' : 'Sun sign', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                ]),
              ),
              if (h.overallScore != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: context.clr.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                  child: Text('${h.overallScore}/100', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w700)),
                ),
            ]),
            const SizedBox(height: 18),
            Text(h.content, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.medium, height: 1.6)),
            const SizedBox(height: 20),
            Row(children: [
              score('Love', h.loveScore, context.clr.error),
              const SizedBox(width: 10),
              score('Friendship', h.friendshipScore, context.clr.mystic),
              const SizedBox(width: 10),
              score('Work', h.workScore, context.clr.accent),
            ]),
            if (h.dos.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Do today', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final d in h.dos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.check_circle_rounded, color: context.clr.success, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(d, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.body))),
                  ]),
                ),
            ],
            if (h.luckyColor != null || h.luckyNumber != null || h.luckyTime != null) ...[
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (h.luckyColor != null) Chip(label: Text('Lucky colour: ${h.luckyColor}')),
                if (h.luckyNumber != null) Chip(label: Text('Lucky number: ${h.luckyNumber}')),
                if (h.luckyTime != null) Chip(label: Text('Lucky time: ${h.luckyTime}')),
              ]),
            ],
          ]),
        );
      },
    );
  }
}
