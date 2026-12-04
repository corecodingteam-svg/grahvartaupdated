import 'package:flutter/material.dart';

/// GrahVarta typography: one typeface (Inter, bundled in assets/fonts), four weights and a
/// fixed size scale. Use these tokens instead of literal font sizes:
///
///   Text('Title', style: Theme.of(context).textTheme.titleMedium)      // preferred
///   TextStyle(fontSize: AppFontSize.caption, color: context.clr.txtMuted) // when a widget needs a custom colour
///
/// System text scaling is always respected (never pass TextScaler.noScaling).
class AppFonts {
  AppFonts._();
  static const family = 'Inter';

  /// Login-screen tagline only.
  static const tagline = 'Poppins';
}

/// The size scale, in logical pixels.
class AppFontSize {
  AppFontSize._();

  /// Navigation labels, badges, tiny meta (11)
  static const double micro = 11;

  /// Captions, timestamps, helper text (12)
  static const double caption = 12;

  /// Secondary text, subtitles, input labels (13)
  static const double secondary = 13;

  /// Body text (14)
  static const double body = 14;

  /// Buttons, input text, emphasised one-liners (15)
  static const double medium = 15;

  /// Large body text and card headings (16)
  static const double large = 16;

  /// Subsection headings, app bar titles (18)
  static const double subsection = 18;

  /// Section headings (20)
  static const double section = 20;

  /// Main screen headings (24)
  static const double heading = 24;

  /// Prices and amounts (26)
  static const double price = 26;

  /// Display / hero text (28)
  static const double display = 28;
}

/// The only four weights the app uses.
class AppFontWeight {
  AppFontWeight._();
  static const regular = FontWeight.w400;
  static const medium = FontWeight.w500;
  static const semiBold = FontWeight.w600;
  static const bold = FontWeight.w700;
}

/// Colourless text styles, one per role in the design scale. Colours come from the theme
/// (or `.copyWith(color: …)`), so the same styles work in light and dark mode.
class AppTextStyles {
  AppTextStyles._();

  static const display = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.display, fontWeight: AppFontWeight.bold, height: 1.2);
  static const screenHeading = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.heading, fontWeight: AppFontWeight.bold, height: 1.3);
  static const sectionHeading = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.section, fontWeight: AppFontWeight.semiBold, height: 1.3);
  static const subsectionHeading = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.subsection, fontWeight: AppFontWeight.semiBold, height: 1.4);
  static const cardHeading = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.large, fontWeight: AppFontWeight.semiBold, height: 1.4);
  static const bodyLarge = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.large, fontWeight: AppFontWeight.regular, height: 1.5);
  static const body = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.body, fontWeight: AppFontWeight.regular, height: 1.5);
  static const secondary = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.secondary, fontWeight: AppFontWeight.regular, height: 1.4);
  static const caption = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.caption, fontWeight: AppFontWeight.regular, height: 1.4);
  static const button = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.medium, fontWeight: AppFontWeight.semiBold, height: 1.2);
  static const input = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.medium, fontWeight: AppFontWeight.regular, height: 1.4);
  static const inputLabel = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.secondary, fontWeight: AppFontWeight.medium, height: 1.3);
  static const navLabel = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.micro, fontWeight: AppFontWeight.medium, height: 1.3);
  static const price = TextStyle(fontFamily: AppFonts.family, fontSize: AppFontSize.price, fontWeight: AppFontWeight.bold, height: 1.2);

  /// The app's TextTheme for a palette. Material roles map onto the design scale:
  ///   display*  → display / price / screen heading     headline* → screen / section / subsection
  ///   title*    → subsection / card heading / 14 semibold   body* → body large / body / caption
  ///   label*    → button / input label / navigation label
  static TextTheme textTheme({required Color primary, required Color secondary, required Color muted}) => TextTheme(
        displayLarge: display.copyWith(color: primary),
        displayMedium: price.copyWith(color: primary),
        displaySmall: screenHeading.copyWith(color: primary),
        headlineLarge: screenHeading.copyWith(color: primary),
        headlineMedium: sectionHeading.copyWith(color: primary),
        headlineSmall: subsectionHeading.copyWith(color: primary),
        titleLarge: subsectionHeading.copyWith(color: primary),
        titleMedium: cardHeading.copyWith(color: primary),
        titleSmall: body.copyWith(color: primary, fontWeight: AppFontWeight.semiBold, height: 1.4),
        bodyLarge: bodyLarge.copyWith(color: secondary),
        bodyMedium: body.copyWith(color: secondary),
        bodySmall: caption.copyWith(color: muted),
        labelLarge: button.copyWith(color: primary),
        labelMedium: inputLabel.copyWith(color: secondary),
        labelSmall: navLabel.copyWith(color: muted),
      );
}
