// Shared pieces for the free tools (Tarot, Numerology, Vastu, Love Calculator,
// Panchang, Subh Muhurat, Blog). They use the same grahvarta.com endpoints as
// the website (grahvarta-web/server/index.js, served at /web-api/*), so the
// app and the website give the same readings.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../theme/app_theme.dart';
import '../home/main_screen.dart';

class ToolsApi {
  /// The website host. Point a test build elsewhere with `--dart-define=WEB_HOST=...`.
  static const host = String.fromEnvironment('WEB_HOST', defaultValue: 'https://grahvarta.com');

  static Future<Map<String, dynamic>> get(String path) => _send(() => http.get(Uri.parse('$host/web-api/$path')));

  static Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) => _send(() => http.post(
        Uri.parse('$host/web-api/$path'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ));

  /// The JSON body; throws [ToolsApiError] (which may still carry a partial body) when it fails.
  static Future<Map<String, dynamic>> _send(Future<http.Response> Function() call) async {
    http.Response res;
    try {
      res = await call().timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const ToolsApiError(null);
    } catch (_) {
      throw const ToolsApiError(null);
    }
    Map<String, dynamic>? data;
    try {
      final d = jsonDecode(res.body);
      if (d is Map<String, dynamic>) data = d;
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300 && data != null) return data;
    throw ToolsApiError(data);
  }
}

class ToolsApiError implements Exception {
  final Map<String, dynamic>? body;
  const ToolsApiError(this.body);
}

/// Screen frame used by every tool: app bar + scrolling padded body.
class ToolScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const ToolScaffold({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.clr.bg,
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          top: false,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 28), children: children),
        ),
      );
}

/// White rounded card with a thin border, as on the home screen.
class ToolCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const ToolCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? context.clr.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.clr.border),
        ),
        child: child,
      );
}

/// Short intro under the app bar.
class ToolIntro extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const ToolIntro({super.key, required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(radius: 20, backgroundColor: color.withValues(alpha: 0.14), child: Icon(icon, color: color, size: 21)),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4))),
        ]),
      );
}

class ToolLabel extends StatelessWidget {
  final String text;
  const ToolLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600)),
      );
}

/// Single-choice chips.
class ToolChoice<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  const ToolChoice({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o.$2),
            selected: o.$1 == value,
            onSelected: (_) => onChanged(o.$1),
            selectedColor: context.clr.accent.withValues(alpha: 0.16),
            labelStyle: TextStyle(
              color: o.$1 == value ? context.clr.accent : context.clr.txtSecondary,
              fontWeight: o.$1 == value ? FontWeight.w600 : FontWeight.w500,
              fontSize: AppFontSize.secondary,
            ),
            side: BorderSide(color: o.$1 == value ? context.clr.accent : context.clr.border),
            showCheckmark: false,
          ),
      ]);
}

InputDecoration toolInput(BuildContext context, String hint) => InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: context.clr.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.clr.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.clr.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.clr.accent)),
    );

/// Full-width main button, with a spinner while [busy].
class ToolButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;
  const ToolButton({super.key, required this.label, this.onPressed, this.busy = false, this.icon});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton(
          onPressed: busy ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: context.clr.accent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: context.clr.accent.withValues(alpha: 0.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w700)))),
                ]),
        ),
      );
}

/// "Couldn't load" note with Retry, plus a way to ask an astrologer instead.
class ToolUnavailable extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const ToolUnavailable({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) => ToolCard(
        child: Column(children: [
          Icon(Icons.cloud_off_rounded, color: context.clr.txtMuted, size: 34),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4)),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.center, children: [
            if (onRetry != null)
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Try again'),
                style: OutlinedButton.styleFrom(foregroundColor: context.clr.accent, side: BorderSide(color: context.clr.accent)),
              ),
            const TalkToAstrologerButton(),
          ]),
        ]),
      );
}

/// Opens the astrologers tab.
class TalkToAstrologerButton extends StatelessWidget {
  final bool filled;
  const TalkToAstrologerButton({super.key, this.filled = false});

  @override
  Widget build(BuildContext context) {
    void go() {
      Navigator.of(context).popUntil((r) => r.isFirst);
      mainTabNotifier.value = 1;
    }

    const label = Text('Talk to an astrologer');
    const icon = Icon(Icons.chat_bubble_outline_rounded, size: 16);
    return filled
        ? SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: go,
              icon: icon,
              label: label,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.clr.success,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          )
        : TextButton.icon(onPressed: go, icon: icon, label: label, style: TextButton.styleFrom(foregroundColor: context.clr.success));
  }
}

/// A titled list of bullet points.
class ToolBullets extends StatelessWidget {
  final String title;
  final List<String> items;
  final IconData icon;
  final Color color;
  const ToolBullets({super.key, required this.title, required this.items, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.body)),
        const SizedBox(height: 8),
        for (final it in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 15, color: color)),
              const SizedBox(width: 8),
              Expanded(child: Text(it, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary, height: 1.4))),
            ]),
          ),
      ]);
}

/// Text led by a small sparkle icon (the ✦ character isn't in the app font).
TextSpan toolSparkle(String text, Color color) => TextSpan(children: [
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.auto_awesome, size: 14, color: color)),
      ),
      TextSpan(text: text),
    ]);

List<String> toolStrings(Object? v) => v is List ? v.map((e) => '$e').where((s) => s.trim().isNotEmpty).toList() : const [];
String toolText(Object? v) => v == null ? '' : '$v'.trim();
