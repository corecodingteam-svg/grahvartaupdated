import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';

/// GrahVarta customer support details, shown wherever people may need help.
class SupportContact {
  SupportContact._();
  static const email = 'support@grahvarta.com';
  static const phone = '+91 99193 55166';
  static const _phoneDial = '+919919355166';

  /// Opens the mail app; copies the address if there is none.
  static Future<void> emailUs(BuildContext context, {String? subject}) async {
    final uri = Uri(scheme: 'mailto', path: email, query: subject == null ? null : 'subject=${Uri.encodeComponent(subject)}');
    await _open(context, uri, email);
  }

  /// Opens the dialler; copies the number if calls aren't possible (e.g. tablets).
  static Future<void> callUs(BuildContext context) => _open(context, Uri(scheme: 'tel', path: _phoneDial), phone);

  static Future<void> _open(BuildContext context, Uri uri, String copyText) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } catch (_) {}
    if (!opened) {
      await Clipboard.setData(ClipboardData(text: copyText));
      messenger.showSnackBar(SnackBar(content: Text('Copied $copyText')));
    }
  }
}

/// Two tappable rows: support email and phone.
class SupportContactCard extends StatelessWidget {
  /// Email subject, e.g. the booking or order number.
  final String? subject;
  const SupportContactCard({super.key, this.subject});

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, String value, VoidCallback onTap) => InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(children: [
              Icon(icon, size: 18, color: context.clr.accent),
              const SizedBox(width: 10),
              Text(label, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(value,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.body, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.border)),
      child: Column(children: [
        row(Icons.mail_outline_rounded, 'Email', SupportContact.email, () => SupportContact.emailUs(context, subject: subject)),
        Divider(height: 1, color: context.clr.divider),
        row(Icons.call_outlined, 'Call', SupportContact.phone, () => SupportContact.callUs(context)),
      ]),
    );
  }
}
