import 'package:flutter/material.dart';
import 'core/session.dart';
import 'core/ui.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Session.instance.restore();
  runApp(const AdminApp());
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'GrahVarta Admin',
        debugShowCheckedModeBanner: false,
        theme: adminTheme(),
        home: ListenableBuilder(
          listenable: Session.instance,
          builder: (context, _) {
            final s = Session.instance;
            if (!s.ready) return const Scaffold(body: Center(child: CircularProgressIndicator(color: C.orange)));
            // A new key on sign-in/out drops every screen of the previous session
            return s.signedIn ? HomeScreen(key: ValueKey(s.admin?['id'])) : const LoginScreen();
          },
        ),
      );
}
