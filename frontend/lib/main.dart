import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'auth.dart';
import 'screens/home.dart';
import 'screens/sign_in.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  await Future.wait([ThemeController.load(), Auth.load()]);
  runApp(const SmartTourismApp());
}

class SmartTourismApp extends StatelessWidget {
  const SmartTourismApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: ThemeController.mode,
      builder: (context, mode, _) => MaterialApp(
        title: 'Smart Tourism',
        debugShowCheckedModeBanner: false,
        themeMode: mode,
        theme: buildTheme(AppColors.light),
        darkTheme: buildTheme(AppColors.dark),
        home: const _Start(),
      ),
    );
  }
}

/// Asks people to sign in once, unless they chose to continue as a guest.
class _Start extends StatelessWidget {
  const _Start();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Auth.user, Auth.guest]),
        builder: (context, _) =>
            Auth.enabled && Auth.user.value == null && !Auth.guest.value
                ? const SignInScreen(first: true)
                : const HomeScreen(),
      );
}
