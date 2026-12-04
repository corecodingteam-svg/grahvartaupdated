import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import '../screens/shop/cart_screen.dart';
import '../screens/shop/orders_screen.dart';
import '../screens/shop/shop_screen.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../screens/home/main_screen.dart';
import '../screens/marketplace/astrologer_profile_screen.dart';
import '../screens/offers/coupons_screen.dart';
import '../screens/pooja/pooja_screens.dart';
import '../screens/booking/book_session_screen.dart';
import '../screens/booking/my_bookings_screen.dart';
import '../screens/horoscope/my_horoscope_screen.dart';
import '../screens/reports/unlocked_reports_screen.dart';
import '../screens/consultation/thread_screen.dart';
import '../screens/wallet/wallet_screen.dart';
import '../screens/notifications/notifications_screen.dart';

/// One link format for the app, the website and shared messages:
///
///   `https://grahvarta.com/app/TARGET[/ID]`   (opens the app when installed, the website otherwise)
///   `grahvarta://TARGET[/ID]`                 (opens the app directly)
///
/// Targets: pooja/ID-or-slug, poojas, astrologer/ID, chat/ASTROLOGER_ID, coupons, refer,
/// kundli, horoscope, reports, book-session, bookings, pooja-bookings, wallet, live, notifications, home.
/// Store links (shops.grahvarta.com: products, categories, cart, orders) open the in-app store;
/// anything else opens in the browser.
class DeepLinks {
  DeepLinks._();

  static const siteHost = 'grahvarta.com';
  static const shopHost = 'shops.grahvarta.com';

  static String link(String target, [String? id]) => 'https://$siteHost/app/$target${id != null ? '/${Uri.encodeComponent(id)}' : ''}';

  static StreamSubscription<Uri>? _sub;

  /// Listens for links that open the app (cold start and while running).
  static Future<void> listen(GlobalKey<NavigatorState> navigatorKey) async {
    final appLinks = AppLinks();
    void go(Uri uri) {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) open(ctx, uri.toString());
    }

