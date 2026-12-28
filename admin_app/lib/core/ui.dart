// Look and shared widgets, in the admin portal's colours (admin-portal/tailwind.config.js).
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'api.dart';

class C {
  static const bg = Color(0xFF0D0D0D);
  static const surface = Color(0xFF1A1A1A);
  static const surfaceLight = Color(0xFF222222);
  static const card = Color(0xFF1E1E1E);
  static const orange = Color(0xFFE8762A);
  static const gold = Color(0xFFD4A843);
  static const text = Color(0xFFFFFFFF);
  static const text2 = Color(0xFFAAAAAA);
  static const muted = Color(0xFF7A7A7A);
  static const border = Color(0xFF2A2A2A);
  static const error = Color(0xFFE53935);
  static const success = Color(0xFF43A047);
  static const warning = Color(0xFFF2A93B);
  static const blue = Color(0xFF3B82F6);
  static const purple = Color(0xFF9C5DE0);
}

ThemeData adminTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, colorSchemeSeed: C.orange);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    colorScheme: base.colorScheme.copyWith(primary: C.orange, secondary: C.gold, surface: C.surface, error: C.error),
    appBarTheme: const AppBarTheme(
      backgroundColor: C.surface,
      foregroundColor: C.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(color: C.text, fontSize: 18, fontWeight: FontWeight.w700),
    ),
    cardTheme: const CardThemeData(color: C.card, elevation: 0, margin: EdgeInsets.zero),
    dividerTheme: const DividerThemeData(color: C.border, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.card,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      labelStyle: const TextStyle(color: C.text2),
      hintStyle: const TextStyle(color: C.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.orange)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: C.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.text,
        side: const BorderSide(color: C.border),
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : C.text2),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.orange : C.surfaceLight),
    ),
  );
}

// ── Formatting ───────────────────────────────────────────────────────────────

final _inr = NumberFormat.decimalPattern('en_IN');
double numOf(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
String rs(Object? v) {
  final n = numOf(v);
  return '₹${_inr.format(n == n.roundToDouble() ? n.round() : double.parse(n.toStringAsFixed(2)))}';
}

String count(Object? v) => _inr.format(numOf(v).round());

DateTime? dateOf(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
String fmtDate(Object? v, [String pattern = 'd MMM yyyy']) {
  final d = dateOf(v);
  return d == null ? '—' : DateFormat(pattern).format(d);
}

String fmtDateTime(Object? v) => fmtDate(v, 'd MMM yyyy, h:mm a');
String cap(Object? v) {
  final s = '${v ?? ''}'.replaceAll('_', ' ');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

String dash(Object? v) => v == null || '$v'.trim().isEmpty ? '—' : '$v';

// ── Feedback ─────────────────────────────────────────────────────────────────

void toast(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? C.error : C.surfaceLight));
}

String errText(Object e, [String fallback = 'Something went wrong']) => e is ApiException ? e.message : fallback;

/// Runs [action]; shows [done] on success or the server's message on failure. True if it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (context.mounted && done != null) toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errText(e, 'Action failed'), error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, {String? message, String ok = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: C.card,
      title: Text(title),
      content: message == null ? null : Text(message, style: const TextStyle(color: C.text2)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok, style: TextStyle(color: danger ? C.error : C.orange, fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
  return r == true;
}

/// Asks for a line of text (e.g. a reason). Null if cancelled.
Future<String?> promptText(BuildContext context, String title,
    {String hint = '', String ok = 'OK', bool required = false, bool multiline = false, String initial = ''}) async {
  final ctrl = TextEditingController(text: initial);
  final r = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        backgroundColor: C.card,
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: multiline ? 4 : 1,
          decoration: InputDecoration(hintText: hint),
          onChanged: (_) => set(() {}),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(
            onPressed: required && ctrl.text.trim().isEmpty ? null : () => Navigator.pop(c, ctrl.text.trim()),
            child: Text(ok, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  return r;
}

// ── Building blocks ──────────────────────────────────────────────────────────

enum Tone { success, error, warning, gray, info, orange }

Color toneColor(Tone t) => switch (t) {
      Tone.success => C.success,
      Tone.error => C.error,
      Tone.warning => C.warning,
      Tone.info => C.blue,
      Tone.orange => C.orange,
      Tone.gray => C.text2,
    };

class Pill extends StatelessWidget {
  final String text;
  final Tone tone;
  const Pill(this.text, {super.key, this.tone = Tone.gray});
  @override
  Widget build(BuildContext context) {
    final c = toneColor(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }
}

/// A rounded card section, optionally titled.
class Panel extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  const Panel({super.key, this.title, this.trailing, required this.children, this.padding = const EdgeInsets.all(14)});
  @override
  Widget build(BuildContext context) => Material(
        color: C.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.border)),
        clipBehavior: Clip.antiAlias,
        child: Container(
        width: double.infinity,
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Expanded(child: Text(title!, style: const TextStyle(color: C.text, fontWeight: FontWeight.w700, fontSize: 15))),
                if (trailing != null) trailing!,
              ]),
            ),
          ...children,
        ]),
      ));
}

