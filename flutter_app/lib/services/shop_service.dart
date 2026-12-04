import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'api_service.dart';

/// An error from the shop, with a message that can be shown to the user.
class ShopException implements Exception {
  final String message;
  final int statusCode;
  ShopException(this.message, [this.statusCode = 0]);
  @override
  String toString() => message;
}

/// The GrahVarta Store (shops.grahvarta.com) inside the app.
///
/// Catalogue reads are public. Cart, addresses, checkout and orders use a shop
/// session that our backend issues for the signed-in GrahVarta user (single
/// sign-on), so people never create or enter a separate shop login. The session
/// lives in memory only; a new one is fetched when it is missing or expired.
class ShopService {
  ShopService._();

  // Override for local testing: --dart-define=SHOP_API=http://localhost:4917/api/v1
  static const _defaultApi = String.fromEnvironment('SHOP_API', defaultValue: 'https://shops.grahvarta.com/api/v1');
  static String _api = _defaultApi;
  static String? _token;
  static DateTime? _tokenExpiry;
  static Future<void>? _signingIn;
  static Map<String, dynamic>? customer;

  /// Number of items in the cart, for the badge on cart icons.
  static final cartCount = ValueNotifier<int>(0);

  /// Forget the shop session (call on logout).
  static void reset() {
    _token = null;
    _tokenExpiry = null;
    _signingIn = null;
    customer = null;
    cartCount.value = 0;
  }

  static Future<void> _signIn() async {
    final s = await ApiService.createShopSession();
    _token = s['access_token']?.toString();
    final secs = (s['expires_in'] as num?)?.toInt() ?? 900;
    // Renew a minute early so a request never races the expiry
    _tokenExpiry = DateTime.now().add(Duration(seconds: secs > 120 ? secs - 60 : secs));
    final base = s['api_base']?.toString();
    if (base != null && (base.startsWith('https://') || base == _defaultApi)) _api = base;
    customer = s['customer'] is Map ? Map<String, dynamic>.from(s['customer'] as Map) : null;
  }

  static Future<void> _ensureSession({bool force = false}) async {
    final valid = _token != null && _tokenExpiry != null && DateTime.now().isBefore(_tokenExpiry!);
    if (valid && !force) return;
    // One sign-in at a time, shared by every request waiting on it
    _signingIn ??= _signIn().whenComplete(() => _signingIn = null);
    try {
      await _signingIn;
    } on ApiException catch (e) {
      throw ShopException(e.message, e.statusCode);
    }
  }

  /// Calls the shop API; returns the whole envelope ({success, data, meta}).
  static Future<Map<String, dynamic>> _call(String method, String path,
      {Object? body, Map<String, String>? query, bool auth = true, bool retried = false}) async {
    if (auth) await _ensureSession();
    final uri = Uri.parse('$_api$path').replace(queryParameters: (query == null || query.isEmpty) ? null : query);
    final headers = {'Content-Type': 'application/json', if (auth && _token != null) 'Authorization': 'Bearer $_token'};
    final encoded = body == null ? null : jsonEncode(body);
    late http.Response r;
    try {
      final timeout = const Duration(seconds: 20);
      switch (method) {
        case 'GET':
          r = await http.get(uri, headers: headers).timeout(timeout);
        case 'POST':
          r = await http.post(uri, headers: headers, body: encoded).timeout(timeout);
        case 'PATCH':
          r = await http.patch(uri, headers: headers, body: encoded).timeout(timeout);
        case 'DELETE':
          r = await http.delete(uri, headers: headers, body: encoded).timeout(timeout);
        default:
          throw ArgumentError(method);
      }
    } on TimeoutException {
      throw ShopException('The store is taking too long to respond. Please try again.');
    } catch (e) {
      if (e is ShopException) rethrow;
      throw ShopException('Could not reach the store. Check your internet connection.');
    }

    // Session expired or revoked: sign in again once and retry
    if (r.statusCode == 401 && auth && !retried) {
      _token = null;
      await _ensureSession(force: true);
      return _call(method, path, body: body, query: query, auth: auth, retried: true);
    }

    Map<String, dynamic> json;
    try {
      json = r.body.trim().isEmpty ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    } catch (_) {
      throw ShopException('The store is not available right now. Please try again.', r.statusCode);
    }
    if (r.statusCode >= 400 || json['success'] == false) {
      final err = json['error'];
      var msg = err is Map ? err['message'] : json['message'];
      if (msg is List) msg = msg.join('\n');
      throw ShopException((msg?.toString().trim().isNotEmpty ?? false) ? msg.toString() : 'Something went wrong (${r.statusCode})', r.statusCode);
    }
    return json;
  }

