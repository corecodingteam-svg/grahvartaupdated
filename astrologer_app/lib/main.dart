import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'providers/auth_provider.dart';
import 'screens/auth/login_screen.dart';
import 'services/api_service.dart';
import 'providers/locale_provider.dart';
import 'providers/theme_provider.dart';
import 'theme/app_theme.dart';
import 'screens/splash_screen.dart';
import 'services/analytics_service.dart';
import 'utils/astro_links.dart';

final FlutterLocalNotificationsPlugin localNotifs = FlutterLocalNotificationsPlugin();

// Global navigator key so we can show dialogs from notification callbacks
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

const AndroidNotificationChannel _channel = AndroidNotificationChannel(
  'grahvarta_astrology_high_importance',
  'Grahvarta Astro Notifications',
  importance: Importance.high,
  playSound: true,
);

@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  // Data-only messages: FCM won't auto-show a notification, so we do it manually.
  if (message.notification == null && message.data.isNotEmpty) {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ));
    await plugin.show(
      message.hashCode,
      message.data['title'] ?? 'Grahvarta Astro',
      message.data['body'] ?? '',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id, _channel.name,
          importance: Importance.high, priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );
  }
}

Future<void> _initLocalNotifications() async {
  await localNotifs.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
    ),
    onDidReceiveNotificationResponse: _onLocalNotificationTap,
  );
  final android = localNotifs.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(_channel);
  // One channel per ringtone + vibration choice for incoming request pushes.
  // The server picks the channel from the astrologer's Sounds & vibration settings.
  for (final sound in const ['classic', 'temple_bell', 'soft_chime', 'marimba', 'digital', 'silent']) {
    for (final vibrate in const [true, false]) {
      await android?.createNotificationChannel(AndroidNotificationChannel(
        'astro_req_${sound}_${vibrate ? 'v1' : 'v0'}',
        'Requests · ${sound.replaceAll('_', ' ')}${vibrate ? '' : ' (no vibration)'}',
        description: 'Incoming chat and call requests',
        importance: Importance.max,
        playSound: sound != 'silent',
        sound: sound == 'silent' ? null : RawResourceAndroidNotificationSound(sound),
        enableVibration: vibrate,
      ));
    }
  }
}

void _handleAstrologerStatusNotification(String type, String? reason, BuildContext? context) {
  final ctx = context ?? navigatorKey.currentContext;
  if (ctx == null) return;

  final isApproved = type == 'astrologer_approved';

  // Refresh the auth provider so the pending screen disappears
  ctx.read<AuthProvider>().refreshAstrologerProfile();

  // Show dialog
  showDialog(
    context: ctx,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(children: [
        Icon(
          isApproved ? Icons.check_circle : Icons.cancel,
          color: isApproved ? AppColors.success : AppColors.error,
          size: 28,
        ),
        const SizedBox(width: 10),
        Text(
          isApproved ? 'Profile Approved!' : 'Profile Not Approved',
          style: const TextStyle(color: AppColors.textPrimary, fontSize: AppFontSize.subsection),
        ),
      ]),
      content: Text(
        isApproved
            ? 'Congratulations! Your astrologer profile has been approved. You can now go online and start accepting consultations.'
            : (reason != null && reason.isNotEmpty
                ? 'Your profile was not approved.\n\nReason: $reason'
                : 'Your astrologer profile was not approved. Please contact support for more information.'),
        style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
      ),
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.pop(_),
          style: ElevatedButton.styleFrom(
            backgroundColor: isApproved ? AppColors.success : AppColors.orange,
          ),
          child: Text(isApproved ? 'Go to Dashboard' : 'OK'),
        ),
      ],
    ),
  );
}