    try {
      final initial = await appLinks.getInitialLink();
      if (initial != null) {
        // Let splash → home finish first.
        Future.delayed(const Duration(seconds: 3), () => go(initial));
      }
    } catch (_) {}
    _sub?.cancel();
    _sub = appLinks.uriLinkStream.listen(go, onError: (_) {});
  }

  /// Path segments after /app (https) or the host + path (grahvarta://), or null if not an app link.
  static List<String>? _appSegments(Uri u) {
    if (u.scheme == 'grahvarta') return [if (u.host.isNotEmpty) u.host, ...u.pathSegments.where((s) => s.isNotEmpty)];
    final host = u.host.replaceFirst('www.', '');
    if ((u.scheme == 'https' || u.scheme == 'http') && host == siteHost && u.pathSegments.isNotEmpty && u.pathSegments.first == 'app') {
      return u.pathSegments.skip(1).where((s) => s.isNotEmpty).toList();
    }
    return null;
  }

  /// Opens [url] inside the app when it is an app link; otherwise in the browser.
  static Future<void> open(BuildContext context, String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return;
    final seg = _appSegments(uri);
    if (seg == null) {
      final shop = _shopScreenFor(uri);
      if (shop != null) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => shop));
        return;
      }
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    final nav = Navigator.of(context);
    Future<void> push(Widget w) async {
      await nav.push(MaterialPageRoute(builder: (_) => w));
    }
    final target = seg.isEmpty ? 'home' : seg.first;
    final id = seg.length > 1 ? seg[1] : null;

    switch (target) {
      case 'pooja':
        if (id == null) {
          await push(const PoojaListScreen());
          return;
        }
        try {
          final r = await ApiService.getPooja(id);
          if (context.mounted) await push(PoojaDetailScreen(pooja: r));
        } catch (_) {
          if (context.mounted) _toast(context, 'This pooja is no longer available');
        }
      case 'poojas':
        await push(const PoojaListScreen());
      case 'astrologer':
      case 'chat':
        if (id == null) {
          nav.popUntil((r) => r.isFirst);
          mainTabNotifier.value = 1;
          return;
        }
        try {
          final a = await ApiService.getAstrologer(id);
          if (!context.mounted) return;
          if (target == 'chat') {
            await push(ThreadScreen(astrologerId: a.id, astrologerName: a.displayName, astrologerAvatar: a.avatarUrl, rating: a.rating));
          } else {
            await push(AstrologerProfileScreen(astrologer: a));
          }
        } catch (_) {
          if (context.mounted) _toast(context, 'This astrologer is not available');
        }
      case 'coupons':
      case 'offers':
        await push(const CouponsScreen());
      case 'refer':
        await push(const CouponsScreen(initialTab: CouponsScreen.referTab));
      case 'kundli':
        nav.popUntil((r) => r.isFirst);
        mainTabNotifier.value = 4;
      case 'horoscope':
        await push(const MyHoroscopeScreen());
      case 'reports':
        await push(const UnlockedReportsScreen());
      case 'book-session':
        await push(const BookSessionScreen());
      case 'bookings':
        await push(const MyBookingsScreen());
      case 'pooja-bookings':
        final screen = push(const MyPoojaBookingsScreen());
        // pooja-bookings/<id>: also open that booking's support sheet (e.g. from an admin reply)
        if (id != null) {
          try {
            final list = await ApiService.myPoojaBookings();
            final b = list.whereType<Map>().where((x) => '${x['id']}' == id).firstOrNull;
            if (b != null && context.mounted) await PoojaCareSheet.show(context, b);
          } catch (_) {}
        }
        await screen;
      case 'wallet':
        await push(const WalletScreen());
      case 'live':
        nav.popUntil((r) => r.isFirst);
        mainTabNotifier.value = 3;
      case 'notifications':
        await push(const NotificationsScreen());
      default:
        nav.popUntil((r) => r.isFirst);
        mainTabNotifier.value = 0;
    }
  }

  /// Opens what a notification is about: its `link` when it has one (every backend push does),
  /// otherwise a page chosen from its `type`. Used for tray taps and the Notifications list.
  static Future<void> openNotification(BuildContext context, Map<String, dynamic> data) async {
    final link = data['link'];
    if (link is String && link.trim().isNotEmpty) return open(context, link);
    String? target;
    String? id;
    switch (data['type']) {
      case 'scheduled_session': target = 'bookings';
      case 'pooja_booking': target = 'pooja-bookings';
      case 'pooja_support':
        target = 'pooja-bookings';
        id = data['booking_id']?.toString();
      case 'wallet_credit': target = 'wallet';
      case 'referral_reward': target = 'refer';
      case 'report_ready': target = 'reports';
      case 'daily_horoscope': target = 'horoscope';
      case 'live_started': target = 'live';
      case 'astrologer_message':
        target = 'chat';
        id = data['astrologer_id']?.toString();
    }
    if (target != null) await open(context, DeepLinks.link(target, id));
  }

  /// Store links (shops.grahvarta.com) that have an in-app screen; null for the rest
  /// (seller/admin pages, policies…), which still open in the browser.
  static Widget? _shopScreenFor(Uri u) {
    if (u.host.replaceFirst('www.', '') != shopHost) return null;
    final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
    if (seg.isEmpty || seg.first == 'products') return const ShopScreen();
    switch (seg.first) {
      case 'p':
        return seg.length > 1 ? ShopProductScreen(slug: seg[1]) : const ShopScreen();
      case 'c':
        return ShopScreen(categorySlug: seg.length > 1 ? seg[1] : null);
      case 'cart':
        return const CartScreen();
      case 'checkout':
        return const CheckoutScreen();
      case 'account':
        if (seg.length > 2 && seg[1] == 'orders') return ShopOrderScreen(orderId: seg[2]);
        if (seg.length > 1 && seg[1] == 'orders') return const ShopOrdersScreen();
        return null;
      default:
        return null;
    }
  }

  static void _toast(BuildContext context, String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}
