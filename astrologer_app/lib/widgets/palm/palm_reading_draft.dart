import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/api_service.dart';
import '../../services/chat_crypto.dart';
import 'palm_widgets.dart';

/// Opens a draft palm reading for the palm photos a user sent.
///
/// The photos are decrypted on this device and sent to our server only now,
/// because the astrologer asked for a draft. The astrologer reads the draft,
/// edits it, then copies it or drops it into the message box ([onUse]); nothing
/// reaches the user until the astrologer sends it.
Future<void> showPalmReadingDraft(
  BuildContext context, {
  required List<Map<String, dynamic>> hands,
  String? userName,
  void Function(String text)? onUse,
}) {
  return Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PalmReadingDraftScreen(hands: hands, userName: userName, onUse: onUse),
  ));
}

class PalmReadingDraftScreen extends StatefulWidget {
  final List<Map<String, dynamic>> hands; // [{'side', 'i'}] as in the chat message
  final String? userName;
  final void Function(String text)? onUse;

  /// Swapped in tests; defaults to decrypting the chat photo.
  final Future<Uint8List> Function(Map<String, dynamic> imagePayload)? loadImage;

  const PalmReadingDraftScreen({super.key, required this.hands, this.userName, this.onUse, this.loadImage});

  @override
  State<PalmReadingDraftScreen> createState() => _PalmReadingDraftScreenState();
}

class _PalmReadingDraftScreenState extends State<PalmReadingDraftScreen> {
  final _text = TextEditingController();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final images = <Map<String, String>>[];
      for (final h in widget.hands.take(2)) {
        final payload = Map<String, dynamic>.from(h['i'] as Map);
        final bytes = await (widget.loadImage ?? ChatCrypto.loadImage)(payload);
        final sized = await _shrink(bytes, '${payload['m'] ?? 'image/jpeg'}');
        images.add({'side': '${h['side'] ?? ''}', 'mime': sized.mime, 'data': base64Encode(sized.bytes)});
      }
      final first = (widget.userName ?? '').trim().split(' ').first;
      final text = await ApiService.palmReadingDraft(images, name: first.isEmpty ? null : first);
      if (!mounted) return;
      _text.text = text;
      setState(() => _loading = false);
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _error = 'Could not prepare the palm reading. Please try again.'; });
    }
  }

  /// Large photos are scaled down (longest side 1280 px) so the upload stays small.
  static Future<({Uint8List bytes, String mime})> _shrink(Uint8List bytes, String mime) async {
    if (bytes.length <= 1500 * 1024) return (bytes: bytes, mime: mime);
    try {
      final probe = await ui.instantiateImageCodec(bytes);
      final frame = await probe.getNextFrame();
      final w = frame.image.width, h = frame.image.height;
      frame.image.dispose();
      final landscape = w >= h;
      final codec = await ui.instantiateImageCodec(bytes,
          targetWidth: landscape ? (w > 1280 ? 1280 : null) : null, targetHeight: landscape ? null : (h > 1280 ? 1280 : null));
      final img = (await codec.getNextFrame()).image;
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      if (png == null) return (bytes: bytes, mime: mime);
      return (bytes: png.buffer.asUint8List(), mime: 'image/png');
    } catch (_) {
      return (bytes: bytes, mime: mime);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text.text.trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Palm reading copied')));
  }

  void _use() {
    widget.onUse?.call(_text.text.trim());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = !_loading && _error == null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Palm reading draft'),
        actions: [
          if (ready) IconButton(tooltip: 'Write again', icon: const Icon(Icons.refresh), onPressed: _generate),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircularProgressIndicator(color: palmAccent),
                  const SizedBox(height: 16),
                  Text('Reading the palm${widget.hands.length > 1 ? 's' : ''}…', style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  Text('This takes about 15 seconds', style: theme.textTheme.bodySmall),
                ]),
              )
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const PalmIcon(left: false, size: 40),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(onPressed: _generate, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                      ]),
                    ),
                  )
                : Column(children: [
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palmAccent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.info_outline, size: 18, color: palmAccent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'A starting point for your reading. Check it against the photos, edit it in your own words, then send it.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ]),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: TextField(
                          key: const Key('palm-draft-text'),
                          controller: _text,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          style: const TextStyle(fontSize: 15, height: 1.45),
                          decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.all(12)),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(onPressed: _copy, icon: const Icon(Icons.copy, size: 18), label: const Text('Copy')),
                        ),
                        if (widget.onUse != null) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: palmAccent),
                              onPressed: _use,
                              icon: const Icon(Icons.edit_note, size: 20),
                              label: const Text('Use in message'),
                            ),
                          ),
                        ],
                      ]),
                    ),
                  ]),
      ),
    );
  }
}