void _listenForegroundMessages(BuildContext context) {
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    final notification = message.notification;
    final type = message.data['type'] as String?;

    // Handle astrologer approval/rejection silently (show dialog instead of banner)
    if (type == 'astrologer_approved' || type == 'astrologer_rejected') {
      _handleAstrologerStatusNotification(type!, message.data['reason'], context);
      return;
    }

    // Incoming requests ring inside the app (Sounds & vibration settings) — no extra banner sound
    if (type == 'consultation_request') return;

    // Show notification for both notification-messages and data-only messages
    final title = notification?.title ?? message.data['title'];
    final body = notification?.body ?? message.data['body'];
    if (title == null && body == null) return;
    localNotifs.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: jsonEncode(message.data), // tap → _onLocalNotificationTap
    );
  });

  // App opened from a tapped notification (background → foreground)
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    final type = message.data['type'] as String?;
    if (type == 'astrologer_approved' || type == 'astrologer_rejected') {
      _handleAstrologerStatusNotification(type!, message.data['reason'], null);
    } else {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) AstroLinks.openNotification(ctx, message.data);
    }
  });
}

/// Tap on a notification the app showed itself (foreground): payload = the push data as JSON.
void _onLocalNotificationTap(NotificationResponse r) {
  final p = r.payload;
  final ctx = navigatorKey.currentContext;
  if (p == null || p.isEmpty || ctx == null) return;
  try {
    AstroLinks.openNotification(ctx, Map<String, dynamic>.from(jsonDecode(p) as Map));
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase init is crash-guarded — app works without it (push notifications just won't fire)
  try {
    await Firebase.initializeApp(options: firebaseWebOptions);
    await AnalyticsService.instance.init(app: 'astrologer');
    FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
    await _initLocalNotifications();

    // Request notification permission (Android 13+)
    await FirebaseMessaging.instance.requestPermission(
      alert: true, badge: true, sound: true, provisional: false,
    );

    // Ensure FCM auto-init is enabled so token is refreshed after re-install
    await FirebaseMessaging.instance.setAutoInitEnabled(true);

    // Handle notification tap when app was fully terminated
    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      final type = initialMessage.data['type'] as String?;
      if (type == 'astrologer_approved' || type == 'astrologer_rejected') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleAstrologerStatusNotification(type!, initialMessage.data['reason'], null);
        });
      } else {
        Future.delayed(const Duration(seconds: 3), () {
          final ctx = navigatorKey.currentContext;
          if (ctx != null) AstroLinks.openNotification(ctx, initialMessage.data);
        });
      }
    }
  } catch (e) {
    debugPrint('Firebase init failed (non-fatal): $e');
  }

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.background,
  ));
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Expired/revoked session mid-use: sign out and go back to Login
  ApiService.onSessionExpired = () async {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;
    await ctx.read<AuthProvider>().logout();
    navigatorKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen(isAstrologerMode: true)), (_) => false);
    final messengerCtx = navigatorKey.currentContext;
    if (messengerCtx != null && messengerCtx.mounted) {
      ScaffoldMessenger.maybeOf(messengerCtx)?.showSnackBar(const SnackBar(content: Text('Your session has expired. Please sign in again.')));
    }
  };

  runApp(const AstroTalkApp());
}

class AstroTalkApp extends StatefulWidget {
  const AstroTalkApp({super.key});

  @override
  State<AstroTalkApp> createState() => _AstroTalkAppState();
}

class _AstroTalkAppState extends State<AstroTalkApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _listenForegroundMessages(context);
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
      ],
      child: Consumer2<LocaleProvider, ThemeProvider>(
        builder: (_, localeProvider, themeProvider, __) => MaterialApp(
          title: 'Grahvarta Astro',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeProvider.isDark ? ThemeMode.dark : ThemeMode.light,
          navigatorKey: navigatorKey,
          navigatorObservers: [AnalyticsService.instance.observer],
          locale: localeProvider.locale,
          supportedLocales: const [
            Locale('en'), Locale('hi'), Locale('ta'),
            Locale('kn'), Locale('ml'), Locale('gu'),
            Locale('mr'), Locale('bn'), Locale('te'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const SplashScreen(),
        ),
      ),
    );
  }
}