/// Label on the left, value on the right.
class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const InfoRow(this.label, this.value, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 120, child: Text(label, style: const TextStyle(color: C.muted, fontSize: 13))),
          Expanded(child: SelectableText(value, style: TextStyle(color: color ?? C.text, fontSize: 13.5))),
        ]),
      );
}

/// A row card in a list: title, subtitle lines, a status pill and actions.
class RowCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? status;
  final List<Widget> lines;
  final List<Widget> actions;
  final VoidCallback? onTap;
  const RowCard({super.key, required this.title, this.subtitle, this.leading, this.status, this.lines = const [], this.actions = const [], this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: C.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: C.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(color: C.text, fontWeight: FontWeight.w700, fontSize: 14.5)),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: const TextStyle(color: C.muted, fontSize: 12.5))),
                  ]),
                ),
                if (status != null) ...[const SizedBox(width: 8), status!],
              ]),
              if (lines.isNotEmpty) ...[const SizedBox(height: 8), ...lines],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ]),
          ),
        ),
      );
}

/// Small text line inside a RowCard.
class Line extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? color;
  final int? maxLines;
  const Line(this.text, {super.key, this.icon, this.color, this.maxLines});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null) ...[Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 14, color: C.muted)), const SizedBox(width: 6)],
          Expanded(
            child: Text(text,
                maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, style: TextStyle(color: color ?? C.text2, fontSize: 13)),
          ),
        ]),
      );
}

/// Compact action button for RowCard.
class Act extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Tone tone;
  final VoidCallback? onTap;
  const Act(this.label, {super.key, this.icon, this.tone = Tone.gray, this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = tone == Tone.gray ? C.text : toneColor(tone);
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 16, color: c),
      label: Text(label, style: TextStyle(color: c, fontSize: 13, fontWeight: FontWeight.w600)),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: EdgeInsets.only(left: icon == null ? 12 : 10, right: 12),
        side: BorderSide(color: c.withValues(alpha: 0.4)),
      ),
    );
  }
}

/// Horizontal single-choice filter chips. Value '' usually means "All".
class FilterChips extends StatelessWidget {
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;
  const FilterChips({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: options.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final o = options[i];
            final on = o.$1 == value;
            return ChoiceChip(
              label: Text(o.$2),
              selected: on,
              showCheckmark: false,
              onSelected: (_) => onChanged(o.$1),
              selectedColor: C.orange.withValues(alpha: 0.18),
              backgroundColor: C.card,
              side: BorderSide(color: on ? C.orange : C.border),
              labelStyle: TextStyle(color: on ? C.orange : C.text2, fontWeight: FontWeight.w600, fontSize: 13),
            );
          },
        ),
      );
}

class EmptyState extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        child: Column(children: [
          Icon(icon, size: 40, color: C.muted),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: C.text2)),
        ]),
      );
}

class ErrorState extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;
  const ErrorState(this.text, {super.key, required this.onRetry});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        child: Column(children: [
          const Icon(Icons.cloud_off_rounded, size: 40, color: C.muted),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: C.text2)),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh, size: 16), label: const Text('Try again')),
        ]),
      );
}

const loader = Padding(padding: EdgeInsets.symmetric(vertical: 60), child: Center(child: CircularProgressIndicator(color: C.orange)));

/// Loads [load] once and shows [builder]; pull to refresh; error with retry.
class Loader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function() reload) builder;
  const Loader({super.key, required this.load, required this.builder});
  @override
  State<Loader<T>> createState() => LoaderState<T>();
}

class LoaderState<T> extends State<Loader<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return ListView(children: const [loader]);
    if (_data == null) return ListView(children: [ErrorState(errText(_error ?? 'x', 'Could not load data.'), onRetry: reload)]);
    return RefreshIndicator(color: C.orange, onRefresh: reload, child: widget.builder(context, _data as T, reload));
  }
}

/// A page-by-page list from an endpoint that answers {data: [...], total}.
/// Loads more as you scroll; [header] sits above the rows (filters etc.).
class PagedList extends StatefulWidget {
  final String path;
  final Map<String, dynamic> query;
  final int limit;
  final Widget Function(BuildContext, Map<String, dynamic> row, VoidCallback reload) itemBuilder;
  final Widget? header;
  final String empty;
  final void Function(int total)? onTotal;
  /// The whole first-page response (for extras such as tab counts).
  final void Function(Map<String, dynamic> response)? onResponse;
  const PagedList({
    super.key,
    required this.path,
    required this.itemBuilder,
    this.query = const {},
    this.limit = 20,
    this.header,
    this.empty = 'Nothing here yet',
    this.onTotal,
    this.onResponse,
  });
  @override
  State<PagedList> createState() => PagedListState();
}

