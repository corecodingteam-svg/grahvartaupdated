import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../services/chat_crypto.dart';
import 'thread_screen.dart';
import '../../widgets/app_shimmer.dart';
import '../../models/astrologer.dart';

class ChatHistoryScreen extends StatefulWidget {
  const ChatHistoryScreen({super.key});

  @override
  State<ChatHistoryScreen> createState() => _ChatHistoryScreenState();
}

class _ChatHistoryScreenState extends State<ChatHistoryScreen> {
  List<dynamic> _threads = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      // Load this device's chat key (no PIN prompt here) so previews can be decrypted
      await ChatCrypto.instance.status().catchError((_) => ChatKeyStatus.locked);
      final data = await ApiService.getChatThreads();
      if (mounted) setState(() { _threads = data; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; _error = e.toString(); });
    }
  }

  String _timeLabel(String? iso) {
    if (iso == null) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      if (diff.inDays == 1) return 'Yesterday';
      if (diff.inDays < 7) return '${diff.inDays}d ago';
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) { return ''; }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Chat History'),
          bottom: TabBar(
            labelColor: context.clr.accent,
            unselectedLabelColor: context.clr.txtMuted,
            indicatorColor: context.clr.accent,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppFontSize.body),
            tabs: const [
              Tab(icon: Icon(Icons.chat_bubble_outline_rounded, size: 20), text: 'Chat'),
              Tab(icon: Icon(Icons.call_outlined, size: 20), text: 'Audio'),
              Tab(icon: Icon(Icons.videocam_outlined, size: 20), text: 'Video'),
            ],
          ),
        ),
        body: TabBarView(children: [
          _buildChatTab(),
          const _CallHistoryList(type: 'voice'),
          const _CallHistoryList(type: 'video'),
        ]),
      ),
    );
  }

  Widget _buildChatTab() => _isLoading
      ? const ShimmerSkeleton.list()
      : _error != null
          ? _buildError()
          : _threads.isEmpty
              ? _buildEmpty()
              : RefreshIndicator(
                  onRefresh: _load,
                  color: context.clr.accent,
                  backgroundColor: context.clr.card,
                  child: ListView.separated(
                    itemCount: _threads.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: context.clr.border, indent: 76),
                    itemBuilder: (_, i) => _ThreadTile(thread: _threads[i], timeLabel: _timeLabel(_threads[i]['last_message_at'])),
                  ),
                );

  Widget _buildError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.wifi_off_rounded, color: context.clr.txtMuted, size: 48),
        const SizedBox(height: 16),
        Text('Could not load chats', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(_error ?? '', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption), textAlign: TextAlign.center),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Retry'),
        ),
      ]),
    ),
  );

  Widget _buildEmpty() => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 80, height: 80,
        decoration: BoxDecoration(color: context.clr.card, shape: BoxShape.circle),
        child: Icon(Icons.chat_bubble_outline_rounded, color: context.clr.txtMuted, size: 36),
      ),
      const SizedBox(height: 16),
      Text('No conversations yet', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Text('Start a consultation to begin chatting', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.secondary)),
    ]),
  );
}

class _ThreadTile extends StatelessWidget {
  final Map<String, dynamic> thread;
  final String timeLabel;

  const _ThreadTile({required this.thread, required this.timeLabel});

  @override
  Widget build(BuildContext context) {
    final unread = int.tryParse(thread['unread_count']?.toString() ?? '0') ?? 0;
    final rating = double.tryParse(thread['rating']?.toString() ?? '0') ?? 0.0;
    final initials = (thread['astrologer_name'] as String? ?? '?')
        .split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join().toUpperCase();

    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ThreadScreen(
          astrologerId: thread['astrologer_id']?.toString() ?? '',
          astrologerName: thread['astrologer_name']?.toString() ?? 'Astrologer',
          astrologerAvatar: thread['astrologer_avatar']?.toString(),
          rating: rating,
        )),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          // Avatar
          Stack(children: [
            Container(
              width: 52, height: 52,
              decoration: BoxDecoration(
                color: context.clr.accent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: context.clr.accent.withValues(alpha: 0.3)),
              ),
              child: Center(child: Text(initials, style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w700, fontSize: AppFontSize.large))),
            ),
            // Online indicator placeholder
            Positioned(
              bottom: 2, right: 2,
              child: Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                  color: context.clr.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.clr.bg, width: 2),
                ),
              ),
            ),
          ]),
          const SizedBox(width: 12),

          // Name + last message
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(
                  thread['astrologer_name'] ?? 'Astrologer',
                  style: TextStyle(
                    color: context.clr.txtPrimary,
                    fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w500,
                    fontSize: AppFontSize.body,
                  ),
                )),
                Text(timeLabel, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
              ]),
              const SizedBox(height: 3),
              Row(children: [
                Expanded(child: Text(
                  thread['last_message'] == null ? 'Start a conversation' : ChatCrypto.instance.previewOf(thread['last_message'] as String?),
                  style: TextStyle(
                    color: unread > 0 ? context.clr.txtSecondary : context.clr.txtMuted,
                    fontSize: AppFontSize.caption,
                    fontWeight: unread > 0 ? FontWeight.w500 : FontWeight.normal,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )),
                if (unread > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: context.clr.accent, borderRadius: BorderRadius.circular(10)),
                    child: Text('$unread', style: TextStyle(color: context.clr.onAccent, fontSize: AppFontSize.micro, fontWeight: FontWeight.w700)),
                  ),
                ],
              ]),
            ],
          )),
        ]),
      ),
    );
  }
}

