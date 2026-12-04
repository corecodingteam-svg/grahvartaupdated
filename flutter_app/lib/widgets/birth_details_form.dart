import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Birth details for a consultation (name, gender, date/time/place of birth; age is shown).
/// The place is picked from a search list so its location is known — that is what lets the
/// astrologer open the full kundli. The last details entered are remembered on the device.
class BirthDetailsController {
  String name = '';
  String? gender;
  DateTime? dob;
  TimeOfDay? tob;
  bool timeUnknown = false;
  String place = '';
  Map<String, dynamic>? placeHit; // {label, lat, lon, tz}

  static const _prefsKey = 'last_birth_details';

  int? get age {
    if (dob == null) return null;
    final now = DateTime.now();
    var a = now.year - dob!.year;
    if (now.month < dob!.month || (now.month == dob!.month && now.day < dob!.day)) a--;
    return a;
  }

  String? validate() {
    if (name.trim().isEmpty) return 'Please enter the name';
    if (dob == null) return 'Please choose the date of birth';
    if (!timeUnknown && tob == null) return 'Please choose the time of birth, or tick "I don\'t know"';
    if (place.trim().isEmpty) return 'Please enter the place of birth';
    return null;
  }

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        if (gender != null) 'gender': gender,
        'dob': dob == null ? null : '${dob!.year.toString().padLeft(4, '0')}-${dob!.month.toString().padLeft(2, '0')}-${dob!.day.toString().padLeft(2, '0')}',
        'tob': timeUnknown || tob == null ? null : '${tob!.hour.toString().padLeft(2, '0')}:${tob!.minute.toString().padLeft(2, '0')}',
        'place': place.trim(),
        if (placeHit != null && placeHit!['label'] == place) ...{'lat': placeHit!['lat'], 'lon': placeHit!['lon'], 'tz': placeHit!['tz']},
      };

  Future<void> remember() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_prefsKey, jsonEncode({...toJson(), 'time_unknown': timeUnknown}));
  }

  /// Last details used, else the signed-in user's profile.
  Future<void> load({String? profileName, String? profileDob, String? profileTob, String? profilePlace}) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_prefsKey);
    Map<String, dynamic>? last;
    try { last = raw == null ? null : Map<String, dynamic>.from(jsonDecode(raw) as Map); } catch (_) {}
    name = (last?['name'] as String?) ?? profileName ?? '';
    gender = last?['gender'] as String?;
    dob = DateTime.tryParse((last?['dob'] as String?) ?? profileDob ?? '');
    final t = (last?['tob'] as String?) ?? profileTob;
    if (t != null && RegExp(r'^\d{2}:\d{2}').hasMatch(t)) tob = TimeOfDay(hour: int.parse(t.substring(0, 2)), minute: int.parse(t.substring(3, 5)));
    // From the profile alone: a date and place without a time means the user said "I don't know"
    timeUnknown = last != null ? last['time_unknown'] == true : (tob == null && dob != null && (profilePlace ?? '').isNotEmpty);
    place = (last?['place'] as String?) ?? profilePlace ?? '';
    if (last?['lat'] != null) placeHit = {'label': last!['place'], 'lat': last['lat'], 'lon': last['lon'], 'tz': last['tz']};
  }
}

class BirthDetailsForm extends StatefulWidget {
  final BirthDetailsController controller;
  final String title;
  const BirthDetailsForm({super.key, required this.controller, this.title = 'Birth details'});

  @override
  State<BirthDetailsForm> createState() => _BirthDetailsFormState();
}

class _BirthDetailsFormState extends State<BirthDetailsForm> {
  late final TextEditingController _name = TextEditingController(text: widget.controller.name);
  late final TextEditingController _place = TextEditingController(text: widget.controller.place);
  List<dynamic> _hits = [];
  Timer? _debounce;
  bool _searching = false;

  BirthDetailsController get c => widget.controller;

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _place.dispose();
    super.dispose();
  }

  void _search(String q) {
    c.place = q;
    _debounce?.cancel();
    if (q.trim().length < 2) { setState(() => _hits = []); return; }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _searching = true);
      try {
        final list = await ApiService.searchPlaces(q.trim());
        if (mounted && _place.text == q) setState(() => _hits = list);
      } catch (_) {
        if (mounted) setState(() => _hits = []);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: c.dob ?? DateTime(now.year - 25, 1, 1),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (d != null) setState(() => c.dob = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: c.tob ?? const TimeOfDay(hour: 12, minute: 0), helpText: 'Time of birth');
    if (t != null) setState(() { c.tob = t; c.timeUnknown = false; });
  }

  Widget _tile(IconData icon, String label, String? value, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon, color: context.clr.txtMuted), isDense: true),
          child: Text(value ?? 'Choose', style: TextStyle(color: value == null ? context.clr.txtMuted : context.clr.txtPrimary)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final dobText = c.dob == null ? null : '${c.dob!.day} ${months[c.dob!.month]} ${c.dob!.year}${c.age != null ? '  ·  Age ${c.age}' : ''}';
    final located = c.placeHit != null && c.placeHit!['label'] == c.place;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.title, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.medium, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      TextField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        style: TextStyle(color: context.clr.txtPrimary),
        decoration: InputDecoration(labelText: 'Name', prefixIcon: Icon(Icons.person_outline, color: context.clr.txtMuted), isDense: true),
        onChanged: (v) => c.name = v,
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, children: [
        for (final g in const [['male', 'Male'], ['female', 'Female'], ['other', 'Other']])
          ChoiceChip(
            label: Text(g[1]),
            selected: c.gender == g[0],
            onSelected: (_) => setState(() => c.gender = c.gender == g[0] ? null : g[0]),
          ),
      ]),
      const SizedBox(height: 10),
      _tile(Icons.cake_outlined, 'Date of birth', dobText, _pickDate),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _tile(Icons.schedule, 'Time of birth', c.timeUnknown ? 'Not known' : c.tob?.format(context), _pickTime)),
        const SizedBox(width: 8),
        Column(children: [
          Checkbox(value: c.timeUnknown, onChanged: (v) => setState(() { c.timeUnknown = v ?? false; if (c.timeUnknown) c.tob = null; })),
          Text("I don't know", style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
        ]),
      ]),
      const SizedBox(height: 10),
      TextField(
        controller: _place,
        style: TextStyle(color: context.clr.txtPrimary),
        decoration: InputDecoration(
          labelText: 'Place of birth',
          hintText: 'Start typing a city, then pick it',
          prefixIcon: Icon(Icons.location_on_outlined, color: context.clr.txtMuted),
          suffixIcon: _searching
              ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
              : located ? Icon(Icons.check_circle, color: context.clr.success) : null,
          isDense: true,
        ),
        onChanged: _search,
      ),
      if (_hits.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 4),
          constraints: const BoxConstraints(maxHeight: 200),
          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.border)),
          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            for (final h in _hits)
              ListTile(
                dense: true,
                leading: Icon(Icons.place, color: context.clr.accent, size: 18),
                title: Text(h['label'] as String? ?? h['name'] as String? ?? '', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary)),
                onTap: () {
                  final label = h['label'] as String? ?? h['name'] as String;
                  setState(() {
                    c.place = label;
                    c.placeHit = {'label': label, 'lat': h['lat'], 'lon': h['lon'], 'tz': h['tz']};
                    _place.text = label;
                    _hits = [];
                  });
                  FocusScope.of(context).unfocus();
                },
              ),
          ]),
        ),
      if (!located && c.place.trim().isNotEmpty && _hits.isEmpty && !_searching)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Pick the place from the list so the astrologer can open your full kundli.', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
        ),
    ]);
  }
}
