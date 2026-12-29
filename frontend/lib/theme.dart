// theme.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's palette. Read it in widgets with `context.colors`.
class AppColors extends ThemeExtension<AppColors> {
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color border;
  final Color hero;
  final Color heroEnd;
  final Color heroBorder;
  final Color shadow;
  final Color text;
  final Color textSoft;
  final Color muted;
  final Color onAccent;
  final Color teal;
  final Color amber;
  final Color red;
  final Color pink;
  final Color violet;

  const AppColors._({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.border,
    required this.hero,
    required this.heroEnd,
    required this.heroBorder,
    required this.shadow,
    required this.text,
    required this.textSoft,
    required this.muted,
    required this.onAccent,
    required this.teal,
    required this.amber,
    required this.red,
    required this.pink,
    required this.violet,
  });

  static const light = AppColors._(
    brightness: Brightness.light,
    background: Color(0xFFF4F7FA),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFDCE5EC),
    hero: Color(0xFFFFFFFF),
    heroEnd: Color(0xFFF3EEFA),
    heroBorder: Color(0xFFE3DAEF),
    shadow: Color(0x14000000),
    text: Color(0xFF13233A),
    textSoft: Color(0xFF455A64),
    muted: Color(0xFF5A6E79),
    onAccent: Color(0xFFFFFFFF),
    teal: Color(0xFF00796B),
    amber: Color(0xFFA84B00),
    red: Color(0xFFC62828),
    pink: Color(0xFF9C27B0),
    violet: Color(0xFF7C4DFF),
  );

  static const dark = AppColors._(
    brightness: Brightness.dark,
    background: Color(0xFF0A1628),
    surface: Color(0xFF0F1E35),
    border: Color(0xFF1E3045),
    hero: Color(0xFF1A0F28),
    heroEnd: Color(0xFF0D0A1E),
    heroBorder: Color(0xFF2A1A40),
    shadow: Color(0x4D000000),
    text: Color(0xFFE8EEFF),
    textSoft: Color(0xFFB0BEC5),
    muted: Color(0xFF8299A6),
    onAccent: Color(0xFF0A1628),
    teal: Color(0xFF00C9B1),
    amber: Color(0xFFFFB347),
    red: Color(0xFFFF5252),
    pink: Color(0xFFE040FB),
    violet: Color(0xFF7C4DFF),
  );

  bool get isDark => brightness == Brightness.dark;

  /// Card accents are defined as bright colours, which are hard to read on
  /// white. This returns the version to use in the current theme.
  Color accent(Color bright) {
    if (isDark) return bright;
    return switch (bright.toARGB32()) {
      0xFF00C9B1 => teal,
      0xFFFFB347 => amber,
      0xFFFF5252 => red,
      0xFFE040FB => pink,
      0xFF69F0AE => const Color(0xFF2E7D32),
      0xFF448AFF => const Color(0xFF1565C0),
      _ => bright,
    };
  }

  /// Card background: the given gradient when dark, a light tint otherwise.
  List<Color> cardGradient(Color bright, List<Color> dark) => isDark
      ? dark
      : [Color.alphaBlend(accent(bright).withAlpha(20), surface), surface];

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}

/// The current theme, saved on the device. Light until the user changes it.
class ThemeController {
  ThemeController._();

  static const _key = 'dark_theme';
  static final mode = ValueNotifier(ThemeMode.light);

  static Future<void> load() async {
    try {
      final saved = await SharedPreferences.getInstance();
      mode.value =
          saved.getBool(_key) ?? false ? ThemeMode.dark : ThemeMode.light;
    } catch (_) {
      // Storage can be blocked, for example in private browsing. Stay light.
    }
  }

  static Future<void> toggle() async {
    final dark = mode.value != ThemeMode.dark;
    mode.value = dark ? ThemeMode.dark : ThemeMode.light;
    try {
      final saved = await SharedPreferences.getInstance();
      await saved.setBool(_key, dark);
    } catch (_) {
      // The theme still changes, it just is not remembered.
    }
  }
}

/// Switches between the light and dark theme.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return IconButton(
      tooltip:
          colors.isDark ? 'Switch to light theme' : 'Switch to dark theme',
      onPressed: ThemeController.toggle,
      icon: Icon(
        colors.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
        color: colors.text,
        size: 20,
      ),
    );
  }
}

ThemeData buildTheme(AppColors colors) {
  TextStyle style(double size, FontWeight weight, double spacing, Color color) =>
      TextStyle(
        fontSize: size,
        fontWeight: weight,
        letterSpacing: spacing,
        color: color,
      );

  final iconBrightness = colors.isDark ? Brightness.light : Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    brightness: colors.brightness,
    extensions: [colors],
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF00C9B1),
      brightness: colors.brightness,
      primary: colors.teal,
      onPrimary: colors.onAccent,
      secondary: colors.amber,
      surface: colors.surface,
      onSurface: colors.text,
    ),
    scaffoldBackgroundColor: colors.background,
    fontFamily: 'Roboto',
    textTheme: TextTheme(
      displayLarge: style(32, FontWeight.w800, -1.2, colors.text),
      displayMedium: style(26, FontWeight.w700, -0.8, colors.text),
      titleLarge: style(20, FontWeight.w700, -0.3, colors.text),
      titleMedium: style(16, FontWeight.w600, 0.1, colors.text),
      bodyLarge: style(15, FontWeight.w400, 0, colors.textSoft),
      bodyMedium: style(13, FontWeight.w400, 0, colors.muted),
      labelLarge: style(14, FontWeight.w600, 0.5, colors.teal),
    ),
    appBarTheme: AppBarTheme(
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: colors.brightness,
        systemNavigationBarColor: colors.background,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      color: colors.surface,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: colors.teal, width: 1.5),
      ),
      hintStyle: TextStyle(color: colors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.teal,
        foregroundColor: colors.onAccent,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
