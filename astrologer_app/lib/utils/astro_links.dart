import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/astrologer/astrologer_main_screen.dart';
import '../screens/astrologer/scheduled_sessions_screen.dart';
import '../screens/astrologer/performance_screen.dart';
import '../screens/astrologer/astrologer_earnings_screen.dart';
import '../screens/notifications/notifications_screen.dart';

/// Links in the astrologer app (notifications, admin campaigns). Same format as the user app:
/// `https://grahvarta.com/app/TARGET` or `grahvarta-astro://TARGET`.
/// Targets: dashboard, earnings, payments, sessions, bookings, chats, live, community, performance,
/// notifications. Anything else opens in the browser.
class AstroLinks {
  AstroLinks._();

  static const _tabs = {'dashboard': 0, 'home': 0, 'earnings': 1, 'sessions': 2, 'chats': 3, 'chat': 3, 'live': 4, 'community': 5};

  static List<String>? _segments(Uri u) {
    if (u.scheme == 'grahvarta-astro' || u.scheme == 'grahvarta') return [if (u.host.isNotEmpty) u.host, ...u.pathSegments.where((s) => s.isNotEmpty)];
    final host = u.host.replaceFirst('www.', '');
    if (host == 'grahvarta.com' && u.pathSegments.isNotEmpty && u.pathSegments.first == 'app') {
      return u.pathSegments.skip(1).where((s) => s.isNotEmpty).toList();
    }
    return null;
  }

  static Future<void> open(BuildContext context, String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return;
    final seg = _segments(uri);
    final target = seg == null ? null : (seg.isEmpty ? 'dashboard' : seg.first);
    final nav = Navigator.of(context);
    if (target != null && _tabs.containsKey(target)) {
      nav.popUntil((r) => r.isFirst);
      astroTabRequest.value = _tabs[target];
      return;
    }
    Future<void> push(Widget w) async => nav.push(MaterialPageRoute(builder: (_) => w));
    switch (target) {
      case 'bookings':
      case 'scheduled':
        await push(const ScheduledSessionsScreen());
      case 'performance':
        await push(const PerformanceScreen());
      case 'payments':
      case 'wallet':
        await push(const AstrologerEarningsScreen());
      case 'notifications':
        await push(const NotificationsScreen());
      default:
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  /// A tapped notification: its link when it has one, otherwise a page chosen from its type.
  static Future<void> openNotification(BuildContext context, Map<String, dynamic> data) async {
    final link = data['link'];
    final type = data['type'];
    // Booking notifications are about the astrologer's own schedule in this app.
    if (type == 'scheduled_session' || type == 'scheduled_session_open' || type == 'pooja_booking') {
      return open(context, 'grahvarta-astro://bookings');
    }
    if (link is String && link.trim().isNotEmpty) return open(context, link);
    switch (type) {
      case 'wallet_credit':
      case 'bank_account':
        return open(context, 'grahvarta-astro://payments');
      case 'consultation_request':
        return open(context, 'grahvarta-astro://sessions');
    }
  }
}
