// One full-screen form for every create/edit in the app, built from a list of fields.
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'api.dart';
import 'ui.dart';

enum FType { text, multiline, number, select, toggle, date, dateTime, multi, note, image, password }

class F {
  final FType type;
  final String key, label;
  final String? hint;
  final bool required;
  final List<(String, String)> options; // value, label
  final String? uploadPath; // for image fields: endpoint that takes the file and answers {url} or {data:{url}}
  final bool Function(Map<String, dynamic> values)? visible;
  final bool decimal;

  const F._(this.type, this.key, this.label,
      {this.hint, this.required = false, this.options = const [], this.uploadPath, this.visible, this.decimal = false});

  factory F.text(String key, String label, {String? hint, bool required = false, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.text, key, label, hint: hint, required: required, visible: visible);
  factory F.password(String key, String label, {String? hint, bool required = false}) =>
      F._(FType.password, key, label, hint: hint, required: required);
  factory F.multiline(String key, String label, {String? hint, bool required = false, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.multiline, key, label, hint: hint, required: required, visible: visible);
  factory F.number(String key, String label,
          {String? hint, bool required = false, bool decimal = true, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.number, key, label, hint: hint, required: required, decimal: decimal, visible: visible);
  factory F.select(String key, String label, List<(String, String)> options,
          {bool required = false, String? hint, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.select, key, label, options: options, required: required, hint: hint, visible: visible);
  factory F.toggle(String key, String label, {String? hint, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.toggle, key, label, hint: hint, visible: visible);
  factory F.date(String key, String label, {String? hint, bool required = false, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.date, key, label, hint: hint, required: required, visible: visible);
  factory F.dateTime(String key, String label, {String? hint, bool required = false, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.dateTime, key, label, hint: hint, required: required, visible: visible);
  factory F.multi(String key, String label, List<(String, String)> options, {String? hint, bool Function(Map<String, dynamic>)? visible}) =>
      F._(FType.multi, key, label, options: options, hint: hint, visible: visible);
  factory F.note(String text) => F._(FType.note, '', text);
  factory F.image(String key, String label, {required String uploadPath, String? hint}) =>
      F._(FType.image, key, label, uploadPath: uploadPath, hint: hint);
}

/// Opens the form; [onSubmit] gets the values (text trimmed, numbers as num, dates as ISO strings).
/// Resolves true when it was saved.
Future<bool> openForm(
  BuildContext context, {
  required String title,
  required List<F> fields,
  Map<String, dynamic> initial = const {},
  String submitLabel = 'Save',
  required Future<void> Function(Map<String, dynamic> values) onSubmit,
}) async {
  final r = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => FormScreen(title: title, fields: fields, initial: initial, submitLabel: submitLabel, onSubmit: onSubmit),
    ),
  );
  return r == true;
}

class FormScreen extends StatefulWidget {
  final String title, submitLabel;
  final List<F> fields;
  final Map<String, dynamic> initial;
  final Future<void> Function(Map<String, dynamic>) onSubmit;
  const FormScreen({super.key, required this.title, required this.fields, required this.initial, required this.submitLabel, required this.onSubmit});
  @override
  State<FormScreen> createState() => _FormScreenState();
}

class _FormScreenState extends State<FormScreen> {
  late final Map<String, dynamic> _v;
  final _ctrls = <String, TextEditingController>{};
  final _uploading = <String>{};
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _v = {};
    for (final f in widget.fields) {
      if (f.key.isEmpty) continue;
      final init = widget.initial[f.key];
      switch (f.type) {
        case FType.text || FType.multiline || FType.number || FType.password:
          _ctrls[f.key] = TextEditingController(text: init == null ? '' : '$init');
        case FType.toggle:
          _v[f.key] = init == true || init == 1 || init == 'true';
        case FType.multi:
          _v[f.key] = init is List ? init.map((e) => '$e').toList() : <String>[];
        case FType.select:
          _v[f.key] = init == null ? '' : '$init';
        default:
          _v[f.key] = init;
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> get _values {
    final out = Map<String, dynamic>.from(_v);
    for (final f in widget.fields) {
      final c = _ctrls[f.key];
      if (c == null) continue;
      final t = c.text.trim();
      out[f.key] = f.type == FType.number ? (t.isEmpty ? null : num.tryParse(t)) : t;
    }
    return out;
  }

  bool _shown(F f) => f.visible == null || f.visible!(_values);

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final vals = _values;
    for (final f in widget.fields) {
      if (!f.required || !_shown(f)) continue;
      final v = vals[f.key];
      if (v == null || (v is String && v.isEmpty)) {
        setState(() => _error = '${f.label} is required');
        return;
      }
    }
    for (final f in widget.fields) {
      if (f.type == FType.number && _ctrls[f.key]!.text.trim().isNotEmpty && vals[f.key] == null) {
        setState(() => _error = '${f.label} must be a number');
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit(vals);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errText(e, 'Save failed'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate(F f) async {
    final cur = dateOf(_v[f.key]) ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null || !mounted) return;
    if (f.type == FType.date) {
      setState(() => _v[f.key] = DateFormat('yyyy-MM-dd').format(d));
      return;
    }
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(cur));
    if (t == null) return;
    setState(() => _v[f.key] = DateTime(d.year, d.month, d.day, t.hour, t.minute).toUtc().toIso8601String());
  }

  Future<void> _pickImage(F f) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 88);
    if (x == null) return;
    setState(() => _uploading.add(f.key));
    try {
      final r = await Api.upload(f.uploadPath!, File(x.path));
      final url = r['url'] ?? dataOf(r)['url'] ?? dataOf(r)['image_url'];
      if (url == null) throw const ApiException('Upload failed');
      if (mounted) setState(() => _v[f.key] = '$url');
    } catch (e) {
      if (mounted) toast(context, errText(e, 'Upload failed'), error: true);
    } finally {
      if (mounted) setState(() => _uploading.remove(f.key));
    }
  }

  Widget _field(F f) {
    final label = f.required ? '${f.label} *' : f.label;
    switch (f.type) {
      case FType.note:
        return Text(f.label, style: const TextStyle(color: C.muted, fontSize: 12.5, height: 1.4));
      case FType.text || FType.multiline || FType.number || FType.password:
        return TextField(
          controller: _ctrls[f.key],
          maxLines: f.type == FType.multiline ? 5 : 1,
          minLines: f.type == FType.multiline ? 3 : 1,
          obscureText: f.type == FType.password,
          keyboardType: f.type == FType.number ? TextInputType.numberWithOptions(decimal: f.decimal) : null,
          inputFormatters: f.type == FType.number ? [FilteringTextInputFormatter.allow(RegExp(f.decimal ? r'[0-9.]' : r'[0-9]'))] : null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, hintText: f.hint, alignLabelWithHint: f.type == FType.multiline),
        );
      case FType.select:
        final opts = f.options.any((o) => o.$1 == _v[f.key]) ? f.options : [('${_v[f.key]}', '${_v[f.key]}'), ...f.options];
        return DropdownButtonFormField<String>(
          initialValue: '${_v[f.key] ?? ''}'.isEmpty && !opts.any((o) => o.$1 == '') ? null : '${_v[f.key] ?? ''}',
          isExpanded: true,
          dropdownColor: C.card,
          decoration: InputDecoration(labelText: label, helperText: f.hint),
          items: [for (final o in opts) DropdownMenuItem(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _v[f.key] = v ?? ''),
        );
      case FType.toggle:
        return Material(
          color: C.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: C.border)),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            value: _v[f.key] == true,
            onChanged: (v) => setState(() => _v[f.key] = v),
            title: Text(f.label, style: const TextStyle(fontSize: 14)),
            subtitle: f.hint == null ? null : Text(f.hint!, style: const TextStyle(color: C.muted, fontSize: 12)),
          ),
        );
      case FType.date || FType.dateTime:
        final v = _v[f.key];
        return InkWell(
          onTap: () => _pickDate(f),
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              helperText: f.hint,
              suffixIcon: v == null
                  ? const Icon(Icons.event, size: 18, color: C.muted)
                  : IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _v[f.key] = null)),
            ),
            child: Text(v == null ? 'Not set' : (f.type == FType.date ? fmtDate(v) : fmtDateTime(v)),
                style: TextStyle(color: v == null ? C.muted : C.text)),
          ),
        );
      case FType.multi:
        final sel = (_v[f.key] as List<String>);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: C.text2, fontSize: 13)),
          if (f.hint != null) Text(f.hint!, style: const TextStyle(color: C.muted, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final o in f.options)
              FilterChip(
                label: Text(o.$2),
                selected: sel.contains(o.$1),
                onSelected: (on) => setState(() => on ? sel.add(o.$1) : sel.remove(o.$1)),
                selectedColor: C.orange.withValues(alpha: 0.18),
                checkmarkColor: C.orange,
                side: BorderSide(color: sel.contains(o.$1) ? C.orange : C.border),
                backgroundColor: C.card,
              ),
          ]),
        ]);
      case FType.image:
        final url = _v[f.key] as String?;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: C.text2, fontSize: 13)),
          const SizedBox(height: 8),
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 120,
                height: 72,
                color: C.surfaceLight,
                child: url == null || url.isEmpty
                    ? const Icon(Icons.image_outlined, color: C.muted)
                    : CachedNetworkImage(imageUrl: mediaUrl(url), fit: BoxFit.cover, errorWidget: (_, _, _) => const Icon(Icons.broken_image, color: C.muted)),
              ),
            ),
            const SizedBox(width: 12),
            if (_uploading.contains(f.key))
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: C.orange))
            else
              OutlinedButton.icon(onPressed: () => _pickImage(f), icon: const Icon(Icons.upload, size: 16), label: Text(url == null ? 'Upload' : 'Change')),
          ]),
          if (f.hint != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(f.hint!, style: const TextStyle(color: C.muted, fontSize: 12))),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.fields.where(_shown).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            for (final f in shown) Padding(padding: const EdgeInsets.only(bottom: 14), child: _field(f)),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: const TextStyle(color: C.error, fontWeight: FontWeight.w600)),
              ),
            ElevatedButton(
              onPressed: _saving || _uploading.isNotEmpty ? null : _submit,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : Text(widget.submitLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// Absolute URL for a media path the server stored relative ("/uploads/…").
String mediaUrl(String v) => v.startsWith('http') ? v : '${Api.host}${v.startsWith('/') ? '' : '/'}$v';