  static Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static List<Map<String, dynamic>> _list(dynamic v) => v is List ? v.map(_map).toList() : <Map<String, dynamic>>[];

  // ── Catalogue (public) ────────────────────────────────────────────────────

  static List<Map<String, dynamic>>? _categories;

  /// Active categories (flat list, each with parentId).
  static Future<List<Map<String, dynamic>>> categories() async {
    if (_categories != null) return _categories!;
    final j = await _call('GET', '/categories', query: {'flat': 'true'}, auth: false);
    _categories = _list(j['data']).where((c) => c['isActive'] != false).toList()
      ..sort((a, b) => ((a['sortOrder'] as num?) ?? 0).compareTo((b['sortOrder'] as num?) ?? 0));
    return _categories!;
  }

  /// A category and its sub-categories, for filtering the product list.
  static Future<List<String>> categoryIdsFor(String slug) async {
    final all = await categories();
    final c = all.where((c) => c['slug'] == slug).firstOrNull;
    if (c == null) return [];
    return [c['id'].toString(), ...all.where((x) => x['parentId'] == c['id']).map((x) => x['id'].toString())];
  }

  /// One page of products. Returns {items, totalPages}.
  static Future<({List<Map<String, dynamic>> items, int totalPages})> products(
      {List<String>? categoryIds, String? search, int page = 1, int limit = 20}) async {
    final j = await _call('GET', '/products', auth: false, query: {
      'page': '$page',
      'limit': '$limit',
      if (categoryIds != null && categoryIds.isNotEmpty) 'categoryIds': categoryIds.join(','),
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    });
    final meta = _map(j['meta']);
    return (items: _list(j['data']), totalPages: (meta['totalPages'] as num?)?.toInt() ?? 1);
  }

  static Future<Map<String, dynamic>> product(String slug) async =>
      _map((await _call('GET', '/products/${Uri.encodeComponent(slug)}', auth: false))['data']);

  // ── Cart ──────────────────────────────────────────────────────────────────

  static Map<String, dynamic> _cart(Map<String, dynamic> j) {
    final cart = _map(j['data']);
    cartCount.value = _list(cart['items']).fold<int>(0, (n, i) => n + ((i['quantity'] as num?)?.toInt() ?? 0));
    return cart;
  }

  static Future<Map<String, dynamic>> cart() async => _cart(await _call('GET', '/cart'));

