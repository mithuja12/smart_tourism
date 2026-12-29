import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_tourism/auth.dart';
import 'package:smart_tourism/main.dart';
import 'package:smart_tourism/screens/home.dart';
import 'package:smart_tourism/screens/sign_in.dart';

import 'helpers.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// A small backend that remembers trips and favourites.
  Future<void> runApp(WidgetTester tester, Future<void> Function(List<http.Request>) body,
      {FakeAuth? auth}) async {
    addTearDown(() {
      Auth.use(null);
      Auth.guest.value = false;
    });
    tester.view.physicalSize = const Size(400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = <http.Request>[];
    final trips = <Map<String, dynamic>>[];
    await http.runWithClient(() async {
      Auth.use(auth); // here, so that its requests also use the fake backend
      await tester.pumpWidget(const SmartTourismApp());
      await tester.pumpAndSettle();
      await body(requests);
    }, () => MockClient((request) async {
          requests.add(request);
          final path = request.url.path;
          if (path == '/now') {
            return json({
              'weather': null,
              'places': [place('a', 'Alpha Park'), place('z', 'Zeta Park', wait: 38)],
            });
          }
          if (path == '/plan') {
            return json({
              'region': 'Kodaikanal', 'days': [], 'not_scheduled': [],
              'total_wait_minutes': 0, 'total_drive_minutes': 0, 'assumptions': [],
            });
          }
          if (path == '/me/favourites') return json(['z']);
          if (path == '/me/trips' && request.method == 'POST') {
            trips.add({'id': 7, ...jsonDecode(request.body) as Map<String, dynamic>});
            return json({'id': 7}, 201);
          }
          if (path == '/me/trips') return json(trips);
          if (request.method == 'DELETE') {
            trips.clear();
            return http.Response('', 204);
          }
          return http.Response('', 503);
        }));
  }

  Future<void> fill(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  testWidgets('signs in with email, and shows mistakes', (tester) async {
    await runApp(tester, (requests) async {
      final button = find.widgetWithText(FilledButton, 'Sign in');
      await fill(tester, 'nonsense', '');
      await tap(tester, button);
      expect(find.text('Enter your email address'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);

      await fill(tester, 'ann@example.com', 'wrong');
      await tap(tester, button);
      expect(find.text('Invalid login credentials'), findsOneWidget);

      await fill(tester, 'ann@example.com', 'correct-horse');
      await tap(tester, button);
      expect(find.byType(HomeScreen), findsOneWidget);
      // Her favourite comes first, although it has the longer wait.
      expect(tester.getTopLeft(find.textContaining('Zeta Park')).dy,
          lessThan(tester.getTopLeft(find.textContaining('Alpha Park')).dy));
      final asked = requests.firstWhere((r) => r.url.path == '/me/favourites');
      expect(asked.headers['Authorization'], 'Bearer token-1');
    }, auth: FakeAuth());
  });

  testWidgets('a new account may need its email confirmed', (tester) async {
    await runApp(tester, (_) async {
      await tap(tester, find.text('New here? Create an account'));
      await fill(tester, 'ann@example.com', 'short');
      await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
      expect(find.text('Use at least 8 characters'), findsOneWidget);
      await fill(tester, 'ann@example.com', 'long-enough');
      await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
      expect(find.textContaining('Check ann@example.com'), findsOneWidget);
    }, auth: FakeAuth()..confirmEmail = true);
  });

  testWidgets('a guest can sign in later to save a trip', (tester) async {
    await runApp(tester, (_) async {
      await tap(tester, find.text('Continue without an account'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getBool('guest'), isTrue);

      await tap(tester, find.text('Plan a trip'));
      await tap(tester, find.text('Create my plan'));
      await tap(tester, find.text('Save this trip'));
      expect(find.byType(SignInScreen), findsOneWidget);
      await tap(tester, find.text('Continue with Google'));
      expect(find.text('Saved to your account'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tap(tester, find.byType(BackButton));

      await tap(tester, find.byTooltip('Your account'));
      expect(find.text('google@example.com'), findsOneWidget);
      await tap(tester, find.textContaining('Kodaikanal, '));
      expect(find.textContaining('may have changed since'), findsOneWidget);
      await tap(tester, find.byType(BackButton));

      await tap(tester, find.byIcon(Icons.delete_outline_rounded));
      await tap(tester, find.text('Delete'));
      expect(find.textContaining('No trips yet'), findsOneWidget);
      await tap(tester, find.text('Sign out'));
      expect(Auth.user.value, isNull);
      expect(Auth.favourites.value, isEmpty);
      expect(find.byTooltip('Sign in'), findsOneWidget);
    }, auth: FakeAuth());
  });

  testWidgets('without account settings the app opens directly', (tester) async {
    await runApp(tester, (_) async {
      expect(find.byType(HomeScreen), findsOneWidget);
      await tap(tester, find.byTooltip('Sign in'));
      expect(find.textContaining('not connected in this version'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    });
  });

  test('explains links that did not sign the user in', () {
    String? explain(String url) => Auth.explainLink(Uri.parse(url));
    expect(explain('http://localhost:3000/'), isNull);
    expect(explain('http://localhost:3000/?code=abc'), contains('is confirmed'));
    expect(explain('http://localhost:3000/#error=access_denied&error_code=otp_expired'),
        contains('expired'));
  });
}
