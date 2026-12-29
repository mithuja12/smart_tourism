import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_tourism/main.dart';
import 'package:smart_tourism/theme.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
}

void main() {
  setUp(() => ThemeController.mode.value = ThemeMode.light);

  Color background(WidgetTester tester) =>
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor!;

  Future<void> openApp(WidgetTester tester) => http.runWithClient(() async {
        await tester.pumpWidget(const SmartTourismApp());
        await tester.pump(const Duration(seconds: 2));
      }, () => MockClient((_) async => http.Response('', 503)));

  testWidgets('starts light, even on a device set to dark', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await ThemeController.load();
    await openApp(tester);
    expect(background(tester), AppColors.light.background);
  });

  testWidgets('the toggle changes the theme and remembers it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await openApp(tester);

    await tester.tap(find.byTooltip('Switch to dark theme'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(background(tester), AppColors.dark.background);

    ThemeController.mode.value = ThemeMode.light; // as in a fresh start
    await ThemeController.load();
    expect(ThemeController.mode.value, ThemeMode.dark);

    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Switch to light theme'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(background(tester), AppColors.light.background);
  });

  test('text is readable in both themes', () {
    const accents = [
      Color(0xFF00C9B1), Color(0xFFFFB347), Color(0xFFFF5252), //
      Color(0xFFE040FB), Color(0xFF69F0AE), Color(0xFF448AFF),
    ];
    for (final c in [AppColors.light, AppColors.dark]) {
      for (final color in [c.text, c.textSoft, c.muted, ...accents.map(c.accent)]) {
        for (final behind in [c.background, c.surface]) {
          expect(
            contrast(color, behind),
            greaterThanOrEqualTo(4.5),
            reason: '$color on $behind (${c.brightness})',
          );
        }
      }
      expect(contrast(c.onAccent, c.teal), greaterThanOrEqualTo(4.5));
    }
  });
}
