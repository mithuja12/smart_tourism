import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_tourism/screens/home.dart';
import 'package:smart_tourism/theme.dart';

void main() {
  Future<void> openHome(WidgetTester tester, MockClient client) =>
      http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(theme: buildTheme(AppColors.light), home: const HomeScreen()));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
      }, () => client);

  testWidgets('lists the places sent by the backend', (tester) async {
    await openHome(
      tester,
      MockClient((request) async {
        final body = request.url.path == '/places'
            ? [
                {
                  'name': 'Test Lake',
                  'category': 'lake',
                  'region': 'Ooty',
                  'state': 'Tamil Nadu',
                },
              ]
            : {'ai_recommendation': 'Go early.'};
        return http.Response(jsonEncode(body), 200);
      }),
    );
    expect(find.text('Test Lake'), findsOneWidget);
    expect(find.text('Ooty, Tamil Nadu'), findsOneWidget);
    expect(find.text('Go early.'), findsOneWidget);
  });

  testWidgets('offers a retry when places cannot be loaded', (tester) async {
    await openHome(tester, MockClient((_) async => http.Response('', 503)));
    expect(find.text('Retry'), findsOneWidget);
  });
}
