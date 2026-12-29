// theme.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's palette: hill mist and shola green, with the violet of the
/// Kurinji flower for anything you can press. Read it with `context.colors`.
class AppColors extends ThemeExtension<AppColors> {
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color border;
  final Color text;
  final Color textSoft;
  final Color muted;
  final Color primary;
  final Color onPrimary;

  // Crowd levels. Always shown together with a word, never by colour alone.
  final Color quiet;
  final Color moderate;
  final Color busy;

  const AppColors._({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.border,
    required this.text,
    required this.textSoft,
    required this.muted,
    required this.primary,
    required this.onPrimary,
    required this.quiet,
    required this.moderate,
    required this.busy,
  });

  static const light = AppColors._(
    brightness: Brightness.light,
    background: Color(0xFFF1F5F2),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFCFDAD3),
    text: Color(0xFF14231C),
    textSoft: Color(0xFF3A4C43),
    muted: Color(0xFF54655C),
    primary: Color(0xFF4A4593),
    onPrimary: Color(0xFFFFFFFF),
    quiet: Color(0xFF1C6A40),
    moderate: Color(0xFF875000),
    busy: Color(0xFFAB2C22),
  );

  static const dark = AppColors._(
    brightness: Brightness.dark,
    background: Color(0xFF0F1713),
    surface: Color(0xFF18231D),
    border: Color(0xFF33443B),
    text: Color(0xFFE8F0EB),
    textSoft: Color(0xFFC2CFC8),
    muted: Color(0xFF9AACA2),
    primary: Color(0xFFB6B1F4),
    onPrimary: Color(0xFF1B1840),
    quiet: Color(0xFF7FCF9E),
    moderate: Color(0xFFF0B45E),
    busy: Color(0xFFFF9A8C),
  );

  bool get isDark => brightness == Brightness.dark;

  Color crowd(String? level) => switch (level) {
        'High' => busy,
        'Medium' => moderate,
        'Low' => quiet,
        _ => muted,
      };

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}

/// The word shown for a crowd level from the backend.
String crowdWord(String? level) => switch (level) {
      'High' => 'Busy',
      'Medium' => 'Moderate',
      'Low' => 'Quiet',
      _ => 'Unknown',
    };

/// Keeps content readable on wide screens.
class PageWidth extends StatelessWidget {
  final Widget child;

  const PageWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: child,
        ),
      );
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
    final dark = context.colors.isDark;
    return IconButton(
      tooltip: dark ? 'Switch to light theme' : 'Switch to dark theme',
      onPressed: ThemeController.toggle,
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
  }
}

ThemeData buildTheme(AppColors colors) {
  TextStyle style(double size, FontWeight weight, Color color, [double height = 1.4]) =>
      TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
      );

  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  const label = TextStyle(
    fontFamily: 'HindMadurai',
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );
  const minimum = Size(48, 48); // comfortable to tap
  final iconBrightness = colors.isDark ? Brightness.light : Brightness.dark;
  OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    visualDensity: VisualDensity.standard, // same tap targets on desktop
    brightness: colors.brightness,
    extensions: [colors],
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF4A4593),
      brightness: colors.brightness,
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      surface: colors.surface,
      onSurface: colors.text,
      error: colors.busy,
    ),
    scaffoldBackgroundColor: colors.background,
    fontFamily: 'HindMadurai',
    dividerTheme: DividerThemeData(color: colors.border, space: 1, thickness: 1),
    textTheme: TextTheme(
      displaySmall: style(34, FontWeight.w700, colors.text, 1.15),
      headlineSmall: style(24, FontWeight.w700, colors.text, 1.25),
      titleLarge: style(20, FontWeight.w700, colors.text, 1.3),
      titleMedium: style(17, FontWeight.w600, colors.text),
      bodyLarge: style(16, FontWeight.w400, colors.textSoft, 1.5),
      bodyMedium: style(15, FontWeight.w400, colors.textSoft, 1.45),
      bodySmall: style(14, FontWeight.w400, colors.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.background,
      foregroundColor: colors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: style(18, FontWeight.w700, colors.text)
          .copyWith(fontFamily: 'HindMadurai'),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: colors.brightness,
        systemNavigationBarColor: colors.background,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      border: field(colors.border),
      enabledBorder: field(colors.border),
      focusedBorder: field(colors.primary, 2),
      hintStyle: TextStyle(color: colors.muted),
      labelStyle: TextStyle(color: colors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: minimum,
        shape: shape,
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minimum,
        shape: shape,
        textStyle: label,
        foregroundColor: colors.primary,
        side: BorderSide(color: colors.muted),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minimum, shape: shape, textStyle: label),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surface,
      selectedColor: colors.primary,
      checkmarkColor: colors.onPrimary,
      side: BorderSide(color: colors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      labelStyle: TextStyle(
        fontFamily: 'HindMadurai',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? colors.onPrimary
                : colors.text),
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
