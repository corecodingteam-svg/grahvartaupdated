import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shimmer/shimmer.dart';
import '../../cubits/chat_cubit.dart';
import '../../services/socket_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/secure_chat_notice.dart';
import '../../widgets/chat_pin_sheet.dart';
import '../../widgets/encrypted_image.dart';
import '../../services/chat_tools_service.dart';
import '../../providers/auth_provider.dart';
import '../../services/sound_service.dart';
import '../../utils/block_user.dart';
import '../../utils/contact_filter.dart';
import '../kundli/kundli_view_screen.dart';
import '../../widgets/client_tools.dart';
import '../../widgets/tarot/tarot_widgets.dart';
import '../../widgets/tarot/tarot_draw_screen.dart';
import '../../widgets/palm/palm_widgets.dart';
import '../../widgets/palm/palm_reading_draft.dart';

class AstrologerChatScreen extends StatefulWidget {
  final String consultationId;
  final String userName;
  final String? userId;

  const AstrologerChatScreen({super.key, required this.consultationId, required this.userName, this.userId});

  @override
  State<AstrologerChatScreen> createState() => _AstrologerChatScreenState();
}

class _AstrologerChatScreenState extends State<AstrologerChatScreen> {
  bool _prepaid = false; // an advance (already paid) session: no per-minute earnings
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  late final ChatCubit _cubit;
  CameraDevice _cameraDevice = CameraDevice.front;

