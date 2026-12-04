import 'package:flutter/material.dart';
import 'package:percent_indicator/percent_indicator.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/birth_details_form.dart';

/// Kundli Matching from KundliPro: Ashtakoota Guna Milan (36 points), the eight kootas with
/// explanations, the verdict and the Manglik check for both — from the boy's and girl's
/// birth details (place picked from the list, so the charts are exact).
class KundliMatchingScreen extends StatefulWidget {
  const KundliMatchingScreen({super.key});

  @override
  State<KundliMatchingScreen> createState() => _KundliMatchingScreenState();
}

class _KundliMatchingScreenState extends State<KundliMatchingScreen> {
  final _boy = BirthDetailsController();
  final _girl = BirthDetailsController();
  bool _busy = false;
  Map<String, dynamic>? _result;

  Future<void> _match() async {
    final e1 = _boy.validate();
    final e2 = _girl.validate();
    if (e1 != null || e2 != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e1 != null ? "Boy's details: $e1" : "Girl's details: $e2")));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final r = await ApiService.getKundliMatching(_boy.toJson(), _girl.toJson());
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back from the result goes back to the form first
      canPop: _result == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _result = null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Kundli Matching'),
          leading: _result == null ? null : IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _result = null)),
        ),
        body: _result == null ? _form() : _resultView(_result!),
      ),
    );
  }

  Widget _form() => ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: context.clr.accent.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
          child: Text('Ashtakoota Guna Milan: compatibility out of 36 points across eight kootas, with a Manglik check for both.',
              style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4)),
        ),
        const SizedBox(height: 20),
        _section(BirthDetailsForm(controller: _boy, title: "Boy's details")),
        const SizedBox(height: 16),
        _section(BirthDetailsForm(controller: _girl, title: "Girl's details")),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: _busy ? null : _match,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.favorite_rounded),
          label: Text(_busy ? 'Matching…' : 'Match Kundli'),
        ),
      ]);

  Widget _section(Widget child) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.clr.border)),
        child: child,
      );

  Widget _resultView(Map<String, dynamic> r) {
    final total = (r['total'] as num?)?.toDouble() ?? 0;
    final max = (r['max_total'] as num?)?.toDouble() ?? 36;
    final kootas = (r['kootas'] as List? ?? []).cast<Map>();
    final manglik = Map<String, dynamic>.from(r['manglik'] as Map? ?? {});
    final pct = max == 0 ? 0.0 : (total / max).clamp(0.0, 1.0);
    final color = total >= 25 ? context.clr.success : total >= 18 ? context.clr.accent : context.clr.error;
    String fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
      _section(Column(children: [
        Text('${r['boy']?['name'] ?? 'Boy'}  ♥  ${r['girl']?['name'] ?? 'Girl'}',
            textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        CircularPercentIndicator(
          radius: 62,
          lineWidth: 10,
          percent: pct,
          progressColor: color,
          backgroundColor: color.withValues(alpha: 0.15),
          circularStrokeCap: CircularStrokeCap.round,
          center: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(fmt(total), style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.price, fontWeight: FontWeight.w700)),
            Text('of ${fmt(max)} gunas', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
          ]),
        ),
        const SizedBox(height: 14),
        Text('${r['verdict'] ?? ''}', textAlign: TextAlign.center, style: TextStyle(color: color, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
        for (final f in (r['flags'] as List? ?? []))
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('$f', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption))),
      ])),
      const SizedBox(height: 16),
      Text('Guna Milan (Ashtakoota)', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      _section(Column(children: [
        for (var i = 0; i < kootas.length; i++) ...[
          if (i > 0) Divider(height: 22, color: context.clr.border),
          _kootaRow(Map<String, dynamic>.from(kootas[i]), fmt),
        ],
      ])),
      const SizedBox(height: 16),
      Text('Manglik check', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      _section(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _manglikRow("${r['boy']?['name'] ?? 'Boy'} (boy)", manglik['boy']),
        Divider(height: 22, color: context.clr.border),
        _manglikRow("${r['girl']?['name'] ?? 'Girl'} (girl)", manglik['girl']),
        if (manglik['both'] != null) ...[
          const SizedBox(height: 10),
          Text('${manglik['both']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption)),
        ],
      ])),
      if (r['disclaimer'] != null) ...[
        const SizedBox(height: 14),
        Text('${r['disclaimer']}', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
      ],
      const SizedBox(height: 16),
      OutlinedButton.icon(onPressed: () => setState(() => _result = null), icon: const Icon(Icons.edit_outlined), label: const Text('Change details')),
    ]);
  }

  Widget _kootaRow(Map<String, dynamic> k, String Function(num) fmt) {
    final pts = (k['points'] as num?) ?? 0;
    final max = (k['max_points'] as num?) ?? 1;
    final frac = max == 0 ? 0.0 : (pts / max).toDouble().clamp(0.0, 1.0);
    final color = frac >= 0.75 ? context.clr.success : frac >= 0.4 ? context.clr.accent : context.clr.error;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('${k['name']}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700))),
        Text('${fmt(pts)} / ${fmt(max)}', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(value: frac, minHeight: 6, color: color, backgroundColor: color.withValues(alpha: 0.15)),
      ),
      if ((k['explanation'] as String?)?.isNotEmpty == true) ...[
        const SizedBox(height: 6),
        Text('${k['explanation']}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption, height: 1.35)),
      ],
      for (final c in (k['cancellations'] as List? ?? []))
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $c', style: TextStyle(color: context.clr.success, fontSize: AppFontSize.caption))),
    ]);
  }

  Widget _manglikRow(String who, dynamic m) {
    if (m is! Map) return const SizedBox.shrink();
    final manglik = m['manglik'] == true;
    final present = m['present'] == true;
    final label = manglik ? 'Manglik' : present ? 'Balanced' : 'Not Manglik';
    final color = manglik ? context.clr.error : present ? context.clr.accent : context.clr.success;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(who, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
          child: Text(label, style: TextStyle(color: color, fontSize: AppFontSize.caption, fontWeight: FontWeight.w700)),
        ),
      ]),
      const SizedBox(height: 6),
      Text('${m['status'] ?? ''}', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption, height: 1.35)),
      for (final c in (m['cancellations'] as List? ?? []))
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $c', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption))),
    ]);
  }
}
