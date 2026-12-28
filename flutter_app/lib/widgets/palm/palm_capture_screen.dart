// User side of palmistry in chat: a guided screen per hand (outline, tips), the camera,
// then retake or use the photo. Resolves to [{side, file}] via Navigator.pop, or null.
// The photos are sent by chat_screen.dart as one encrypted {'t':'palm'} message.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'palm_widgets.dart';

class PalmPhoto {
  final String side;
  final XFile file;
  const PalmPhoto(this.side, this.file);
}

class PalmCaptureScreen extends StatefulWidget {
  final List<String> sides; // 'left' / 'right'
  const PalmCaptureScreen({super.key, required this.sides});

  static Future<List<PalmPhoto>?> open(BuildContext context, {String? requested}) =>
      Navigator.of(context).push<List<PalmPhoto>>(MaterialPageRoute(builder: (_) => PalmCaptureScreen(sides: palmSides(requested))));

  @override
  State<PalmCaptureScreen> createState() => _PalmCaptureScreenState();
}

class _PalmCaptureScreenState extends State<PalmCaptureScreen> {
  static const _tips = [
    (Icons.wb_sunny_outlined, 'Good, even light', 'Near a window or under a bright light. No flash.'),
    (Icons.front_hand_outlined, 'Palm open and flat', 'Fingers relaxed and slightly apart.'),
    (Icons.crop_free_rounded, 'Whole hand in the frame', 'From the fingertips to the wrist.'),
    (Icons.straighten_rounded, 'Phone straight above', 'Hold it about 25–30 cm away, parallel to the palm.'),
  ];

  int _step = 0;
  final Map<String, XFile> _photos = {};
  bool _picking = false;

  String get _side => widget.sides[_step];

  Future<void> _take(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final f = await ImagePicker().pickImage(source: source, preferredCameraDevice: CameraDevice.rear, imageQuality: 88, maxWidth: 2000);
      if (f != null && mounted) setState(() => _photos[_side] = f);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _next() {
    if (_step < widget.sides.length - 1) {
      setState(() => _step++);
    } else {
      Navigator.of(context).pop([for (final s in widget.sides) if (_photos[s] != null) PalmPhoto(s, _photos[s]!)]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = _side == 'left';
    final photo = _photos[_side];
    final last = _step == widget.sides.length - 1;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.sides.length > 1 ? '${palmSideLabel(_side)} · ${_step + 1} of ${widget.sides.length}' : palmSideLabel(_side)),
        leading: _step > 0 ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _step--)) : null,
      ),
      body: SafeArea(child: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 12), children: [
          AspectRatio(
            aspectRatio: 4 / 5,
            child: Container(
              decoration: BoxDecoration(
                color: palmAccent.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: palmAccent.withValues(alpha: 0.35), width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: photo != null
                  ? Image.file(File(photo.path), fit: BoxFit.cover)
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      PalmIcon(left: left, size: 150, color: palmAccent.withValues(alpha: 0.55)),
                      const SizedBox(height: 14),
                      Text('Your ${left ? 'LEFT' : 'RIGHT'} hand, palm facing the camera',
                          textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, color: palmAccent)),
                    ]),
            ),
          ),
          const SizedBox(height: 16),
          if (photo == null)
            for (final t in _tips)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(t.$1, size: 20, color: palmAccent),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(t.$3, style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.65), fontSize: 13)),
                  ])),
                ]),
              )
          else
            Text('Check that all the lines on the palm are sharp and clearly visible. If not, retake it.',
                textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.7))),
        ])),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: photo == null
              ? Column(children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: palmAccent, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50)),
                    onPressed: _picking ? null : () => _take(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Open camera'),
                  ),
                  TextButton(onPressed: _picking ? null : () => _take(ImageSource.gallery), child: const Text('Choose from gallery')),
                ])
              : Row(children: [
                  Expanded(child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    onPressed: _picking ? null : () => setState(() => _photos.remove(_side)),
                    child: const Text('Retake'),
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: palmAccent, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50)),
                    onPressed: _next,
                    child: Text(last ? 'Send ${_photos.length == 1 ? 'photo' : 'photos'}' : 'Next hand'),
                  )),
                ]),
        ),
      ])),
    );
  }
}
