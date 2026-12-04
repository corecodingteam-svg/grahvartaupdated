import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/astrologer.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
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

/// Before a chat/call. Birth details are asked ONE time only: the first time (no complete
/// details on this device or in the profile) the sheet shows the form; they are then remembered
/// on the device and saved into the profile's empty birth fields, so later chats — also on a
/// new phone — never ask again. The details go to the astrologer, who can open the kundli.
/// Afterwards a small sheet appears only when the user has a chat/call coupon; otherwise the
/// chat starts straight away. Returns null if the user backs out.
Future<ConsultationStart?> showConsultationStartSheet(BuildContext context, Astrologer astrologer, String type) async {
  final auth = context.read<AuthProvider>();
  final user = auth.user;
  final details = BirthDetailsController();
  await details.load(profileName: user?.name, profileDob: user?.dateOfBirth, profileTob: user?.timeOfBirth, profilePlace: user?.birthPlace);
  final needDetails = details.validate() != null;
  void stash(AppliedCoupon? coupon) => SocketService.pendingExtras[astrologer.id] = {
        if (details.validate() == null) 'intake': details.toJson(),
        if (coupon != null) 'coupon_code': coupon.code,
      };

  // Any coupon usable on a chat/call? (offline: treat as none)
  var hasCoupon = false;
  try {
    final data = await ApiService.getCoupons();
    hasCoupon = (data['available'] as List? ?? []).any((c) => c['applies_to'] == 'consultation');
    // The astrologer's own code counts too (it is not in the general list)
    if (!hasCoupon) hasCoupon = await ApiService.getAstrologerCode(astrologer.id).then((c) => c != null).catchError((_) => false);
  } catch (_) {}
  if (!needDetails && !hasCoupon) {
    stash(null);
    return const ConsultationStart(null);
  }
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
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
        child: SafeArea(
          child: StatefulBuilder(
            builder: (ctx, setS) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: ctx.clr.handle, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 14),
                Text('$label with ${astrologer.displayName}', style: TextStyle(color: ctx.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(
                  needDetails
                      ? 'Share your birth details once so astrologers can open your kundli right away. We will not ask again.'
                      : 'You have a coupon for chats and calls. Apply it, or start without one.',
                  style: TextStyle(color: ctx.clr.txtMuted, fontSize: AppFontSize.caption),
                ),
                const SizedBox(height: 16),
                if (needDetails) ...[
                  BirthDetailsForm(controller: details, title: 'Your birth details'),
                  const SizedBox(height: 18),
                ],
                if (hasCoupon) ...[
                  Text('Coupon', style: TextStyle(color: ctx.clr.txtPrimary, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  CouponField(couponContext: 'consultation', consultationType: type, astrologerId: astrologer.id, onChanged: (c) => setS(() => coupon = c)),
                  const SizedBox(height: 18),
                ],
                ElevatedButton.icon(
                  icon: Icon(type == 'chat' ? Icons.chat_bubble_rounded : Icons.call_rounded),
                  label: Text('Start $label'),
                  onPressed: () {
                    final err = needDetails ? details.validate() : null;
                    if (err != null) {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(err)));
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
  if (ok != true) return null;
  if (needDetails) {
    await details.remember();
    // Fill only the profile's empty birth fields (never overwrite what the user set)
    final j = details.toJson();
    final update = <String, dynamic>{
      if ((user?.dateOfBirth ?? '').isEmpty && j['dob'] != null) 'date_of_birth': j['dob'],
      if ((user?.timeOfBirth ?? '').isEmpty && j['tob'] != null) 'time_of_birth': j['tob'],
      if ((user?.birthPlace ?? '').isEmpty && (j['place'] as String).isNotEmpty) 'birth_place': j['place'],
    };
    if (update.isNotEmpty) {
      ApiService.updateProfile(update).then((_) => auth.refreshUser()).catchError((_) {});
    }
  }
  stash(coupon);
  return ConsultationStart(coupon);
}
