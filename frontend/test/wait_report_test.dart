import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_tourism/screens/destination.dart';
import 'package:smart_tourism/theme.dart';

Map<String, dynamic> crowd(int percentage, String level, String wait, int reports) => {
      'crowd_percentage': percentage,
      'crowd_level': level,
      'waiting_time': wait,
      'parking_available': 30,
      'parking_total': 60,
      'visitor_reports': reports,
    };

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) report,
    Future<void> Function() body,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(AppColors.light),
        home: const DestinationScreen(destinationName: 'Bryant Park'),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await body();
    }, () => MockClient((request) async {
          if (request.method == 'POST') return report(request);
          return http.Response(
            jsonEncode({
              'weather': {'temperature': 18, 'humidity': 80, 'condition': 'Clouds'},
              'crowd': crowd(20, 'Low', '5-10 min', 0),
              'ai_recommendation': 'Go early.',
              'open_now': false,
              'opens': '09:00',
              'closes': '18:00',
            }),
            200,
          );
        }));
  }

  // The screen has endless animations, so pumpAndSettle would never finish.
  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('sends the wait and shows the updated estimate', (tester) async {
    late http.Request sent;
    await open(tester, (request) async {
      sent = request;
      return http.Response(
        jsonEncode({
          'crowd': crowd(70, 'High', '~32 min', 1),
          'alternatives': [
            {'name': 'Pine Forest', 'drive_minutes': 14, 'wait_minutes': 8},
          ],
        }),
        201,
      );
    }, () async {
      expect(find.textContaining('No visitor reports'), findsOneWidget);
      expect(find.textContaining('Go here instead'), findsNothing);
      expect(find.textContaining('09:00 to 18:00 (not confirmed)'), findsOneWidget);
      await tap(tester, 'How long did you wait?');
      expect(
        tester
            .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Send'))
            .enabled,
        isFalse,
      );
      await tap(tester, '45 min');
      await tap(tester, '1 hour ago');
      await tap(tester, 'Send');

      expect(sent.url.path, '/reports');
      expect(jsonDecode(sent.body),
          {'place': 'Bryant Park', 'wait_minutes': 45, 'hours_ago': 1});
      expect(find.text('Send'), findsNothing);
      expect(find.textContaining('Thank you'), findsOneWidget);
      expect(find.textContaining('~32 min'), findsWidgets);
      expect(find.text('Estimate, adjusted using 1 visitor report.'), findsOneWidget);

      expect(find.textContaining('Go here instead'), findsOneWidget);
      expect(find.text('About 14 min drive, 8 min wait (estimates)'), findsOneWidget);
      await tap(tester, 'Pine Forest');
      expect(
        tester
            .widget<DestinationScreen>(find.byType(DestinationScreen).last)
            .destinationName,
        'Pine Forest',
      );
    });
  });

  testWidgets('keeps the form open when sending fails', (tester) async {
    await open(tester, (_) async => http.Response('', 429), () async {
      await tap(tester, 'How long did you wait?');
      await tap(tester, 'No wait');
      await tap(tester, 'Send');
      expect(find.textContaining('reported just now'), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);
      expect(find.textContaining('No visitor reports'), findsOneWidget);
    });
  });
}
