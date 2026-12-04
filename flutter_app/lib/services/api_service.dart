import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'analytics_service.dart';
import '../models/user.dart';
import '../models/astrologer.dart';
import '../models/family_member.dart';
import '../models/report.dart';

class ApiService {
  /// Backend host. Production by default; point a test build elsewhere with
  /// `--dart-define=API_HOST=http://127.0.0.1:3300`.
  static const String apiHost = String.fromEnvironment('API_HOST', defaultValue: 'https://api.grahvarta.com');
  static const String baseUrl = '$apiHost/api';
  static const String socketUrl = apiHost;
  static const _storage = FlutterSecureStorage();

  /// Full URL for a photo/media path from the server. Some records store a
  /// server-relative path ("/uploads/..."); image loaders need an absolute URL.
  static String? mediaUrl(dynamic v) {
    if (v is! String || v.trim().isEmpty) return null;
    if (v.startsWith('http://') || v.startsWith('https://')) return v;
    if (v.startsWith('/')) return '$socketUrl$v';
    return null;
  }

  static Future<String?> getToken() => _storage.read(key: 'auth_token');
  static Future<void> saveToken(String t) => _storage.write(key: 'auth_token', value: t);
  static Future<void> clearToken() => _storage.delete(key: 'auth_token');

  static Future<Map<String, String>> _headers({bool auth = false}) async {
    final h = {'Content-Type': 'application/json'};
    if (auth) {
      final t = await getToken();
      if (t != null) h['Authorization'] = 'Bearer $t';
    }
    return h;
  }

  /// Called once when an authenticated request comes back 401 (token expired or
  /// revoked). main.dart signs the user out and returns to Login.
  static Future<void> Function()? onSessionExpired;
  static bool _expiring = false;

  static Future<Map<String, dynamic>> _handle(http.Response r) async {
    if (r.statusCode == 401 && r.request?.headers['Authorization'] != null && !_expiring) {
      _expiring = true;
      Future(() async {
        try {
          await onSessionExpired?.call();
        } finally {
          _expiring = false;
        }
      });
    }
    // Guard against HTML error pages / empty responses (nginx 502, 503, etc.)
    final body = r.body.trim();
    if (body.isEmpty) {
      throw ApiException('Server returned empty response (${r.statusCode})', r.statusCode);
    }
    if (!body.startsWith('{') && !body.startsWith('[')) {
      // Server returned HTML — likely a 502 Bad Gateway or nginx error page
      throw ApiException('Server error (${r.statusCode}): API server may be down or misconfigured', r.statusCode);
    }
    Map<String, dynamic> data;
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Invalid response format (${r.statusCode})', r.statusCode);
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    throw ApiException(data['message'] ?? 'Request failed', r.statusCode);
  }

