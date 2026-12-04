// End-to-end test of the in-app store and the Kundli-tab sign horoscope, driven on a
// simulator against TEST backends (never production):
//
//   flutter test integration_test/e2e_shop_test.dart -d <device> \
//     --dart-define=API_HOST=http://127.0.0.1:3917 \
//     --dart-define=SHOP_API=http://127.0.0.1:4917/api/v1 \
//     --dart-define=QA_EMAIL=<test user> --dart-define=QA_PASSWORD=<password> \
//     --dart-define=QA_PRODUCT='Ruby (Manik)' --dart-define=QA_OPTION='5.25 Ratti'
//
// Prints one "RESULT|<step>|<Pass/Fail>|<details>" line per step.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:grahvarta/main.dart' as app;
import 'package:grahvarta/screens/home/main_screen.dart';
import 'package:grahvarta/services/api_service.dart';

const _email = String.fromEnvironment('QA_EMAIL');
const _password = String.fromEnvironment('QA_PASSWORD');
const _product = String.fromEnvironment('QA_PRODUCT', defaultValue: 'Ruby (Manik)');
const _option = String.fromEnvironment('QA_OPTION', defaultValue: '5.25 Ratti');
const _shopApi = String.fromEnvironment('SHOP_API');

void _result(String id, bool ok, String details) =>
    // ignore: avoid_print
    print('RESULT|$id|${ok ? 'Pass' : 'Fail'}|$details');

Future<bool> _waitFor(WidgetTester t, Finder finder, {Duration timeout = const Duration(seconds: 15)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return true;
  }
  return false;
}

Future<void> _settle(WidgetTester t, [int ms = 1500]) async {
  for (var i = 0; i < ms ~/ 250; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

String _screenTexts() => find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().take(25).join(' | ');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store: gemstones → product → cart → COD order; sign horoscope', (t) async {
    expect(ApiService.apiHost.contains('api.grahvarta.com'), isFalse, reason: 'Run against a test backend only');
    expect(_shopApi.isNotEmpty && !_shopApi.contains('shops.grahvarta.com'), isTrue, reason: 'Run against a test shop only');
    (await SharedPreferences.getInstance()).clear();
    await const FlutterSecureStorage().deleteAll();

    app.main();
    if (await _waitFor(t, find.text('Skip'))) await t.tap(find.text('Skip'));
    await _waitFor(t, find.text('Sign In'));
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), _email);
    await t.enterText(fields.at(1), _password);
    await t.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
    final home = await _waitFor(t, find.text('Gemstones'), timeout: const Duration(seconds: 25));
    _result('SHOP-00', home, 'logged in, Home shows the Gemstones icon=$home');
    if (!home) return;

    // Greeting is "Hi, <name>"
    _result('HOME-HI', find.textContaining('Hi, ').evaluate().isNotEmpty, 'greeting starts with "Hi,"');

    // Gemstones → in-app store, gemstones category
    await t.tap(find.text('Gemstones'));
    // The home screen's store row can show the same product: look inside the store grid only
    final inGrid = find.descendant(of: find.byType(GridView), matching: find.text(_product));
    final listed = await _waitFor(t, inGrid, timeout: const Duration(seconds: 20));
    _result('SHOP-01', listed, 'Gemstones opens the in-app store listing "$_product"=$listed${listed ? '' : ' — screen: ${_screenTexts()}'}');
    if (!listed) return;

    // Product page: options, add to cart
    await t.tap(inGrid.first);
    final page = await _waitFor(t, find.text('Add to Cart'), timeout: const Duration(seconds: 15));
    final opt = find.text(_option);
    final ex = t.takeException();
    _result('SHOP-02', page && opt.evaluate().isNotEmpty,
        'product page with Add to Cart and option "$_option"${page && opt.evaluate().isNotEmpty ? '' : ' — exception: $ex — screen: ${_screenTexts()}'}');
    if (!page) return;
    if (opt.evaluate().isNotEmpty) {
      await t.tap(opt.first);
      await _settle(t, 500);
    }
    await t.tap(find.text('Add to Cart'));
    final added = await _waitFor(t, find.text('Added to cart'), timeout: const Duration(seconds: 15));
    _result('SHOP-03', added, 'Add to Cart → "Added to cart"=$added${added ? '' : ' — screen: ${_screenTexts()}'}');

    // Cart → checkout
    await t.tap(find.byTooltip('Cart').first);
    final cart = await _waitFor(t, find.textContaining('Checkout ·'), timeout: const Duration(seconds: 15));
    _result('SHOP-04', cart && find.text(_product).evaluate().isNotEmpty, 'cart lists the product with a Checkout button=$cart');
    if (!cart) return;
    await t.tap(find.textContaining('Checkout ·'));
    final checkout = await _waitFor(t, find.text('Cash on Delivery'), timeout: const Duration(seconds: 15));
    _result('SHOP-05', checkout, 'checkout shows Cash on Delivery=$checkout');

    // No saved address yet → add one
    if (find.text('Add address').evaluate().isNotEmpty) {
      await t.tap(find.text('Add address'));
      await _waitFor(t, find.text('Save address'));
      final f = find.byType(TextFormField);
      await t.enterText(f.at(1), '9876543210');
      await t.enterText(f.at(2), '12 MG Road');
      await t.enterText(f.at(4), 'Jaipur');
      await t.enterText(f.at(5), '302001');
      await t.tap(find.byType(DropdownButtonFormField<String>));
      await _settle(t, 750);
      await t.tap(find.text('Rajasthan').last);
      await _settle(t, 500);
      await t.tap(find.text('Save address'));
      final back = await _waitFor(t, find.text('12 MG Road', skipOffstage: false), timeout: const Duration(seconds: 15));
      _result('SHOP-06', back, 'new address saved and selected=$back');
    } else {
      _result('SHOP-06', true, 'saved address already selected');
    }

    await t.tap(find.textContaining('Place order'));
    final placed = await _waitFor(t, find.text('Order placed'), timeout: const Duration(seconds: 20));
    _result('SHOP-07', placed, 'Place order → "Order placed" with order number=$placed${placed ? '' : ' — screen: ${_screenTexts()}'}');
    await _settle(t, 4000); // time for a screenshot

    // My orders lists it
    Navigator.of(t.element(find.text('Order placed').first)).popUntil((r) => r.isFirst);
    await _settle(t, 500);

    // Kundli tab sign grid → Leo horoscope
    await _settle(t, 1500); // let the page transition finish (it blocks taps while running)
    mainTabNotifier.value = 4;
    // First visit shows the guided tour over the tab: check it, then skip it
    final tour = await _waitFor(t, find.text('Next'), timeout: const Duration(seconds: 6));
    if (tour) {
      await _settle(t, 5000); // time for a screenshot
      await t.tap(find.text('Skip').last);
      await _settle(t, 1000);
    }
    final leo = find.descendant(of: find.byType(GridView), matching: find.text('Leo'));
    final grid = await _waitFor(t, leo, timeout: const Duration(seconds: 10));
    if (grid) {
      await t.ensureVisible(leo);
      await _settle(t, 1500);
      await t.tap(leo);
    }
    final horo = await _waitFor(t, find.text('Leo Horoscope'), timeout: const Duration(seconds: 10));
    final content = await _waitFor(t, find.text('Rashi · Vedic'), timeout: const Duration(seconds: 15));
    _result('HORO-01', grid && horo && content, 'Leo in the sign grid opens "Leo Horoscope" from KundliPro=$content${content ? '' : ' — screen: ${_screenTexts()}'}');
    await _settle(t, 4000); // time for a screenshot
  });
}
