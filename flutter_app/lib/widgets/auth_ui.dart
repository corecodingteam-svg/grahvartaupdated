import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Shared look for the sign-in and password-reset screens (warm cream page, large logo,
/// two-tone title, star divider, rounded fields, orange pill button).

/// Page background: warm cream gradient, faint logo "mandalas" in the corners and the footer
/// illustration at the bottom. [child] sits on top (already inside a SafeArea); screens add
/// [AuthBackground.footerSpace] below their content so it ends above the diya.
class AuthBackground extends StatelessWidget {
  /// Space to leave under the content so the footer art stays visible.
  static double footerSpace(BuildContext context) => MediaQuery.sizeOf(context).width * 440 / 852 * 0.62;
  final Widget child;
  final String watermark; // logo asset used for the faint corner mandalas
  /// Two-line line written over the footer art, e.g. ['Talk to Trusted', 'Astrologers Anytime'].
  final List<String> tagline;
  const AuthBackground({super.key, required this.child, this.watermark = 'assets/images/logo_transparent.png', this.tagline = const []});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final top = dark ? context.clr.surface : const Color(0xFFFFF7EE);
    final bottom = dark ? context.clr.bg : const Color(0xFFFCE6CF);
    Widget mandala(double size) => Opacity(opacity: dark ? 0.05 : 0.07, child: Image.asset(watermark, width: size, height: size, color: context.clr.accent, colorBlendMode: BlendMode.srcIn));
    return Container(
      constraints: const BoxConstraints.expand(), // fill the whole screen, however short the content
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, top, bottom])),
      child: Stack(fit: StackFit.expand, children: [
        Positioned(top: -50, right: -60, child: mandala(200)),
        Positioned(top: 260, left: -90, child: mandala(220)),
        // Soft glow at the bottom, like the lamp-lit footer of the design
        Positioned(
          left: 0, right: 0, bottom: 0, height: 220,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(center: const Alignment(-0.6, 1.2), radius: 1.1, colors: [context.clr.accent.withValues(alpha: dark ? 0.18 : 0.22), Colors.transparent]),
              ),
            ),
          ),
        ),
        // Footer illustration (temple, diya, marigolds, "Stay Connected with Your Loved Ones"),
        // full width at the bottom; its top edge fades into the page
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: IgnorePointer(
            child: ShaderMask(
              shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black], stops: [0, 0.32]).createShader(r),
              blendMode: BlendMode.dstIn,
              child: Opacity(
                opacity: dark ? 0.55 : 1,
                child: AspectRatio(
                  aspectRatio: 852 / 440,
                  child: Stack(fit: StackFit.expand, children: [
                    Image.asset('assets/images/login_footer.jpg', fit: BoxFit.cover, alignment: Alignment.bottomCenter),
                    if (tagline.isNotEmpty) _Tagline(lines: tagline),
                  ]),
                ),
              ),
            ),
          ),
        ),
        SafeArea(child: child),
      ]),
    );
  }
}

/// Round back button in a soft white circle.
class AuthBackButton extends StatelessWidget {
  const AuthBackButton({super.key});
  @override
  Widget build(BuildContext context) => Material(
        color: context.clr.surface.withValues(alpha: 0.7),
        shape: CircleBorder(side: BorderSide(color: context.clr.border)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Navigator.maybePop(context),
          child: SizedBox(width: 44, height: 44, child: Icon(Icons.chevron_left_rounded, color: context.clr.txtPrimary, size: 28)),
        ),
      );
}