  /// Loads the cart count quietly (for badges); ignores errors.
  static Future<void> refreshCartCount() async {
    try {
      await cart();
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> addToCart(String variantId, int quantity) async =>
      _cart(await _call('POST', '/cart/items', body: {'variantId': variantId, 'quantity': quantity}));

  static Future<Map<String, dynamic>> updateCartItem(String itemId, int quantity) async =>
      _cart(await _call('PATCH', '/cart/items/$itemId', body: {'quantity': quantity}));

  static Future<Map<String, dynamic>> removeCartItem(String itemId) async => _cart(await _call('DELETE', '/cart/items/$itemId'));

  static Future<Map<String, dynamic>> applyCoupon(String code) async =>
      _cart(await _call('POST', '/cart/coupon', body: {'code': code.trim().toUpperCase()}));

  static Future<Map<String, dynamic>> removeCoupon() async => _cart(await _call('DELETE', '/cart/coupon'));

  // ── Addresses ─────────────────────────────────────────────────────────────

  static Future<List<Map<String, dynamic>>> addresses() async => _list((await _call('GET', '/customers/me/addresses'))['data']);

  static Future<Map<String, dynamic>> saveAddress(Map<String, dynamic> a, {String? id}) async => _map((await (id == null
          ? _call('POST', '/customers/me/addresses', body: a)
          : _call('PATCH', '/customers/me/addresses/$id', body: a)))['data']);

  static Future<void> deleteAddress(String id) => _call('DELETE', '/customers/me/addresses/$id');

  // ── Checkout and orders ───────────────────────────────────────────────────

  /// Places the order for everything in the cart. Cash on Delivery for now;
  /// online payment (Razorpay) is switched on once the store's keys are set.
  static Future<Map<String, dynamic>> checkout(String addressId, {String paymentMethod = 'COD'}) async {
    final j = await _call('POST', '/orders/checkout',
        body: {'shippingAddressId': addressId, 'billingAddressId': addressId, 'paymentMethod': paymentMethod});
    cartCount.value = 0;
    return _map(j['data']);
  }

  static Future<({List<Map<String, dynamic>> items, int totalPages})> orders({int page = 1, int limit = 15}) async {
    final j = await _call('GET', '/orders', query: {'page': '$page', 'limit': '$limit'});
    return (items: _list(j['data']), totalPages: (_map(j['meta'])['totalPages'] as num?)?.toInt() ?? 1);
  }

  static Future<Map<String, dynamic>> order(String id) async => _map((await _call('GET', '/orders/$id'))['data']);

  static Future<Map<String, dynamic>> cancelOrder(String id, {String? reason}) async =>
      _map((await _call('POST', '/orders/$id/cancel', body: {if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()}))['data']);

  // ── Helpers ───────────────────────────────────────────────────────────────

  static final _inr = NumberFormat.decimalPattern('en_IN');

  static num toNum(dynamic v) => v is num ? v : num.tryParse(v?.toString() ?? '') ?? 0;

  /// ₹1,23,456 (paise shown only when present).
  static String rupees(dynamic v) {
    final n = toNum(v);
    return '₹${n == n.roundToDouble() ? _inr.format(n.round()) : n.toStringAsFixed(2)}';
  }

  /// Main picture of a product (list or detail shape).
  static String? productImage(Map<String, dynamic> p) {
    final imgs = _list(p['images'])..sort((a, b) => ((a['sortOrder'] as num?) ?? 0).compareTo((b['sortOrder'] as num?) ?? 0));
    final img = imgs.where((i) => i['isPrimary'] == true).firstOrNull ?? imgs.firstOrNull;
    return _map(img?['media'])['url']?.toString();
  }

  static List<String> productImages(Map<String, dynamic> p) {
    final imgs = _list(p['images'])
      ..sort((a, b) {
        if (a['isPrimary'] == true && b['isPrimary'] != true) return -1;
        if (b['isPrimary'] == true && a['isPrimary'] != true) return 1;
        return ((a['sortOrder'] as num?) ?? 0).compareTo((b['sortOrder'] as num?) ?? 0);
      });
    return imgs.map((i) => _map(i['media'])['url']?.toString()).whereType<String>().toSet().toList();
  }

  /// "3.25 Ratti" etc. from a product variant.
  static String variantLabel(Map<String, dynamic> v) {
    final parts = _list(v['attributeValues']).map((l) => _map(l['attributeValue'])['value']?.toString()).whereType<String>().toList();
    return parts.isEmpty ? (v['sku']?.toString() ?? '') : parts.join(' · ');
  }

  static int variantStock(Map<String, dynamic> v) {
    final inv = _map(v['inventory']);
    if (inv.isEmpty) return 0;
    return ((inv['quantity'] as num?)?.toInt() ?? 0) - ((inv['reservedQuantity'] as num?)?.toInt() ?? 0);
  }

  static const statusLabels = {
    'PENDING': 'Awaiting payment',
    'PENDING_CONFIRMATION': 'Awaiting confirmation',
    'CONFIRMED': 'Order placed',
    'ACCEPTED': 'Accepted by seller',
    'PROCESSING': 'Being prepared',
    'PACKED': 'Packed',
    'READY_TO_SHIP': 'Ready to ship',
    'SHIPPED': 'Shipped',
    'OUT_FOR_DELIVERY': 'Out for delivery',
    'DELIVERED': 'Delivered',
    'COMPLETED': 'Completed',
    'CANCELLED': 'Cancelled',
    'REFUNDED': 'Refunded',
    'FAILED_DELIVERY': 'Delivery failed',
    'COD_REFUSED': 'Refused at delivery',
    'RETURNED': 'Returned',
  };

  static String statusLabel(String? s) => statusLabels[s] ?? (s ?? '').replaceAll('_', ' ').toLowerCase();

  /// The customer may cancel until the seller starts preparing the order.
  static bool canCancel(String? status) => const {'PENDING_CONFIRMATION', 'CONFIRMED', 'ACCEPTED'}.contains(status);
}
