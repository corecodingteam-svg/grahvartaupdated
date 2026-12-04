import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';

/// One stop of a [GuidedTour]: the widget to spotlight and what to say about it.
class TourStep {
  final GlobalKey target;
  final String title;
  final String body;
  const TourStep({required this.target, required this.title, required this.body});
}

/// First-visit onboarding tour: a see-through dark overlay that spotlights one part of the
/// screen at a time with a short tip, Next / Back / Skip. Shown once per [id] (remembered on
/// the device); [GuidedTour.replay] shows it again (e.g. from a "?" button).
class GuidedTour {
  GuidedTour._();

  static String _key(String id) => 'tour_seen_$id';
  static final _started = <String>{}; // safe to call from build(): starts at most once per run

  /// Shows the tour after the current frame if it hasn't been seen yet.
  static void showOnce(BuildContext context, String id, List<TourStep> steps) {
    if (!_started.add(id)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_key(id)) == true || !context.mounted) return;
      // Give lists / images a moment to lay out before measuring targets.
      await Future.delayed(const Duration(milliseconds: 500));
      if (!context.mounted) return;
      await replay(context, steps);
      await prefs.setBool(_key(id), true);
    });
  }

  /// Shows the tour now (skips steps whose target is not on screen).
  static Future<void> replay(BuildContext context, List<TourStep> steps) async {
    final visible = steps.where((s) => s.target.currentContext?.findRenderObject() is RenderBox).toList();
    if (visible.isEmpty) return;
    await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => _TourOverlay(steps: visible),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }
}

class _TourOverlay extends StatefulWidget {
  final List<TourStep> steps;
  const _TourOverlay({required this.steps});

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  int _i = 0;
  bool _ready = false; // first target scrolled into view (a replay may start with the page scrolled away)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _go(0);
      if (mounted) setState(() => _ready = true);
    });
  }

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final origin = box.localToGlobal(Offset.zero);
    return (origin & box.size).inflate(6);
  }

  Future<void> _go(int i) async {
    if (i < 0) return;
    if (i >= widget.steps.length) {
      Navigator.of(context).pop();
      return;
    }
    // Scroll the next target into view first, then measure it.
    final ctx = widget.steps[i].target.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), alignment: 0.3).catchError((_) {});
    }
    // Let the scroll settle so the highlight is measured where the target ends up
    await Future.delayed(const Duration(milliseconds: 30));
    if (mounted) setState(() => _i = i);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return ColoredBox(color: Colors.black.withValues(alpha: 0.72), child: const SizedBox.expand());
    final step = widget.steps[_i];
    final size = MediaQuery.sizeOf(context);
    final hole = _rectOf(step.target) ?? Rect.fromCenter(center: size.center(Offset.zero), width: 0, height: 0);
    // Keep the tip inside the safe area: never under the status bar / notch or the home indicator
    final pad = MediaQuery.paddingOf(context);
    final safeTop = pad.top + 8, safeBottom = pad.bottom + 8;
    const tipHeight = 220.0;
    final roomAbove = hole.top - 16 - safeTop;
    final roomBelow = size.height - safeBottom - hole.bottom - 16;
    // Prefer below the target when it's in the top half, above otherwise; switch sides when there isn't room
    final below = hole.center.dy < size.height * 0.55 ? (roomBelow >= tipHeight || roomBelow >= roomAbove) : !(roomAbove >= tipHeight || roomAbove >= roomBelow);
    final maxTop = math.max(safeTop, size.height - safeBottom - tipHeight);
    final maxBottom = math.max(safeBottom, size.height - safeTop - tipHeight);
    final last = _i == widget.steps.length - 1;

    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        // Dimmed, see-through backdrop with a rounded hole around the target
        Positioned.fill(
          child: GestureDetector(
            onTap: () => _go(_i + 1),
            child: CustomPaint(painter: _HolePainter(hole: hole, color: Colors.black.withValues(alpha: 0.72))),
          ),
        ),
        // Highlight ring
        Positioned.fromRect(
          rect: hole,
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.clr.accent, width: 2),
              ),
            ),
          ),
        ),
        // Tip
        Positioned(
          left: 20,
          right: 20,
          top: below ? (hole.bottom + 16).clamp(safeTop, maxTop).toDouble() : null,
          bottom: below ? null : (size.height - hole.top + 16).clamp(safeBottom, maxBottom).toDouble(),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: size.height - safeTop - safeBottom),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
              decoration: BoxDecoration(
                color: context.clr.card,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 18)],
              ),
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(step.title, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w700))),
                    Text('${_i + 1}/${widget.steps.length}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
                    const SizedBox(width: 8),
                  ]),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(step.body, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.body, height: 1.45)),
                  ),
                  Row(children: [
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Skip', style: TextStyle(color: context.clr.txtMuted))),
                    const Spacer(),
                    if (_i > 0) TextButton(onPressed: () => _go(_i - 1), child: const Text('Back')),
                    FilledButton(onPressed: () => _go(_i + 1), child: Text(last ? 'Got it' : 'Next')),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _HolePainter extends CustomPainter {
  final Rect hole;
  final Color color;
  _HolePainter({required this.hole, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(16)));
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.hole != hole || old.color != color;
}