  @override
  void initState() {
    super.initState();
    _cubit = ChatCubit(consultationId: widget.consultationId, userId: widget.userId);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  /// Chats are end-to-end encrypted: make sure this device has the chat key
  /// (asking for the chat PIN if needed) before loading and sending messages.
  Future<void> _start() async {
    final ok = await ensureChatUnlocked(context);
    if (!mounted) return;
    if (!ok) {
      Navigator.of(context).pop();
      return;
    }
    _setupSocket();
    await _cubit.loadHistory();
    if (mounted) setState(() {});
    _scrollBottom();
    _sendWelcomeIfNeeded();
  }

  /// Sends the astrologer's saved welcome message once, as soon as the chat
  /// starts (Settings → Welcome & remedies).
  Future<void> _sendWelcomeIfNeeded() async {
    try {
      final tools = await ChatToolsService.instance.load();
      if (!mounted || !tools.welcomeEnabled || tools.welcomeMessage.trim().isEmpty) return;
      if (_cubit.state.isEnded || _cubit.astrologerHasSpoken) return;
      final astroName = context.read<AuthProvider>().astrologerProfile?.displayName ?? '';
      final text = ChatToolsService.fillWelcome(tools.welcomeMessage, userName: widget.userName, astrologerName: astroName);
      if (ContactFilter.detect(text).isNotEmpty) return; // never auto-send contact details
      _cubit.sendTextMessage(text);
      _scrollBottom();
    } catch (_) {}
  }

  /// Remedy picker: tap a saved remedy to send it to the user.
  Future<void> _showRemedies() async {
    if (_cubit.state.isEnded) return;
    List<Remedy> remedies;
    try {
      remedies = (await ChatToolsService.instance.load(force: true)).remedies;
    } catch (e) {
      _showRuleSnack('Could not load remedies: $e');
      return;
    }
    if (!mounted) return;
    final picked = await showModalBottomSheet<Remedy>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.clr.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text('Send a remedy', style: TextStyle(color: ctx.clr.txtPrimary, fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text('Tap one to send it to ${widget.userName}.', style: TextStyle(color: ctx.clr.txtMuted, fontSize: AppFontSize.caption)),
            ),
            if (remedies.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Text('No saved remedies yet. Add them in Profile → Settings → Welcome & remedies.',
                    style: TextStyle(color: ctx.clr.txtSecondary, height: 1.4)),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  itemCount: remedies.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final r = remedies[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(ctx, r),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: ctx.clr.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: ctx.clr.border)),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.title, style: TextStyle(color: ctx.clr.txtPrimary, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text(r.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: ctx.clr.txtMuted, fontSize: AppFontSize.caption, height: 1.35)),
                          ])),
                          const SizedBox(width: 8),
                          Icon(Icons.send_rounded, color: ctx.clr.accent, size: 20),
                        ]),
                      ),
                    );
                  },
                ),
              ),
          ]),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final text = '🌿 ${picked.title}\n\n${picked.body}';
    final detected = ContactFilter.detect(text);
    if (detected.isNotEmpty) {
      _showRuleSnack(ContactFilter.blockedMessage(detected));
      return;
    }
    _cubit.sendTextMessage(text);
    _scrollBottom();
  }

  @override
  void dispose() {
    SocketService.instance.off('new_message');
    SocketService.instance.off('billing_tick');
    SocketService.instance.off('peer_typing');
    SocketService.instance.off('consultation_ended');
    SocketService.instance.off('message_blocked');
    SocketService.instance.off('e2e_key_stale');
    _ctrl.dispose();
    _scroll.dispose();
    _cubit.close();
    super.dispose();
  }

  void _setupSocket() {
    final socket = SocketService.instance;
    socket.joinConsultation(widget.consultationId);
    socket.on('new_message', (data) {
      if (!mounted) return;
      final msg = Map<String, dynamic>.from(data as Map);
      if (msg['sender_type'] == 'astrologer') return;
      final normalized = {...msg, 'type': msg['message_type'] ?? msg['type'] ?? 'text'};
      _cubit.addMessage(normalized);
      SoundService.instance.playMessage(); // Settings → Sounds & vibration
      _scrollBottom();
    });
    socket.on('billing_tick', (data) {
      if (data is Map && data['prepaid'] == true) _prepaid = true; // booked session: paid upfront
      if (!mounted) return;
      final d = Map<String, dynamic>.from(data as Map);
      _cubit.updateBillingTick(d['seconds'] ?? _cubit.state.elapsed);
    });
    socket.on('peer_typing', (data) {
      if (!mounted) return;
      _cubit.setPeerTyping((data as Map)['is_typing'] == true);
    });
    socket.on('e2e_key_stale', (_) async {
      await _cubit.onKeyStale();
      if (mounted) setState(() {});
    });
    socket.on('message_blocked', (data) {
      if (!mounted) return;
      _showRuleSnack((data is Map ? data['message'] : null) as String? ?? 'Message not sent.');
    });
    socket.on('consultation_ended', (data) {
      if (!mounted) return;
      if (data is Map && data['consultation_id'] != null && data['consultation_id'] != widget.consultationId) return;
      final alreadyEnded = _cubit.state.isEnded;
      _cubit.setEnded();
      if (!alreadyEnded) {
        final d = Map<String, dynamic>.from(data as Map);
        _showEndDialog(d);
        Future.delayed(const Duration(seconds: 6), () {
          if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        });
      }
    });
  }

  void _showEndDialog(Map<String, dynamic> data) {
    final duration = data['duration'] ?? _cubit.state.elapsed;
    final total = double.tryParse(data['total_amount']?.toString() ?? '0') ?? 0;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: context.clr.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Session Ended', style: TextStyle(color: context.clr.txtPrimary)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.check_circle_outline, color: context.clr.success, size: 48),
          const SizedBox(height: 12),
          Text('Duration: ${_formatTime(duration is int ? duration : (duration as num).toInt())}',
              style: TextStyle(color: context.clr.txtSecondary)),
          const SizedBox(height: 4),
          // Booked (prepaid) session: the earning is the booking's share, added when it completes
          Text(_prepaid ? 'Prepaid booking — your earning is added when the booking completes' : 'Earned: ₹${(total * 0.8).toStringAsFixed(2)}',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.clr.success, fontSize: _prepaid ? AppFontSize.body : AppFontSize.subsection, fontWeight: FontWeight.bold)),
        ]),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _scrollBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  void _showRuleSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), backgroundColor: context.clr.error, duration: const Duration(seconds: 4)));
  }

  Future<void> _blockUser() async {
    final userId = widget.userId;
    if (userId == null) return;
    final blocked = await confirmAndBlockUser(context, userId: userId, userName: widget.userName);
    if (blocked && mounted && !_cubit.state.isEnded) {
      _cubit.setEnded();
      SocketService.instance.astrologerEndConsultation(widget.consultationId);
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      });
    }
  }

  void _sendMessage() {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _cubit.state.isEnded) return;
    // Phone numbers / email addresses may not be shared in chat
    final detected = ContactFilter.detect(text);
    if (detected.isNotEmpty) {
      _showRuleSnack(ContactFilter.blockedMessage(detected));
      // The server can't read encrypted chats, so the app reports the attempt itself
      SocketService.instance.emit('report_blocked_message', {'consultation_id': widget.consultationId, 'detected': detected, 'content': text});
      return;
    }
    _cubit.sendTextMessage(text);
    _ctrl.clear();
    _scrollBottom();
  }

  Future<void> _askPalm() async {
    if (_cubit.state.isEnded) return;
    final sides = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Which palm?', style: TextStyle(fontSize: AppFontSize.large, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          for (final o in const [('both', 'Both palms', 'Left and right hand'), ('right', 'Right palm', ''), ('left', 'Left palm', '')])
            ListTile(
              leading: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final s in palmSides(o.$1)) PalmIcon(left: s == 'left', size: 24),
              ]),
              title: Text(o.$2),
              subtitle: o.$3.isEmpty ? null : Text(o.$3),
              onTap: () => Navigator.pop(ctx, o.$1),
            ),
        ]),
      )),
    );
    if (sides == null || !mounted || _cubit.state.isEnded) return;
    _cubit.sendPalmRequest(sides);
    _scrollBottom();
  }

  Future<void> _drawTarot() async {
    if (_cubit.state.isEnded) return;
    final reading = await TarotDrawScreen.open(context, userName: widget.userName);
    if (reading == null || !mounted || _cubit.state.isEnded) return;
    _cubit.sendTarot(reading);
    _scrollBottom();
  }

  void _showImageOptions() {
    if (_cubit.state.isEnded) return;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2))),
              const Text('Send', style: TextStyle(fontSize: AppFontSize.large, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              ListTile(
                leading: CircleAvatar(backgroundColor: context.clr.accent, child: const Icon(Icons.photo_library, color: Colors.white)),
                title: const Text('Choose from Gallery'),
                onTap: () { Navigator.pop(context); _pickAndSendImage(ImageSource.gallery); },
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: context.clr.accent,
                  child: Icon(_cameraDevice == CameraDevice.front ? Icons.camera_front : Icons.camera_rear, color: Colors.white),
                ),
                title: Text(_cameraDevice == CameraDevice.front ? 'Take Selfie (Front Camera)' : 'Take Photo (Rear Camera)'),
                trailing: IconButton(
                  tooltip: 'Switch Camera',
                  icon: Icon(Icons.switch_camera, color: context.clr.accent),
                  onPressed: () {
                    setSheet(() => _cameraDevice = _cameraDevice == CameraDevice.front ? CameraDevice.rear : CameraDevice.front);
                    setState(() {});
                  },
                ),
                onTap: () { Navigator.pop(context); _pickAndSendImage(ImageSource.camera); },
              ),
              ListTile(
                leading: CircleAvatar(backgroundColor: context.clr.accent, child: const Icon(Icons.front_hand_outlined, color: Colors.white)),
                title: const Text('Ask for palm photos'),
                subtitle: Text('${widget.userName} gets a guided camera for a palm reading'),
                onTap: () { Navigator.pop(context); _askPalm(); },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      preferredCameraDevice: source == ImageSource.camera ? _cameraDevice : CameraDevice.rear,
      imageQuality: 80,
    );
    if (picked == null || !mounted) return;
    await _cubit.uploadAndSendImage(File(picked.path));
    _scrollBottom();
  }

  void _openFullscreen(String url) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => _FullscreenImageScreen(url: url)));
  }

  void _endConsultation() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.clr.card,
        title: Text('End Consultation', style: TextStyle(color: context.clr.txtPrimary)),
        content: Text('Are you sure you want to end this consultation?', style: TextStyle(color: context.clr.txtSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: TextStyle(color: context.clr.txtSecondary))),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              if (!_cubit.state.isEnded) {
                _cubit.setEnded();
                SocketService.instance.astrologerEndConsultation(widget.consultationId);
                Future.delayed(const Duration(milliseconds: 300), () {
                  if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                });
              }
            },
            child: const Text('End'),
          ),
        ],
      ),
    );
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: BlocBuilder<ChatCubit, ChatState>(
        builder: (context, state) {
          return Scaffold(
            appBar: AppBar(
              backgroundColor: context.clr.surface,
              titleSpacing: 0,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.userName.split(' ').map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}').join(' '),
                    style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.bold),
                  ),
                  if (state.elapsed > 0)
                    Text('Duration: ${_formatTime(state.elapsed)}', style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.caption)),
                ],
              ),
              actions: [
                // The client's full kundli from the birth details they shared
                IconButton(
                  tooltip: 'Open Kundli',
                  icon: Icon(Icons.auto_awesome, color: context.clr.accent),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => KundliViewScreen(source: 'consultation', id: widget.consultationId, title: 'Kundli · ${widget.userName}'),
                  )),
                ),
                TextButton.icon(
                  onPressed: _endConsultation,
                  icon: Icon(Icons.call_end, color: context.clr.error, size: 18),
                  label: Text('End', style: TextStyle(color: context.clr.error)),
                ),
                if (widget.userId != null)
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert, color: context.clr.txtPrimary),
                    color: context.clr.card,
                    onSelected: (v) { if (v == 'block') _blockUser(); },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'block',
                        child: Row(children: [
                          Icon(Icons.block, color: context.clr.error, size: 18),
                          const SizedBox(width: 10),
                          Text('Block user', style: TextStyle(color: context.clr.error)),
                        ]),
                      ),
                    ],
                  ),
              ],
            ),
            body: Column(
              children: [
                // What the user sees pinned on top of this chat (code, pooja, product) — tap to change
                if (widget.userId != null) AstroPinnedStrip(userId: widget.userId!, userName: widget.userName),
                Expanded(
                  child: state.isEnded
                      ? Center(child: Text('Session ended', style: TextStyle(color: context.clr.txtMuted)))
                      : state.loading
                      ? _buildShimmer(context)
                      : state.messages.isEmpty
                          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                              SecureChatNotice(endToEnd: _cubit.peerKey != null),
                              Text('No messages yet', style: TextStyle(color: context.clr.txtMuted)),
                            ]))
                          : ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.all(16),
                              itemCount: state.messages.length + 1,
                              itemBuilder: (_, i) {
                                if (i == 0) return SecureChatNotice(endToEnd: _cubit.peerKey != null);
                                final m = state.messages[i - 1];
                                return _AnimatedBubble(
                                  key: ValueKey(m['id'] ?? m['created_at'] ?? i),
                                  child: _buildMessage(context, m),
                                );
                              },
                            ),
                ),
                if (state.isPeerTyping) _buildTypingIndicator(context),
                if (!state.isEnded) _buildInput(context),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildShimmer(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: context.clr.card,
      highlightColor: context.clr.surface,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        itemBuilder: (_, i) {
          final isMe = i % 3 != 0;
          final width = (i % 3 == 0 ? 200.0 : i % 3 == 1 ? 140.0 : 240.0);
          return Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              width: width,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isMe ? 16 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 16),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMessage(BuildContext context, Map<String, dynamic> msg) {
    final senderType = msg['sender_type'] ?? msg['sender_role'] ?? '';
    if (senderType == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(color: context.clr.surface, borderRadius: BorderRadius.circular(20)),
          child: Text(msg['content'] ?? msg['message'] ?? '', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption), textAlign: TextAlign.center),
        )),
      );
    }
    final isMe = senderType == 'astrologer';
    final msgType = msg['type'] ?? 'text';
    final isImage = msgType == 'image';
    final isE2eImage = msgType == 'e2e_image';
    final isUploading = msgType == 'image_uploading';
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isMe ? 16 : 4),
      bottomRight: Radius.circular(isMe ? 4 : 16),
    );

    Widget content;
    if (isUploading) {
      content = Container(
        width: 180, height: 140,
        decoration: BoxDecoration(color: isMe ? context.clr.accent : context.clr.card, borderRadius: borderRadius),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    } else if (msgType == 'palm') {
      content = Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: PalmPhotosCard.fromContent((msg['content'] ?? msg['message'] ?? '') as String, fromMe: isMe,
            onDraft: (hands) => showPalmReadingDraft(context, hands: hands, userName: widget.userName, onUse: (text) {
                  _ctrl.text = text;
                  _ctrl.selection = TextSelection.collapsed(offset: text.length);
                })) ?? const Text('🖐 Palm photos'),
      );
    } else if (msgType == 'palm_req') {
      content = Padding(padding: const EdgeInsets.only(bottom: 8), child: PalmRequestCard(sides: '${msg['content'] ?? msg['message'] ?? 'both'}'));
    } else if (msgType == 'tarot') {
      TarotReading? r;
      try { r = TarotReading.parse(jsonDecode((msg['content'] ?? msg['message'] ?? '') as String)); } catch (_) {}
      content = Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: r == null ? const Text('🔮 Tarot reading') : TarotChatCard(reading: r, fromMe: isMe),
      );
    } else if (isE2eImage) {
      content = EncryptedImage(payloadJson: (msg['content'] ?? msg['message'] ?? '') as String, borderRadius: borderRadius);
    } else if (isImage) {
      final url = msg['content'] ?? msg['message'] ?? '';
      content = GestureDetector(
        onTap: () => _openFullscreen(url),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Image.network(
            url, width: 200, height: 160, fit: BoxFit.cover,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : Container(width: 200, height: 160, color: context.clr.card,
                    child: const Center(child: CircularProgressIndicator(strokeWidth: 2))),
            errorBuilder: (_, __, ___) => Container(
              width: 200, height: 80,
              decoration: BoxDecoration(color: context.clr.card, borderRadius: borderRadius),
              child: Icon(Icons.broken_image, color: context.clr.txtMuted),
            ),
          ),
        ),
      );
    } else {
      content = Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
        decoration: BoxDecoration(color: isMe ? context.clr.accent : context.clr.card, borderRadius: borderRadius),
        child: Text(msg['content'] ?? msg['message'] ?? '', style: TextStyle(color: isMe ? Colors.white : context.clr.txtPrimary, fontSize: AppFontSize.body)),
      );
    }

    final senderName = isMe
        ? 'You'
        : widget.userName.split(' ').map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}').join(' ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: isMe ? 0 : 4, right: isMe ? 4 : 0, bottom: 3),
            child: Text(senderName, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro, fontWeight: FontWeight.w500)),
          ),
          Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: content,
          ),
        ],
      ),
    );
  }

  Widget _buildTypingIndicator(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: context.clr.accent.withValues(alpha: 0.2),
          child: Text(widget.userName[0].toUpperCase(), style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.micro)),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(18)),
          child: Row(children: List.generate(3, (i) => Container(
            margin: EdgeInsets.only(right: i < 2 ? 3 : 0),
            width: 6, height: 6,
            decoration: BoxDecoration(color: context.clr.txtMuted, shape: BoxShape.circle),
          ))),
        ),
      ]),
    );
  }

  Widget _buildInput(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(left: 8, right: 16, top: 12, bottom: MediaQuery.of(context).padding.bottom + 12),
      color: context.clr.surface,
      child: Row(children: [
        IconButton(
          icon: Icon(Icons.add_circle_outline, color: context.clr.txtMuted),
          onPressed: _showImageOptions,
        ),
        IconButton(
          tooltip: 'Tarot reading',
          icon: Icon(Icons.style_outlined, color: context.clr.accent),
          onPressed: _drawTarot,
        ),
        IconButton(
          tooltip: 'Send a remedy',
          icon: Icon(Icons.spa_outlined, color: context.clr.accent),
          onPressed: _showRemedies,
        ),
        Expanded(
          child: TextField(
            controller: _ctrl,
            style: TextStyle(color: context.clr.txtPrimary),
            decoration: InputDecoration(
              hintText: 'Type a message…',
              hintStyle: TextStyle(color: context.clr.txtMuted),
              filled: true,
              fillColor: context.clr.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onChanged: (v) {
              v.isNotEmpty
                  ? SocketService.instance.sendTypingStart(widget.consultationId)
                  : SocketService.instance.sendTypingStop(widget.consultationId);
            },
            onSubmitted: (_) => _sendMessage(),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _sendMessage,
          child: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(color: context.clr.accent, shape: BoxShape.circle),
            child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
          ),
        ),
      ]),
    );
  }
}

class _FullscreenImageScreen extends StatelessWidget {
  final String url;
  const _FullscreenImageScreen({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: InteractiveViewer(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : const Center(child: CircularProgressIndicator(color: Colors.white)),
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white, size: 64),
          ),
        ),
      ),
    );
  }
}

class _AnimatedBubble extends StatefulWidget {
  final Widget child;
  const _AnimatedBubble({super.key, required this.child});

  @override
  State<_AnimatedBubble> createState() => _AnimatedBubbleState();
}

class _AnimatedBubbleState extends State<_AnimatedBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}