/// Audio or video consultations of the signed-in user ([type] is 'voice' or 'video').
class _CallHistoryList extends StatefulWidget {
  final String type;
  const _CallHistoryList({required this.type});

  @override
  State<_CallHistoryList> createState() => _CallHistoryListState();
}

class _CallHistoryListState extends State<_CallHistoryList> with AutomaticKeepAliveClientMixin {
  List<Consultation> _items = [];
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.getConsultationHistory(type: widget.type);
      if (mounted) setState(() { _items = data; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    }
  }

  String _when(String iso) {
    try {
      final d = DateTime.parse(iso).toLocal();
      const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
      return '${d.day} ${m[d.month - 1]} ${d.year}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
    } catch (_) { return ''; }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final video = widget.type == 'video';
    if (_loading) return const ShimmerSkeleton.list();
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.wifi_off_rounded, color: context.clr.txtMuted, size: 48),
          const SizedBox(height: 12),
          Text('Could not load ${video ? 'video' : 'audio'} calls', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          ElevatedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: const Text('Retry')),
        ]),
      ));
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: context.clr.accent,
      backgroundColor: context.clr.card,
      child: _items.isEmpty
          ? ListView(children: [
              const SizedBox(height: 120),
              Icon(video ? Icons.videocam_off_outlined : Icons.phone_disabled_outlined, color: context.clr.txtMuted, size: 44),
              const SizedBox(height: 12),
              Center(child: Text('No ${video ? 'video' : 'audio'} calls yet', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.large, fontWeight: FontWeight.w600))),
            ])
          : ListView.separated(
              itemCount: _items.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: context.clr.border, indent: 76),
              itemBuilder: (_, i) {
                final c = _items[i];
                final name = c.astrologerName ?? 'Astrologer';
                final initials = name.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join().toUpperCase();
                final done = c.status == 'completed';
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: CircleAvatar(
                    radius: 26,
                    backgroundColor: context.clr.accent.withValues(alpha: 0.15),
                    backgroundImage: (c.astrologerAvatar ?? '').isNotEmpty ? NetworkImage(c.astrologerAvatar!) : null,
                    child: (c.astrologerAvatar ?? '').isNotEmpty ? null : Text(initials, style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w700)),
                  ),
                  title: Text(name, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600, fontSize: AppFontSize.body)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(children: [
                      Icon(video ? Icons.videocam_rounded : Icons.call_rounded, size: 14, color: done ? context.clr.success : context.clr.txtMuted),
                      const SizedBox(width: 4),
                      Flexible(child: Text(
                        '${_when(c.startedAt ?? c.createdAt)}${c.durationSeconds > 0 ? ' · ${c.durationFormatted}' : ''}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption),
                      )),
                    ]),
                  ),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('₹${c.totalAmount.toStringAsFixed(c.totalAmount % 1 == 0 ? 0 : 2)}', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.secondary)),
                    const SizedBox(height: 2),
                    Text(done ? 'Completed' : c.status[0].toUpperCase() + c.status.substring(1), style: TextStyle(color: done ? context.clr.success : context.clr.txtMuted, fontSize: AppFontSize.micro)),
                  ]),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ThreadScreen(
                    astrologerId: c.astrologerId,
                    astrologerName: name,
                    astrologerAvatar: c.astrologerAvatar,
                    rating: 0,
                  ))),
                );
              },
            ),
    );
  }
}
