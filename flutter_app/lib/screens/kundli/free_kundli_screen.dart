import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/birth_details_form.dart';
import 'kundli_view_screen.dart';
import '../../widgets/app_shimmer.dart';

/// Free Kundli: enter (or confirm) birth details, then the full kundli from KundliPro —
/// overview, planets, charts, dashas, doshas & yogas and remedies.
/// Pre-filled with the last details used on this device, else the user's profile.
class FreeKundliScreen extends StatefulWidget {
  const FreeKundliScreen({super.key});

  @override
  State<FreeKundliScreen> createState() => _FreeKundliScreenState();
}

class _FreeKundliScreenState extends State<FreeKundliScreen> {
  final _details = BirthDetailsController();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<AuthProvider>().user;
    _details.load(profileName: u?.name, profileDob: u?.dateOfBirth, profileTob: u?.timeOfBirth, profilePlace: u?.birthPlace).then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  void _generate() {
    final err = _details.validate();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    _details.remember();
    final intake = _details.toJson();
    Navigator.push(context, MaterialPageRoute(builder: (_) => KundliViewScreen(source: 'details', intake: intake, title: 'Kundli · ${intake['name']}')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Free Kundli')),
      body: !_ready
          ? const ShimmerSkeleton.detail()
          : ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: context.clr.accent.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Text('🔮', style: TextStyle(fontSize: 26)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Your complete Vedic birth chart: Lagna, planets, houses, Vimshottari dasha, doshas, yogas and remedies.',
                        style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4)),
                  ),
                ]),
              ),
              const SizedBox(height: 20),
              BirthDetailsForm(controller: _details, title: 'Birth details'),
              const SizedBox(height: 24),
              ElevatedButton.icon(onPressed: _generate, icon: const Icon(Icons.auto_awesome), label: const Text('Generate Kundli')),
              const SizedBox(height: 10),
              Text('Pick the birth place from the list for an accurate chart. An exact birth time gives the most precise Lagna and dasha.',
                  textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
            ]),
    );
  }
}
