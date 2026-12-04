import 'dart:convert';
import 'screens/booking/my_bookings_screen.dart';
import 'utils/deep_links.dart';
import 'screens/pooja/pooja_screens.dart';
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

final FlutterLocalNotificationsPlugin localNotifs = FlutterLocalNotificationsPlugin();

// Global navigator key so we can show dialogs from notification callbacks
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

const AndroidNotificationChannel _channel = AndroidNotificationChannel(
  'grahvarta_high_importance',
  'Grahvarta Notifications',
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
      message.data['title'] ?? 'Grahvarta',
      message.data['body'] ?? '',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id, _channel.name,
          importance: Importance.high, priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: jsonEncode(message.data), // opened by _onLocalNotificationTap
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
  // App was started by tapping one of our own (local) notifications
  final launch = await localNotifs.getNotificationAppLaunchDetails();
  if (launch?.didNotificationLaunchApp == true && launch!.notificationResponse != null) {
    Future.delayed(const Duration(seconds: 3), () => _onLocalNotificationTap(launch.notificationResponse!));
  }
  await localNotifs
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(_channel);
}

void _listenForegroundMessages(BuildContext context) {
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    final notification = message.notification;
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
      payload: jsonEncode(message.data), // tap → deep link (_onLocalNotificationTap)
    );
  });
}

/// Opens what a tapped push is about: its deep link (every backend push carries one) or a page by type.
void _openFromPush(Map<String, dynamic> data) {
  final ctx = navigatorKey.currentContext;
  if (ctx == null) return;
  DeepLinks.openNotification(ctx, data);
}

/// Tap on a notification shown by the app itself (foreground / data-only): payload = the push data as JSON.
void _onLocalNotificationTap(NotificationResponse r) {
  final p = r.payload;
  if (p == null || p.isEmpty) return;
  try {
    _openFromPush(Map<String, dynamic>.from(jsonDecode(p) as Map));
  } catch (_) {}
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase init is crash-guarded — user works without it (push notifications just won't fire)
  try {
    await Firebase.initializeApp(options: firebaseWebOptions);
    await AnalyticsService.instance.init(app: 'user');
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
      debugPrint('[FCM] App opened from terminated state via notification: ${initialMessage.data}');
      // After the first frames (splash → home), open the screen the push is about
      Future.delayed(const Duration(seconds: 3), () => _openFromPush(initialMessage.data));
    }
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _openFromPush(m.data));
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
    navigatorKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    final messengerCtx = navigatorKey.currentContext;
    if (messengerCtx != null && messengerCtx.mounted) {
      ScaffoldMessenger.maybeOf(messengerCtx)?.showSnackBar(const SnackBar(content: Text('Your session has expired. Please sign in again.')));
    }
  };

  runApp(const AstroTalkApp());
  DeepLinks.listen(navigatorKey); // grahvarta://… and https://grahvarta.com/app/… links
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
          title: 'Grahvarta',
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