import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/astrologer.dart';
import '../../providers/auth_provider.dart';
import '../../services/socket_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/birth_details_form.dart';
import '../../widgets/coupon_widgets.dart';

class ConsultationStart {
  final AppliedCoupon? coupon;
  const ConsultationStart(this.coupon);

  /// What the first minute costs after the coupon (for the balance check).
  double firstMinute(double rate) {
    final b = coupon?.benefit;
    if (b == null) return rate;
    switch (b['kind']) {
      case 'free_minutes':
        return 0;
      case 'percent':
        final off = rate * ((b['percent'] as num?)?.toDouble() ?? 0) / 100;
        final cap = (b['cap'] as num?)?.toDouble();
        return rate - (cap == null ? off : (off < cap ? off : cap));
      case 'flat':
        final f = (b['flat'] as num?)?.toDouble() ?? 0;
        return rate - (f < rate ? f : rate);
    }
    return rate;
  }
}

/// Asks for the birth details (shared with the astrologer, who can open the full kundli) and an
/// optional coupon (one per chat/call) before a consultation. Returns null if the user backs out.
Future<ConsultationStart?> showConsultationStartSheet(BuildContext context, Astrologer astrologer, String type) async {
  final user = context.read<AuthProvider>().user;
  final details = BirthDetailsController();
  await details.load(profileName: user?.name, profileDob: user?.dateOfBirth, profileTob: user?.timeOfBirth, profilePlace: user?.birthPlace);
  if (!context.mounted) return null;
  AppliedCoupon? coupon;
  final label = type == 'chat' ? 'Chat' : type == 'voice' ? 'Call' : 'Video call';

  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.clr.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.88,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => StatefulBuilder(
          builder: (ctx, setS) => ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: ctx.clr.handle, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 14),
              Text('$label with ${astrologer.displayName}', style: TextStyle(color: ctx.clr.txtPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('Share your birth details so ${astrologer.displayName} can open your kundli right away.', style: TextStyle(color: ctx.clr.txtMuted, fontSize: 12)),
              const SizedBox(height: 16),
              BirthDetailsForm(controller: details, title: 'Your birth details'),
              const SizedBox(height: 18),
              Text('Coupon', style: TextStyle(color: ctx.clr.txtPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              CouponField(couponContext: 'consultation', consultationType: type, onChanged: (c) => setS(() => coupon = c)),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                icon: Icon(type == 'chat' ? Icons.chat_bubble_rounded : Icons.call_rounded),
                label: Text('Start $label'),
                onPressed: () {
                  final err = details.validate();
                  if (err != null) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(err)));
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (ok != true) return null;
  await details.remember();
  SocketService.pendingExtras[astrologer.id] = {
    'intake': details.toJson(),
    if (coupon != null) 'coupon_code': coupon!.code,
  };
  return ConsultationStart(coupon);
}