/// Logo, two-tone title ("Welcome" + accent "Back"), subtitle and the star divider.
class AuthHeader extends StatelessWidget {
  final String logo;
  final String title;
  final String accentTitle;
  final String subtitle;
  const AuthHeader({super.key, required this.logo, required this.title, required this.accentTitle, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final accent = context.clr.accent;
    Widget line(Alignment from) => Expanded(
          child: Container(height: 1.5, decoration: BoxDecoration(gradient: LinearGradient(begin: from, end: from == Alignment.centerLeft ? Alignment.centerRight : Alignment.centerLeft, colors: [accent.withValues(alpha: 0), accent]))),
        );
    return Column(children: [
      Image.asset(logo, width: 116, height: 116, fit: BoxFit.contain),
      const SizedBox(height: 18),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: title, style: TextStyle(color: context.clr.txtPrimary)),
          if (accentTitle.isNotEmpty) TextSpan(text: ' $accentTitle', style: TextStyle(color: accent)),
        ]),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: AppFontSize.display, fontWeight: FontWeight.w700, height: 1.2),
      ),
      const SizedBox(height: 8),
      Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.large)),
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Row(children: [
          line(Alignment.centerLeft),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Icon(Icons.auto_awesome, color: accent, size: 18)),
          line(Alignment.centerRight),
        ]),
      ),
    ]);
  }
}

/// Rounded field with a leading icon, as in the design (placeholder text, no floating label).
class AuthField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;
  const AuthField({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.validator,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1.2]) => OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: c, width: w));
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      validator: validator,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      onFieldSubmitted: onSubmitted,
      maxLength: maxLength,
      style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
        hintStyle: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.large),
        filled: true,
        fillColor: context.clr.surface.withValues(alpha: 0.65),
        contentPadding: const EdgeInsets.symmetric(vertical: 20, horizontal: 18),
        prefixIcon: Padding(padding: const EdgeInsets.only(left: 18, right: 12), child: Icon(icon, color: context.clr.txtSecondary, size: 24)),
        prefixIconConstraints: const BoxConstraints(minWidth: 54),
        suffixIcon: suffix,
        enabledBorder: border(context.clr.border),
        focusedBorder: border(context.clr.accent, 1.6),
        errorBorder: border(context.clr.error),
        focusedErrorBorder: border(context.clr.error, 1.6),
      ),
    );
  }
}

/// The app's standard primary button (theme ElevatedButton: solid saffron, 52 px, 12 px corners),
/// with the same small spinner the other buttons show while busy.
class AuthPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  const AuthPrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: busy ? null : onPressed,
          child: busy ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: context.clr.onAccent, strokeWidth: 2)) : Text(label),
        ),
      );
}

/// A line of text between two thin rules, e.g. "Don't have an account? Sign Up".
class AuthDividerText extends StatelessWidget {
  final Widget child;
  const AuthDividerText({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Divider(color: context.clr.border, thickness: 1)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: child),
        Expanded(child: Divider(color: context.clr.border, thickness: 1)),
      ]);
}

/// Red message box for sign-in / reset errors.
class AuthErrorBox extends StatelessWidget {
  final String message;
  const AuthErrorBox(this.message, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.clr.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.clr.error.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          Icon(Icons.error_outline, color: context.clr.error, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: TextStyle(color: context.clr.error, fontSize: AppFontSize.secondary))),
        ]),
      );
}

/// The footer's handwritten-style line (right side, over the haze) with an orange brush stroke.
class _Tagline extends StatelessWidget {
  final List<String> lines;
  const _Tagline({required this.lines});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        // Sized to the artwork it sits on (not the text scale), and shrinks to fit
        final style = TextStyle(
          fontFamily: AppFonts.tagline,
          fontWeight: AppFontWeight.semiBold,
          fontSize: w * 0.052,
          height: 1.2,
          color: const Color(0xFF4A2A14),
        );
        return Align(
          alignment: const Alignment(0.88, -0.05),
          child: SizedBox(
            width: w * 0.5,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final l in lines) FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(l, style: style)),
              SizedBox(height: w * 0.018),
              Padding(
                padding: EdgeInsets.only(right: w * 0.06),
                child: Transform.rotate(
                  angle: -0.035,
                  child: Container(
                    width: w * 0.2,
                    height: w * 0.007,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      gradient: LinearGradient(colors: [context.clr.accent.withValues(alpha: 0.2), context.clr.accent, context.clr.accent.withValues(alpha: 0.3)]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        );
      });
}
