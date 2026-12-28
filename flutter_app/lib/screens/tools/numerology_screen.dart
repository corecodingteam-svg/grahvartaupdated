import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'tools_common.dart';

/// Numerology: Life Path (from the birth date) and Destiny (from the name),
/// worked out the Pythagorean way, the same as the website. The personal
/// reading comes from grahvarta.com; if it can't be loaded the numbers and a
/// short built-in meaning are still shown.
class NumerologyScreen extends StatefulWidget {
  const NumerologyScreen({super.key});
  @override
  State<NumerologyScreen> createState() => _NumerologyScreenState();
}

const _letters = {
  'a': 1, 'j': 1, 's': 1, 'b': 2, 'k': 2, 't': 2, 'c': 3, 'l': 3, 'u': 3,
  'd': 4, 'm': 4, 'v': 4, 'e': 5, 'n': 5, 'w': 5, 'f': 6, 'o': 6, 'x': 6,
  'g': 7, 'p': 7, 'y': 7, 'h': 8, 'q': 8, 'z': 8, 'i': 9, 'r': 9,
};

int _reduce(int n) {
  while (n > 9 && n != 11 && n != 22 && n != 33) {
    n = '$n'.split('').fold(0, (s, d) => s + int.parse(d));
  }
  return n;
}

int lifePathNumber(DateTime dob) {
  final digits = '${dob.year}${dob.month.toString().padLeft(2, '0')}${dob.day.toString().padLeft(2, '0')}';
  return _reduce(digits.split('').fold(0, (s, d) => s + int.parse(d)));
}

int destinyNumber(String name) => _reduce(name.toLowerCase().split('').fold(0, (s, ch) => s + (_letters[ch] ?? 0)));

const _meanings = {
  1: 'The leader: independent, driven and original. You do best when you take the first step yourself.',
  2: 'The peacemaker: gentle, patient and intuitive. Partnerships and harmony bring out your best.',
  3: 'The communicator: creative, expressive and warm. Words, art and people light you up.',
  4: 'The builder: steady, practical and loyal. Hard work and good foundations are your strength.',
  5: 'The free spirit: curious, adaptable and adventurous. Change and new experiences help you grow.',
  6: 'The nurturer: caring, responsible and family-minded. You find meaning in looking after others.',
  7: 'The seeker: thoughtful, spiritual and analytical. Quiet reflection brings your deepest answers.',
  8: 'The achiever: ambitious, capable and goal-focused. Success and material growth come through discipline.',
  9: 'The humanitarian: generous, wise and compassionate. Serving a bigger purpose fulfils you.',
  11: 'Master number 11, the intuitive: inspired and sensitive, with a gift for guiding others.',
  22: 'Master number 22, the master builder: big visions turned into lasting, practical results.',
  33: 'Master number 33, the master teacher: deep compassion and a calling to uplift others.',
};

class _NumerologyScreenState extends State<NumerologyScreen> {
  final _name = TextEditingController();
  DateTime? _dob;
  bool _busy = false;
  Map<String, dynamic>? _result;
  bool _readingFailed = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _dobText => _dob == null
      ? 'Select your date of birth'
      : '${_dob!.day.toString().padLeft(2, '0')}/${_dob!.month.toString().padLeft(2, '0')}/${_dob!.year}';

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 25),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (d != null) setState(() => _dob = d);
  }

  Future<void> _calculate() async {
    final name = _name.text.trim();
    if (name.isEmpty || _dob == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter your full name and date of birth')));
      return;
    }
    FocusScope.of(context).unfocus();
    final dob = '${_dob!.year}-${_dob!.month.toString().padLeft(2, '0')}-${_dob!.day.toString().padLeft(2, '0')}';
    setState(() {
      _busy = true;
      _readingFailed = false;
      _result = {'lifePath': lifePathNumber(_dob!), 'destiny': destinyNumber(name)};
    });
    try {
      final data = await ToolsApi.post('numerology', {'name': name, 'dob': dob});
      if (mounted) setState(() => _result = {..._result!, ...data});
    } on ToolsApiError {
      if (mounted) setState(() => _readingFailed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return ToolScaffold(title: 'Numerology', children: [
      ToolIntro(
        icon: Icons.pin_rounded,
        color: context.clr.video,
        text: 'Your Life Path number comes from your date of birth, and your Destiny number from the letters of your name.',
      ),
      ToolCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ToolLabel('Full name'),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: toolInput(context, 'e.g. Priya Sharma')),
          const SizedBox(height: 12),
          const ToolLabel('Date of birth'),
          InkWell(
            onTap: _pickDob,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: toolInput(context, '').copyWith(suffixIcon: Icon(Icons.calendar_today_rounded, size: 18, color: context.clr.txtMuted)),
              child: Text(_dobText, style: TextStyle(color: _dob == null ? context.clr.txtMuted : context.clr.txtPrimary, fontSize: AppFontSize.body)),
            ),
          ),
          const SizedBox(height: 16),
          ToolButton(label: 'Calculate my numbers', onPressed: _calculate, busy: _busy, icon: Icons.auto_awesome_rounded),
        ]),
      ),
      if (r != null) ...[
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _numberTile('Life Path', r['lifePath'], toolText(r['lifePathMeaning']))),
          const SizedBox(width: 12),
          Expanded(child: _numberTile('Destiny', r['destiny'], toolText(r['destinyMeaning']))),
        ]),
        if (_extras(r).isNotEmpty) ...[
          const SizedBox(height: 12),
          ToolCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final e in _extras(r))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Expanded(child: Text(e.$1, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary))),
                    Text(e.$2, style: TextStyle(color: context.clr.accentAlt, fontWeight: FontWeight.w700, fontSize: AppFontSize.secondary)),
                  ]),
                ),
              if (toolText(r['advice']).isNotEmpty) ...[
                Divider(color: context.clr.divider, height: 20),
                Text.rich(toolSparkle(toolText(r['advice']), context.clr.accentAlt), style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary, height: 1.4)),
              ],
            ]),
          ),
        ],
        if (_readingFailed) ...[
          const SizedBox(height: 10),
          Text('Your detailed personal reading couldn’t be loaded right now, so the general meaning of each number is shown.',
              style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, height: 1.4)),
        ],
        const SizedBox(height: 16),
        const TalkToAstrologerButton(filled: true),
      ],
    ]);
  }

  List<(String, String)> _extras(Map<String, dynamic> r) => [
        if (toolText(r['luckyColor']).isNotEmpty) ('Lucky colour', toolText(r['luckyColor'])),
        if (toolText(r['luckyDay']).isNotEmpty) ('Lucky day', toolText(r['luckyDay'])),
        if (toolStrings(r['compatibleNumbers']).isNotEmpty) ('Compatible numbers', toolStrings(r['compatibleNumbers']).join(', ')),
      ];

  Widget _numberTile(String label, Object? n, String meaning) {
    final num = n is int ? n : int.tryParse('$n') ?? 0;
    final text = meaning.isNotEmpty ? meaning : (_busy ? 'Reading your number…' : _meanings[num] ?? '');
    return ToolCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, fontWeight: FontWeight.w600)),
        Text('$num', style: TextStyle(color: context.clr.accent, fontSize: 36, fontWeight: FontWeight.w800, height: 1.2)),
        const SizedBox(height: 4),
        Text(text, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.caption, height: 1.4)),
      ]),
    );
  }
}