class PagedListState extends State<PagedList> {
  final _rows = <Map<String, dynamic>>[];
  int _page = 0, _total = 0;
  bool _loading = false, _done = false;
  Object? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(PagedList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || !_sameQuery(oldWidget.query, widget.query)) reload();
  }

  bool _sameQuery(Map a, Map b) => a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  Future<void> reload() async {
    _gen++;
    setState(() {
      _rows.clear();
      _page = 0;
      _done = false;
      _error = null;
    });
    await _more();
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    final gen = _gen;
    setState(() => _loading = true);
    try {
      final r = await Api.get(widget.path, {...widget.query, 'page': _page + 1, 'limit': widget.limit});
      if (!mounted || gen != _gen) return;
      final rows = rowsOf(r);
      final total = (r['total'] is num) ? (r['total'] as num).toInt() : int.tryParse('${r['total']}') ?? rows.length;
      setState(() {
        _rows.addAll(rows);
        _page++;
        _total = total;
        _done = rows.length < widget.limit || _rows.length >= total;
      });
      widget.onTotal?.call(total);
      if (_page == 1) widget.onResponse?.call(r);
    } catch (e) {
      if (mounted && gen == _gen) setState(() => _error = e);
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  int get total => _total;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[if (widget.header != null) widget.header!];
    return RefreshIndicator(
      color: C.orange,
      onRefresh: reload,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 400) _more();
          return false;
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: items.length + _rows.length + 1,
          itemBuilder: (c, i) {
            if (i < items.length) return items[i];
            final k = i - items.length;
            if (k < _rows.length) {
              return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: widget.itemBuilder(c, _rows[k], reload));
            }
            if (_error != null && _rows.isEmpty) return ErrorState(errText(_error!, 'Could not load data.'), onRetry: reload);
            if (_loading) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: C.orange)));
            if (_rows.isEmpty) return EmptyState(widget.empty);
            if (_error != null) return Center(child: TextButton(onPressed: _more, child: const Text('Load more')));
            return const SizedBox(height: 8);
          },
        ),
      ),
    );
  }
}

/// Search box for list headers; reports the text after a short pause.
class SearchBox extends StatefulWidget {
  final String hint;
  final ValueChanged<String> onSearch;
  const SearchBox({super.key, required this.hint, required this.onSearch});
  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final _c = TextEditingController();
  int _tick = 0;
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _changed(String v) {
    final t = ++_tick;
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted && t == _tick) widget.onSearch(v.trim());
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: TextField(
          controller: _c,
          onChanged: _changed,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => widget.onSearch(v.trim()),
          decoration: InputDecoration(hintText: widget.hint, prefixIcon: const Icon(Icons.search, size: 20, color: C.muted)),
        ),
      );
}

/// "123 total" line under list filters.
class TotalLine extends StatelessWidget {
  final String text;
  const TotalLine(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: Text(text, style: const TextStyle(color: C.muted, fontSize: 12.5)));
}

Tone statusTone(Object? s) => switch ('${s ?? ''}'.toLowerCase()) {
      'approved' || 'completed' || 'active' || 'paid' || 'success' || 'done' || 'resolved' || 'delivered' || 'confirmed' || 'hired' => Tone.success,
      'rejected' || 'failed' || 'banned' || 'cancelled' || 'canceled' || 'locked' || 'refunded' || 'expired' => Tone.error,
      'pending' || 'processing' || 'in_review' || 'reviewing' || 'on_hold' || 'scheduled' || 'open' || 'new' => Tone.warning,
      'interview' || 'shortlisted' || 'in_progress' || 'assigned' => Tone.info,
      _ => Tone.gray,
    };

Widget statusPill(Object? s, [String? label]) => Pill(label ?? cap(s ?? 'unknown'), tone: statusTone(s));

/// Round photo, or the first letter of [name].
Widget avatar(Object? url, Object? name, {double size = 40}) {
  final u = '${url ?? ''}'.trim();
  final letter = Text('${name ?? '?'}'.trim().isEmpty ? '?' : '$name'.trim()[0].toUpperCase(),
      style: TextStyle(color: C.orange, fontWeight: FontWeight.w800, fontSize: size * 0.4));
  return CircleAvatar(
    radius: size / 2,
    backgroundColor: C.orange.withValues(alpha: 0.15),
    foregroundImage: u.isEmpty ? null : NetworkImage(u.startsWith('http') ? u : '${Api.host}${u.startsWith('/') ? '' : '/'}$u'),
    onForegroundImageError: u.isEmpty ? null : (_, _) {},
    child: letter,
  );
}

/// Pushes a screen.
Future<T?> go<T>(BuildContext context, Widget screen) => Navigator.push<T>(context, MaterialPageRoute(builder: (_) => screen));

List<String> listOf(Object? v) => v is List ? v.map((e) => '$e').where((s) => s.isNotEmpty).toList() : const [];
