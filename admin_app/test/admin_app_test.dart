// Opens every section of the admin app against a fake admin API at phone size:
// lists, details and forms must render without errors or overflow.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:grahvarta_admin/core/api.dart';
import 'package:grahvarta_admin/core/session.dart';
import 'package:grahvarta_admin/core/ui.dart';
import 'package:grahvarta_admin/screens/home_screen.dart';
import 'package:grahvarta_admin/screens/login_screen.dart';

const _now = '2026-12-27T10:30:00.000Z';

/// One row with the fields every list uses, so each screen has something real to draw.
Map<String, dynamic> _row(int i) => {
      'id': 'id-$i',
      'user_id': 'user-$i',
      'name': 'Priya Sharma $i',
      'display_name': 'Acharya Dev $i',
      'email': 'person$i@example.com',
      'phone': '98765 4321$i',
      'status': ['pending', 'approved', 'open', 'assigned', 'confirmed'][i % 5],
      'state': 'live',
      'is_active': i.isEven,
      'is_banned': i == 2,
      'is_online': i.isOdd,
      'wallet_balance': 1250.5,
      'consultation_count': 4,
      'sun_sign': 'leo',
      'subscription_plan': 'premium',
      'created_at': _now,
      'specializations': ['Vedic', 'Tarot', 'Palmistry'],
      'languages': ['Hindi', 'English'],
      'skills': ['Vedic', 'KP'],
      'total_earnings': 45210,
      'total_consultations': 321,
      'per_minute_rate_chat': 20,
      'per_minute_rate_call': 25,
      'per_minute_rate_video': 30,
      'referral_code': 'ACHARYA108',
      'token_no': 'GV-00$i',
      'amount': 500,
      'type': ['credit', 'debit', 'chat'][i % 3],
      'description': 'Wallet recharge',
      'payment_gateway': 'razorpay',
      'astrologer_name': 'Acharya Dev',
      'astrologer_email': 'dev@example.com',
      'payout_method': 'upi',
      'upi_id': 'dev@upi',
      'requested_at': _now,
      'code': 'DIWALI50',
      'title': 'Diwali special offer for everyone',
      'summary': '50% extra wallet credit (up to ₹500)',
      'category': 'festival',
      'festival_name': 'Diwali',
      'applies_to': 'recharge',
      'used_count': 12,
      'max_uses': 100,
      'starts_at': _now,
      'expires_at': null,
      'show_on_home': true,
      'bonus_percent': 50,
      'label': '50% Extra',
      'sort_order': i,
      'booking_no': 'SS-10$i',
      'duration_minutes': 30,
      'scheduled_at': _now,
      'user_name': 'Rahul Verma',
      'user_email': 'rahul@example.com',
      'amount_paid': 499,
      'discount': 50,
      'price': 549,
      'pooja_name': 'Rudrabhishek',
      'devotee_name': 'Rahul Verma',
      'preferred_date': '2027-01-10',
      'open_support': 1,
      'feedback_rating': 5,
      'image_url': '',
      'duration': '2 hours',
      'bookings': 7,
      'app': 'user',
      'icon': '✨',
      'subtitle': 'Personalised horoscope every morning',
      'pills': ['Daily Horoscope', 'Birth Chart'],
      'content': 'Does Saturn transit affect career growth this year?',
      'author_name': 'Meera',
      'author_email': 'meera@example.com',
      'likes_count': 9,
      'total_unlocks': 120,
      'avg_rating': 4.6,
      'inclusions': ['Life purpose', 'Karmic lessons'],
      'audience': 'user',
      'video_url': 'https://example.com/how-to-book.mp4', // not YouTube: no thumbnail download in tests
      'agent_name': 'Ravi Agent',
      'message': 'Hello, I could not upload my documents.',
      'admin_reply': i == 1 ? 'Please try again now.' : null,
      'action': 'astrologer.update',
      'method': 'PUT',
      'path': '/api/admin/astrologers/1',
      'success': i.isEven,
      'status_code': 200,
      'admin_name': 'Super Admin',
      'admin_type': 'superadmin',
      'changes': {'display_name': {'from': 'Dev', 'to': 'Acharya Dev'}},
      'violation_count': 3,
      'warning_count': 1,
      'last_violation_at': _now,
      'last_content': 'call me on 98xxxxxx',
      'last_detected': ['phone'],
      'is_locked': false,
      'is_on_hold': i == 1,
      'hold_until': _now,
      'permissions': ['users', 'astrologers'],
      'astrologer_share_percent': 80,
    };