  // ── Auth ──────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> register({required String email, required String password, required String name, String? dateOfBirth, String? timeOfBirth, String? birthPlace, String? referralCode}) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/register'), headers: await _headers(), body: jsonEncode({'email': email, 'password': password, 'name': name, 'date_of_birth': dateOfBirth, 'time_of_birth': timeOfBirth, 'birth_place': birthPlace, if (referralCode != null && referralCode.trim().isNotEmpty) 'referral_code': referralCode.trim()}));
    return _handle(r);
  }

  /// Forgot password, step 1: emails a 6-digit code (same answer whether or not the account exists).
  static Future<String> forgotPassword(String email) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/forgot-password'), headers: await _headers(), body: jsonEncode({'email': email}));
    return ((await _handle(r))['message'] as String?) ?? 'Check your email for the code.';
  }

  /// Forgot password, step 2: the code from the email and the new password.
  static Future<String> resetPassword(String email, String code, String newPassword) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/reset-password'), headers: await _headers(), body: jsonEncode({'email': email, 'code': code, 'new_password': newPassword}));
    return ((await _handle(r))['message'] as String?) ?? 'Password changed.';
  }

  static Future<Map<String, dynamic>> login(String email, String password) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/login'), headers: await _headers(), body: jsonEncode({'email': email, 'password': password, 'login_as': 'user'}));
    return _handle(r);
  }

  static Future<User> getProfile() async {
    final r = await http.get(Uri.parse('$baseUrl/auth/profile'), headers: await _headers(auth: true));
    return User.fromJson((await _handle(r))['data']);
  }

  static Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async {
    final r = await http.put(Uri.parse('$baseUrl/auth/profile'), headers: await _headers(auth: true), body: jsonEncode(data));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> uploadAvatar(File imageFile) async {
    final token = await getToken();
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/auth/avatar'));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    request.files.add(await http.MultipartFile.fromPath('avatar', imageFile.path));
    final streamed = await request.send();
    final r = await http.Response.fromStream(streamed);
    return _handle(r);
  }

  static Future<String> uploadChatImage(File imageFile) async {
    final token = await getToken();
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/consultations/upload-image'));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    request.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
    final streamed = await request.send();
    final r = await http.Response.fromStream(streamed);
    final data = await _handle(r);
    return (data['data']?['url'] ?? data['url']) as String;
  }

  // ── Dashboard ─────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getDashboard() async {
    final r = await http.get(Uri.parse('$baseUrl/dashboard'), headers: await _headers(auth: true));
    return _handle(r);
  }

  // ── Horoscope ─────────────────────────────────────────────────
  static Future<Horoscope> getMyHoroscope({String period = 'daily'}) async {
    final r = await http.get(Uri.parse('$baseUrl/horoscope/my?period=$period'), headers: await _headers(auth: true));
    return Horoscope.fromJson((await _handle(r))['data']);
  }

  static Future<Horoscope> getHoroscope(String sign, String period) async {
    final r = await http.get(Uri.parse('$baseUrl/horoscope/${sign.toLowerCase()}/$period'), headers: await _headers());
    return Horoscope.fromJson((await _handle(r))['data']);
  }

  static Future<List<dynamic>> getZodiacSigns() async {
    final r = await http.get(Uri.parse('$baseUrl/horoscope/signs'), headers: await _headers());
    return (await _handle(r))['data'] as List;
  }

  static Future<Map<String, dynamic>> getCompatibility(String s1, String s2) async {
    final r = await http.get(Uri.parse('$baseUrl/horoscope/compatibility/$s1/$s2'), headers: await _headers(auth: true));
    return _handle(r);
  }

  // ── Birth Chart & Transits ────────────────────────────────────
  static Future<Map<String, dynamic>> getBirthChart() async {
    final r = await http.get(Uri.parse('$baseUrl/birth-chart'), headers: await _headers(auth: true));
    return _handle(r);
  }

  static Future<List<Transit>> getTransits({String? category}) async {
    final r = await http.get(Uri.parse('$baseUrl/transits${category != null ? "?category=$category" : ""}'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => Transit.fromJson(e)).toList();
  }

  // ── Audio & Courses ───────────────────────────────────────────
  static Future<List<AudioContent>> getAudioContent({String? category}) async {
    final r = await http.get(Uri.parse('$baseUrl/audio${category != null ? "?category=$category" : ""}'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => AudioContent.fromJson(e)).toList();
  }

  static Future<List<Course>> getCourses() async {
    final r = await http.get(Uri.parse('$baseUrl/courses'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => Course.fromJson(e)).toList();
  }

  static Future<List<dynamic>> getAffirmations() async {
    final r = await http.get(Uri.parse('$baseUrl/affirmations'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List;
  }

  // ── Astrologers ───────────────────────────────────────────────
  static Future<List<Astrologer>> getAstrologers({String? specialization, String? sort, bool? onlineOnly, int page = 1}) async {
    final params = <String, String>{'page': '$page', 'limit': '20'};
    if (specialization != null) params['specialization'] = specialization;
    if (sort != null) params['sort'] = sort;
    if (onlineOnly == true) params['online_only'] = 'true';
    final uri = Uri.parse('$baseUrl/astrologers').replace(queryParameters: params);
    final r = await http.get(uri, headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => Astrologer.fromJson(e)).toList();
  }

  static Future<Astrologer> getAstrologer(String id) async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/$id'), headers: await _headers(auth: true));
    return Astrologer.fromJson((await _handle(r))['data']);
  }

  /// The astrologer's Refer & Earn code (new users enter it when signing up), or null.
  static Future<String?> getAstrologerReferralCode(String id) async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/$id'), headers: await _headers(auth: true));
    final c = (await _handle(r))['data']?['referral_code']?.toString().trim();
    return (c == null || c.isEmpty) ? null : c;
  }

  static Future<List<Review>> getAstrologerReviews(String id) async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/$id/reviews'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => Review.fromJson(e)).toList();
  }

  static Future<void> submitReview(String astrologerId, int rating, String text, String consultationId) async {
    final r = await http.post(Uri.parse('$baseUrl/astrologers/$astrologerId/reviews'), headers: await _headers(auth: true), body: jsonEncode({'rating': rating, 'review_text': text, 'consultation_id': consultationId}));
    await _handle(r);
  }

  static Future<void> endConsultation(String consultationId) async {
    final r = await http.patch(Uri.parse('$baseUrl/consultations/$consultationId/end'), headers: await _headers(auth: true));
    await _handle(r);
  }

  /// The signed-in user's consultations, newest first. [type] is 'chat', 'voice' or 'video'.
  static Future<List<Consultation>> getConsultationHistory({String? type, int page = 1, int limit = 50}) async {
    final r = await http.get(
        Uri.parse('$baseUrl/consultations/history').replace(queryParameters: {
          if (type != null) 'type': type,
          'page': '$page',
          'limit': '$limit',
        }),
        headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => Consultation.fromJson(e)).toList();
  }

  // ── Wallet ────────────────────────────────────────────────────
  static Future<WalletData> getWallet() async {
    final r = await http.get(Uri.parse('$baseUrl/wallet'), headers: await _headers(auth: true));
    return WalletData.fromJson((await _handle(r))['data']);
  }

  static Future<Map<String, dynamic>> getWalletStats() async {
    final r = await http.get(Uri.parse('$baseUrl/wallet/stats'), headers: await _headers(auth: true));
    return _handle(r);
  }

  static Future<List<WalletTransaction>> getTransactions() async {
    final r = await http.get(Uri.parse('$baseUrl/wallet/transactions'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => WalletTransaction.fromJson(e)).toList();
  }

  static Future<List<RechargeOffer>> getRechargeOffers() async {
    final r = await http.get(Uri.parse('$baseUrl/wallet/recharge-offers'), headers: await _headers());
    return ((await _handle(r))['data'] as List).map((e) => RechargeOffer.fromJson(e)).toList();
  }

  static Future<Map<String, dynamic>> createAddMoneyOrder(double amount, {String? couponCode}) async {
    final r = await http.post(Uri.parse('$baseUrl/wallet/add-money/order'), headers: await _headers(auth: true), body: jsonEncode({'amount': amount, if (couponCode != null && couponCode.isNotEmpty) 'coupon_code': couponCode}));
    final res = await _handle(r);
    AnalyticsService.instance.logBeginCheckout(amount: amount, orderId: res['data']?['order_id']?.toString());
    return res;
  }

  static Future<WalletData> verifyAndCredit(Map<String, dynamic> payload) async {
    final r = await http.post(Uri.parse('$baseUrl/wallet/add-money/verify'), headers: await _headers(auth: true), body: jsonEncode(payload));
    final wallet = WalletData.fromJson((await _handle(r))['data']);
    AnalyticsService.instance.logPurchase(orderId: payload['order_id']?.toString());
    return wallet;
  }

  /// Ask the server to check this user's pending top-ups with Razorpay and
  /// credit any that were actually paid (e.g. wallet/redirect methods such as
  /// MobiKwik whose success callback never reached the app).
  /// Returns the number of orders credited.
  static Future<int> reconcileWalletTopups({String? orderId}) async {
    final r = await http.post(
      Uri.parse('$baseUrl/wallet/add-money/reconcile'),
      headers: await _headers(auth: true),
      body: jsonEncode({if (orderId != null) 'order_id': orderId}),
    );
    final data = (await _handle(r))['data'];
    return (data?['credited_orders'] as List?)?.length ?? 0;
  }

  static Future<List<SubscriptionPlan>> getSubscriptionPlans() async {
    final r = await http.get(Uri.parse('$baseUrl/wallet/plans'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => SubscriptionPlan.fromJson(e)).toList();
  }

  static Future<void> purchaseSubscription(String planId) async {
    final r = await http.post(Uri.parse('$baseUrl/wallet/subscribe'), headers: await _headers(auth: true), body: jsonEncode({'plan_id': planId}));
    await _handle(r);
    AnalyticsService.instance.log('purchase_subscription', {'plan_id': planId});
  }

  // ── Agora ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getAgoraToken(String channel, {int uid = 0}) async {
    final r = await http.get(Uri.parse('$baseUrl/agora/token?channel=$channel&uid=$uid'), headers: await _headers(auth: true));
    return await _handle(r);
  }

  // ── Live & Community ──────────────────────────────────────────
  static Future<List<LiveSession>> getLiveSessions() async {
    final r = await http.get(Uri.parse('$baseUrl/live/sessions'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => LiveSession.fromJson(e)).toList();
  }

  static Future<List<CommunityPost>> getCommunityPosts({String? category}) async {
    final r = await http.get(Uri.parse('$baseUrl/live/community${category != null ? "?category=$category" : ""}'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => CommunityPost.fromJson(e)).toList();
  }

  static Future<void> toggleLike(String postId) async {
    final r = await http.post(Uri.parse('$baseUrl/live/community/$postId/like'), headers: await _headers(auth: true));
    await _handle(r);
  }

  static Future<void> createPost(String content, {String? category, String? zodiacSign}) async {
    final r = await http.post(Uri.parse('$baseUrl/live/community'), headers: await _headers(auth: true), body: jsonEncode({'content': content, 'category': category, 'zodiac_sign': zodiacSign}));
    await _handle(r);
  }

  // ── Notifications ─────────────────────────────────────────────
  static Future<List<dynamic>> getNotifications() async {
    final r = await http.get(Uri.parse('$baseUrl/live/notifications'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List;
  }

  static Future<void> markAllNotificationsRead() async {
    final r = await http.patch(Uri.parse('$baseUrl/live/notifications/read-all'), headers: await _headers(auth: true));
    await _handle(r);
  }

  static Future<void> registerPushToken(String token, String platform) async {
    final r = await http.post(Uri.parse('$baseUrl/live/push-token'), headers: await _headers(auth: true), body: jsonEncode({'token': token, 'platform': platform, 'app_type': 'user_app'}));
    await _handle(r);
  }

  // ── Reports ───────────────────────────────────────────────────
  static Future<bool> getReportFreeStatus() async {
    final r = await http.get(Uri.parse('$baseUrl/reports/free-status'), headers: await _headers(auth: true));
    return (await _handle(r))['data']['free_used'] as bool;
  }

  static Future<Map<String, dynamic>> getReportCredits() async {
    final r = await http.get(Uri.parse('$baseUrl/reports/credits'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as Map<String, dynamic>;
  }

  static Future<List<Report>> getReports() async {
    final r = await http.get(Uri.parse('$baseUrl/reports'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => Report.fromJson(e)).toList();
  }

  static Future<ReportUnlockStatus> checkUnlockStatus(String reportId, {String? familyMemberId}) async {
    final params = familyMemberId != null ? '?family_member_id=$familyMemberId' : '';
    final r = await http.get(Uri.parse('$baseUrl/reports/$reportId/unlock-status$params'), headers: await _headers(auth: true));
    return ReportUnlockStatus.fromJson((await _handle(r))['data']);
  }

  static Future<Map<String, dynamic>> unlockReport(String reportId, {String? familyMemberId, String language = 'English'}) async {
    final r = await http.post(Uri.parse('$baseUrl/reports/unlock'), headers: await _headers(auth: true),
        body: jsonEncode({'report_id': reportId, if (familyMemberId != null) 'family_member_id': familyMemberId, 'language': language}));
    final res = await _handle(r);
    AnalyticsService.instance.log('unlock_report', {'report_id': reportId, 'language': language, 'for_family_member': familyMemberId != null ? 'yes' : 'no'});
    return res;
  }

  static Future<ReportUnlock> getReportDetail(String unlockId) async {
    final r = await http.get(Uri.parse('$baseUrl/reports/unlocked/$unlockId'), headers: await _headers(auth: true));
    return ReportUnlock.fromJson((await _handle(r))['data']);
  }

  static Future<List<ReportUnlock>> getUnlockedReports() async {
    final r = await http.get(Uri.parse('$baseUrl/reports/unlocked'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => ReportUnlock.fromJson(e)).toList();
  }

  static Future<void> submitReportReview(String reportId, int rating, String reviewText) async {
    final r = await http.post(Uri.parse('$baseUrl/reports/review'), headers: await _headers(auth: true),
        body: jsonEncode({'report_id': reportId, 'rating': rating, 'review_text': reviewText}));
    await _handle(r);
  }

  static Future<List<ReportPlan>> getReportPlans() async {
    final r = await http.get(Uri.parse('$baseUrl/reports/plans'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => ReportPlan.fromJson(e)).toList();
  }

  static Future<Map<String, dynamic>> purchaseReportPlan(String planName) async {
    final r = await http.post(Uri.parse('$baseUrl/reports/plans/purchase'), headers: await _headers(auth: true),
        body: jsonEncode({'plan_name': planName}));
    final res = await _handle(r);
    AnalyticsService.instance.log('purchase_report_plan', {'plan_name': planName});
    return res;
  }

  // ── Astrologer Self (dashboard, register, availability) ──────
  static Future<Map<String, dynamic>> getAstrologerDashboard() async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/me/dashboard'), headers: await _headers(auth: true));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> registerAsAstrologer(Map<String, dynamic> data) async {
    final r = await http.post(Uri.parse('$baseUrl/astrologers/register'), headers: await _headers(auth: true), body: jsonEncode(data));
    return _handle(r);
  }

  static Future<void> updateAvailability(bool isAvailable) async {
    final r = await http.patch(Uri.parse('$baseUrl/astrologers/availability'), headers: await _headers(auth: true), body: jsonEncode({'is_available': isAvailable}));
    await _handle(r);
  }

  static Future<List<dynamic>> getAstrologerTransactions() async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/me/transactions'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List;
  }

  static Future<Map<String, dynamic>> getAstrologerWallet() async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/me/wallet'), headers: await _headers(auth: true));
    return _handle(r);
  }

  static Future<Map<String, dynamic>> requestWithdrawal(double amount, Map<String, dynamic> bankDetails) async {
    final r = await http.post(Uri.parse('$baseUrl/withdrawal'), headers: await _headers(auth: true), body: jsonEncode({'amount': amount, ...bankDetails}));
    return _handle(r);
  }

  static Future<List<dynamic>> getWithdrawals() async {
    final r = await http.get(Uri.parse('$baseUrl/withdrawal'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List;
  }

  static Future<Map<String, dynamic>> createLiveSession(Map<String, dynamic> data) async {
    final r = await http.post(Uri.parse('$baseUrl/live/sessions'), headers: await _headers(auth: true), body: jsonEncode(data));
    return _handle(r);
  }

  static Future<void> startLiveSession(String id) async {
    final r = await http.patch(Uri.parse('$baseUrl/live/sessions/$id/start'), headers: await _headers(auth: true));
    await _handle(r);
  }

  static Future<void> endLiveSession(String id) async {
    final r = await http.patch(Uri.parse('$baseUrl/live/sessions/$id/end'), headers: await _headers(auth: true));
    await _handle(r);
  }

  static Future<void> deletePost(String postId) async {
    final r = await http.delete(Uri.parse('$baseUrl/live/community/$postId'), headers: await _headers(auth: true));
    await _handle(r);
  }

  static Future<List<dynamic>> getPostComments(String postId) async {
    final r = await http.get(Uri.parse('$baseUrl/live/community/$postId/comments'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List;
  }

  static Future<void> addComment(String postId, String content) async {
    final r = await http.post(Uri.parse('$baseUrl/live/community/$postId/comments'), headers: await _headers(auth: true), body: jsonEncode({'content': content}));
    await _handle(r);
  }

  static Future<List<dynamic>> getAstrologerConsultations({String? status, int page = 1}) async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/consultations/history'), headers: await _headers(auth: true));
    final data = (await _handle(r))['data'] as List;
    if (status == null) return data;
    return data.where((c) => c['status'] == status).toList();
  }

  static Future<List<dynamic>> getAstrologerConsultationMessages(String consultationId) async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/consultations/$consultationId/messages'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List;
  }

  // ── Family Members ────────────────────────────────────────────
  static Future<List<FamilyMember>> getFamilyMembers() async {
    final r = await http.get(Uri.parse('$baseUrl/family-members'), headers: await _headers(auth: true));
    return ((await _handle(r))['data'] as List).map((e) => FamilyMember.fromJson(e)).toList();
  }

  static Future<FamilyMember> createFamilyMember(Map<String, dynamic> data) async {
    final r = await http.post(Uri.parse('$baseUrl/family-members'), headers: await _headers(auth: true), body: jsonEncode(data));
    return FamilyMember.fromJson((await _handle(r))['data']);
  }

  static Future<FamilyMember> updateFamilyMember(String id, Map<String, dynamic> data) async {
    final r = await http.patch(Uri.parse('$baseUrl/family-members/$id'), headers: await _headers(auth: true), body: jsonEncode(data));
    return FamilyMember.fromJson((await _handle(r))['data']);
  }

  static Future<void> deleteFamilyMember(String id) async {
    final r = await http.delete(Uri.parse('$baseUrl/family-members/$id'), headers: await _headers(auth: true));
    await _handle(r);
  }

  // ── Chat Threads (astrologer-wise history) ──────────────────────
  static Future<List<dynamic>> getChatThreads() async {
    final r = await http.get(Uri.parse('$baseUrl/threads'), headers: await _headers(auth: true));
    final data = await _handle(r);
    // Accept both 'threads' and 'data' keys from the backend
    final list = data['threads'] ?? data['data'] ?? data['thread_list'] ?? [];
    return List<dynamic>.from(list);
  }

  static Future<Map<String, dynamic>> getThreadMessages(String astrologerId, {String? before, int limit = 50}) async {
    var url = '$baseUrl/threads/$astrologerId/messages?limit=$limit';
    if (before != null) url += '&before=${Uri.encodeComponent(before)}';
    final r = await http.get(Uri.parse(url), headers: await _headers(auth: true));
    return await _handle(r);
  }

  // ── Astrologer Chat Threads (user-wise history) ─────────────────
  static Future<List<dynamic>> getAstrologerChatThreads() async {
    final r = await http.get(Uri.parse('$baseUrl/astrologers/threads'), headers: await _headers(auth: true));
    final data = await _handle(r);
    final list = data['threads'] ?? data['data'] ?? [];
    return List<dynamic>.from(list);
  }

  static Future<Map<String, dynamic>> getAstrologerUserMessages(String userId, {String? before, int limit = 50}) async {
    var url = '$baseUrl/astrologers/threads/$userId/messages?limit=$limit';
    if (before != null) url += '&before=${Uri.encodeComponent(before)}';
    final r = await http.get(Uri.parse(url), headers: await _headers(auth: true));
    return await _handle(r);
  }

  // ── Coupons ───────────────────────────────────────────────────
  static Future<List<dynamic>> getHomeCoupons() async {
    final r = await http.get(Uri.parse('$baseUrl/coupons/home'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List? ?? [];
  }

  /// {available: [...], upcoming: [...], used: [...]}
  static Future<Map<String, dynamic>> getCoupons() async {
    final r = await http.get(Uri.parse('$baseUrl/coupons'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  /// context: recharge | consultation | scheduled_session | pooja. Throws ApiException with the reason.
  static Future<Map<String, dynamic>> validateCoupon(String code, String context, {double amount = 0, String? consultationType, String? astrologerId}) async {
    final r = await http.post(Uri.parse('$baseUrl/coupons/validate'), headers: await _headers(auth: true),
        body: jsonEncode({'code': code, 'context': context, 'amount': amount, if (consultationType != null) 'consultation_type': consultationType, if (astrologerId != null) 'astrologer_id': astrologerId}));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  // ── Kundli (birth details, KundliPro) ─────────────────────────
  static Future<List<dynamic>> searchPlaces(String q) async {
    final r = await http.get(Uri.parse('$baseUrl/kundli/places?q=${Uri.encodeQueryComponent(q)}'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List? ?? [];
  }

  static Future<Map<String, dynamic>> getConsultationKundli(String consultationId) async {
    final r = await http.get(Uri.parse('$baseUrl/kundli/consultation/$consultationId'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<Map<String, dynamic>> getScheduledKundli(String sessionId) async {
    final r = await http.get(Uri.parse('$baseUrl/kundli/scheduled/$sessionId'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<Map<String, dynamic>> getKundliForDetails(Map<String, dynamic> intake) async {
    final r = await http.post(Uri.parse('$baseUrl/kundli'), headers: await _headers(auth: true), body: jsonEncode(intake));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  /// Kundli Matching from KundliPro: Guna Milan out of 36, the eight kootas, verdict and Manglik.
  static Future<Map<String, dynamic>> getKundliMatching(Map<String, dynamic> boy, Map<String, dynamic> girl) async {
    final r = await http.post(Uri.parse('$baseUrl/kundli/matching'), headers: await _headers(auth: true), body: jsonEncode({'boy': boy, 'girl': girl}));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  /// Chart image URL for birth details (Free Kundli). SVG; needs the Authorization header.
  static String kundliDetailsImageUrl(Map<String, dynamic> intake, {int division = 1, String style = 'north', bool dark = false}) {
    final q = <String, String>{
      for (final k in const ['name', 'dob', 'tob', 'place', 'lat', 'lon', 'tz'])
        if (intake[k] != null) k: '${intake[k]}',
      'division': '$division',
      'style': style,
      'theme': dark ? 'dark' : 'light',
    };
    return Uri.parse('$baseUrl/kundli/image').replace(queryParameters: q).toString();
  }

  /// Chart image URL (SVG; needs the Authorization header). source: 'consultation' | 'scheduled'
  static String kundliImageUrl(String source, String id, {int division = 1, String style = 'north', bool dark = false}) =>
      '$baseUrl/kundli/$source/$id/image?division=$division&style=$style&theme=${dark ? 'dark' : 'light'}';

  static Future<Map<String, String>> authHeaders() => _headers(auth: true);

  static Future<void> updateConsultationIntake(String consultationId, Map<String, dynamic> intake) async {
    final r = await http.put(Uri.parse('$baseUrl/kundli/consultation/$consultationId/intake'), headers: await _headers(auth: true), body: jsonEncode(intake));
    await _handle(r);
  }

  // ── Advance (scheduled) sessions ─────────────────────────────
  static Future<Map<String, dynamic>> getSessionPrices() async {
    final r = await http.get(Uri.parse('$baseUrl/scheduled-sessions/prices'), headers: await _headers());
    return _handle(r);
  }

  static Future<Map<String, dynamic>> quoteSession(String type, int duration, {String? couponCode}) async {
    final r = await http.post(Uri.parse('$baseUrl/scheduled-sessions/quote'), headers: await _headers(auth: true),
        body: jsonEncode({'type': type, 'duration_minutes': duration, if (couponCode != null && couponCode.isNotEmpty) 'coupon_code': couponCode}));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<Map<String, dynamic>> bookSession(Map<String, dynamic> body) async {
    final r = await http.post(Uri.parse('$baseUrl/scheduled-sessions'), headers: await _headers(auth: true), body: jsonEncode(body));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<List<dynamic>> mySessions() async {
    final r = await http.get(Uri.parse('$baseUrl/scheduled-sessions/mine'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List? ?? [];
  }

  static Future<Map<String, dynamic>> getSession(String id) async {
    final r = await http.get(Uri.parse('$baseUrl/scheduled-sessions/$id'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<String> cancelSession(String id) async {
    final r = await http.post(Uri.parse('$baseUrl/scheduled-sessions/$id/cancel'), headers: await _headers(auth: true), body: '{}');
    return (await _handle(r))['message'] as String? ?? 'Booking cancelled';
  }

  // ── Pooja ─────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getPoojas({String? category}) async {
    final q = category == null ? '' : '?category=${Uri.encodeQueryComponent(category)}';
    final r = await http.get(Uri.parse('$baseUrl/poojas$q'), headers: await _headers());
    return _handle(r);
  }

  /// One pooja by id or slug (deep links, chat card).
  static Future<Map<String, dynamic>> getPooja(String idOrSlug) async {
    final r = await http.get(Uri.parse('$baseUrl/poojas/${Uri.encodeComponent(idOrSlug)}'), headers: await _headers());
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<Map<String, dynamic>> bookPooja(int poojaId, Map<String, dynamic> body) async {
    final r = await http.post(Uri.parse('$baseUrl/poojas/$poojaId/book'), headers: await _headers(auth: true), body: jsonEncode(body));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<List<dynamic>> myPoojaBookings() async {
    final r = await http.get(Uri.parse('$baseUrl/poojas/bookings/mine'), headers: await _headers(auth: true));
    return (await _handle(r))['data'] as List? ?? [];
  }

  static Future<String> cancelPoojaBooking(String id) async {
    final r = await http.post(Uri.parse('$baseUrl/poojas/bookings/$id/cancel'), headers: await _headers(auth: true), body: '{}');
    return (await _handle(r))['message'] as String? ?? 'Booking cancelled';
  }

  // ── Store, tutorials, referrals, astrologer codes, chat card, pooja care ──
  /// Products from shops.grahvarta.com (cached by our API).
  /// Signs the user into the shop (single sign-on): returns the shop session
  /// (access_token, refresh_token, expires_in, customer, api_base).
  static Future<Map<String, dynamic>> createShopSession() async {
    final r = await http.post(Uri.parse('$baseUrl/store/session'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<List<dynamic>> getStoreProducts({int limit = 10}) async {
    final r = await http.get(Uri.parse('$baseUrl/store/products?limit=$limit'), headers: await _headers());
    return (await _handle(r))['data'] as List? ?? [];
  }

  /// Tutorial videos managed in the admin panel.
  static Future<List<dynamic>> getTutorials({String audience = 'user'}) async {
    final r = await http.get(Uri.parse('$baseUrl/tutorials?audience=$audience'), headers: await _headers());
    return (await _handle(r))['data'] as List? ?? [];
  }

  static Future<Map<String, dynamic>> myReferral() async {
    final r = await http.get(Uri.parse('$baseUrl/referrals/me'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  /// Checks a friend's invite code on the sign-up form; returns the inviter's first name.
  static Future<String> checkReferralCode(String code) async {
    final r = await http.post(Uri.parse('$baseUrl/referrals/check'), headers: await _headers(), body: jsonEncode({'code': code.trim()}));
    return ((await _handle(r))['data'] as Map)['invited_by']?.toString() ?? 'a friend';
  }

  /// The astrologer's own coupon code (or null).
  static Future<Map<String, dynamic>?> getAstrologerCode(String astrologerId) async {
    final r = await http.get(Uri.parse('$baseUrl/astrologer-code/$astrologerId'), headers: await _headers());
    final d = (await _handle(r))['data'];
    return d == null ? null : Map<String, dynamic>.from(d as Map);
  }

  /// Card pinned on top of the chat with an astrologer: their code, a pooja and a shop product.
  static Future<Map<String, dynamic>> getChatCard(String astrologerId) async {
    final r = await http.get(Uri.parse('$baseUrl/chat-card?astrologer_id=$astrologerId'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<Map<String, dynamic>> getPoojaCare(String bookingId) async {
    final r = await http.get(Uri.parse('$baseUrl/poojas/bookings/$bookingId/care'), headers: await _headers(auth: true));
    return Map<String, dynamic>.from((await _handle(r))['data'] as Map);
  }

  static Future<void> submitPoojaFeedback(String bookingId, int rating, String? comment) async {
    final r = await http.post(Uri.parse('$baseUrl/poojas/bookings/$bookingId/feedback'), headers: await _headers(auth: true),
        body: jsonEncode({'rating': rating, if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim()}));
    await _handle(r);
  }

  static Future<void> createPoojaSupport(String bookingId, String message) async {
    final r = await http.post(Uri.parse('$baseUrl/poojas/bookings/$bookingId/support'), headers: await _headers(auth: true),
        body: jsonEncode({'message': message.trim()}));
    await _handle(r);
  }
}

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, this.statusCode);
  @override
  String toString() => message;

}