final calls = <String>[];

Map<String, dynamic> sampleRow(int i) => _row(i);
MockClient fakeServer() => _server();

MockClient _server() => MockClient((req) async {
      final p = req.url.path.replaceFirst('/api/admin', '');
      calls.add('${req.method} $p');
      Object body;
      if (req.method == 'POST' && p == '/login') {
        final b = jsonDecode(req.body) as Map;
        body = b['password'] == 'right'
            ? {
                'success': true,
                'data': {
                  'token': 'tkn',
                  'admin': {'id': 'a1', 'name': 'Super Admin', 'email': b['email'], 'role': 'superadmin', 'permissions': []},
                },
              }
            : {'success': false, 'message': 'Invalid credentials'};
        return http.Response(jsonEncode(body), b['password'] == 'right' ? 200 : 401);
      }
      if (req.method != 'GET') return http.Response(jsonEncode({'success': true, 'data': _row(0)}), 200);
      body = switch (p) {
        '/dashboard' => {
            'data': {
              'total_users': 15230,
              'active_astrologers': 86,
              'total_consultations': 40211,
              'wallet_balance_in_circulation': 812345.5,
              'report_unlocks': 932,
              'revenue_this_month': 254300,
              'dau': 1203,
              'mau': 9876,
              'dau_chart': [for (var d = 1; d <= 30; d++) {'date': '2026-12-${d.toString().padLeft(2, '0')}', 'active_users': '${800 + d * 13 % 300}'}],
            },
          },
        '/referrals' => {
            'data': {
              'settings': {'enabled': true, 'percent': 10, 'min_recharge': 200, 'max_reward': 100},
              'totals': {'referred': 40, 'rewards': 22, 'paid': 1840},
              'top_referrers': [_row(1)..['rewards'] = 5..['earned'] = 450],
            },
          },
        '/astrologer-coupons' => {
            'data': {
              'settings': {'enabled': true, 'percent': 10, 'max_discount': 500, 'commission_percent': 15},
              'totals': {'uses': 12, 'discount': 1200, 'commission_paid': 800, 'commission_pending': 200},
              'astrologers': [_row(1)..['uses'] = 4..['earned'] = 300..['pending'] = 50],
              'recent': [_row(2)..['source'] = 'pooja'..['reference_no'] = 'PJ-1'..['order_amount'] = 1000..['commission'] = 135],
            },
          },
        '/audit-logs/filters' => {
            'data': {
              'actions': ['astrologer.update'],
              'entity_types': ['astrologer'],
              'admins': [{'admin_id': 'a1', 'admin_name': 'Super Admin'}],
            },
          },
        _ when p.startsWith('/users/') => {
            'data': {
              ..._row(1),
              'wallet': {'balance': 500, 'total_added': 2000, 'total_spent': 1500, 'total_refunded': 0},
              'consultations': [_row(1)],
              'reports_unlocked': [{'id': 'r', 'report_name': 'Career Report', 'created_at': _now}],
            },
          },
        _ when RegExp(r'^/scheduled-sessions/[^/]+$').hasMatch(p) => {
            'data': {
              ..._row(1),
              'status': 'assigned',
              'astrologer_id': 'x',
              'intake': {'name': 'Rahul', 'gender': 'male', 'age': 31, 'dob': '1995-02-03', 'tob': '10:20', 'place': 'Pune'},
              'events': [{'status': 'open', 'created_at': _now, 'actor_type': 'user'}, {'status': 'assigned', 'created_at': _now, 'actor_type': 'admin', 'note': 'Assigned'}],
            },
          },
        _ when p.endsWith('/care') => {
            'data': {
              'feedback': {'rating': 4, 'comment': 'Very nice pooja', 'created_at': _now},
              'support': [{'id': 's1', 'status': 'open', 'message': 'When will I get the video?', 'created_at': _now}],
            },
          },
        _ when RegExp(r'^/moderation/[^/]+$').hasMatch(p) && !p.endsWith('violators') => {
            'data': {
              'violations': [{'id': 'v', 'detected': ['phone'], 'channel': 'live_chat', 'created_at': _now, 'content': 'my number is 98…', 'counterpart_name': 'Asha'}],
              'actions': [{'id': 'm', 'action': 'warn', 'reason': 'No contact sharing', 'admin_name': 'Super Admin', 'created_at': _now}],
            },
          },
        _ => {
            'data': [for (var i = 0; i < 3; i++) _row(i)],
            'total': 3,
            'tab_counts': {'open': 2, 'replied': 1, 'closed': 0, 'astrologer': 3, 'user': 1},
            'stats': {'open': 2, 'pending': 1},
          },
      };
      return http.Response(jsonEncode({'success': true, ...body as Map}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });

/// Leaves the top screen (back arrow or a form's close button).
Future<void> _back(WidgetTester t) async {
  t.state<NavigatorState>(find.byType(Navigator).first).pop();
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    tester0Size = const Size(360, 760);
  });

  testWidgets('login: wrong password shows the error, right one opens the app', (t) async {
    t.view.physicalSize = const Size(360 * 3, 760 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      Session.instance.ready = true;
      await t.pumpWidget(MaterialApp(
        theme: adminTheme(),
        home: ListenableBuilder(
          listenable: Session.instance,
          builder: (_, _) => Session.instance.admin != null ? const HomeScreen() : const LoginScreen(),
        ),
      ));
      await t.enterText(find.byType(TextField).first, 'boss@example.com');
      await t.enterText(find.byType(TextField).last, 'wrong');
      await t.tap(find.text('Sign in'));
      await _settle(t);
      expect(find.text('Invalid credentials'), findsOneWidget);
      // Secure storage has no plugin in tests: sign in without it
      Api.token = 'tkn';
      Session.instance.admin = {'id': 'a1', 'name': 'Super Admin', 'role': 'superadmin', 'permissions': []};
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      Session.instance.notifyListeners();
      await _settle(t);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('15,230'), findsOneWidget);
    }, _server);
  });

  testWidgets('a sub-admin sees only their sections', (t) async {
    Api.token = 'tkn';
    Session.instance.admin = {'id': 'a2', 'name': 'Helper', 'role': 'subadmin', 'permissions': ['users', 'poojas']};
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(theme: adminTheme(), home: const HomeScreen()));
      await _settle(t);
      expect(find.text('Users'), findsOneWidget);
      expect(find.text('Pooja'), findsOneWidget);
      expect(find.text('Astrologers'), findsNothing);
      expect(find.text('Sub-admins'), findsNothing);
      expect(find.text('Audit Log'), findsNothing);
      expect(find.text('Dashboard'), findsNothing);
    }, _server);
  });

  final items = [for (final g in menuGroups) ...g.$2];
  for (final item in items) {
    testWidgets('opens ${item.label}, its details and forms', (t) async {
      t.view.physicalSize = const Size(360 * 3, 760 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Api.token = 'tkn';
      Session.instance.admin = {'id': 'a1', 'name': 'Super Admin', 'role': 'superadmin', 'permissions': []};
      await http.runWithClient(() async {
        await t.pumpWidget(MaterialApp(theme: adminTheme(), home: item.screen()));
        await _settle(t);
        expect(find.byType(ErrorState), findsNothing, reason: '${item.label} showed an error');

        // Open the first row's detail, if the row opens one
        final card = find.byType(RowCard);
        if (card.evaluate().isNotEmpty && (t.widget<RowCard>(card.first).onTap != null)) {
          await t.tap(card.first);
          await _settle(t);
          expect(find.byType(ErrorState), findsNothing, reason: '${item.label} detail showed an error');
          await _back(t);
        }

        // Open every "Edit"/"New"/"Add"/"Create" form once
        for (final label in ['Edit', 'New coupon', 'New offer', 'Add report', 'New video', 'Create sub-admin', 'Rates', 'Add price', 'New pooja', 'New slide']) {
          final f = find.text(label);
          if (f.evaluate().isEmpty) continue;
          await t.ensureVisible(f.first);
          await t.tap(f.first);
          await _settle(t);
          await _back(t);
        }
      }, _server);
    });
  }
}

Size tester0Size = Size.zero;
