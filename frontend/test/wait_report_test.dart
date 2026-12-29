import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:smart_tourism/screens/destination.dart';

import 'helpers.dart';

Map<String, dynamic> crowd(int percentage, String level, String wait, int reports) => {
      'crowd_percentage': percentage,
      'crowd_level': level,
      'waiting_time': wait,
      'parking_available': 30,
      'parking_total': 60,
      'visitor_reports': reports,
    };

void main() {
  Future<void> openPlace(
    WidgetTester tester,
    http.Response Function(http.Request) report,
    Future<void> Function() body,
  ) =>
      open(tester, const DestinationScreen(destinationName: 'Bryant Park'),
          (request) {
        if (request.method == 'POST') return report(request);
        return json({
          'slug': 'bryant-park',
          'weather': {'temperature': 18, 'humidity': 80, 'condition': 'Clouds'},
          'crowd': crowd(20, 'Low', '5-10 min', 0),
          'ai_recommendation': 'Go early.',
          'ai_source': 'gemini',
          'open_now': true,
          'better_hour': {
            'day': 'tomorrow', 'hour': 9, 'wait_minutes': 8, 'saves_minutes': 12,
          },
          'opens': '09:00',
          'closes': '18:00',
          'outlook': {
            'day': 'today',
            'current_hour': 10,
            'hours': [
              for (var hour = 9; hour < 18; hour++)
                {
                  'hour': hour,
                  'crowd_level': hour < 12 ? 'Low' : 'High',
                  'crowd_percentage': hour * 5,
                  'wait_minutes': hour < 12 ? 8 : 38,
                },
            ],
            'best': {'hour': 11, 'wait_minutes': 8},
          },
        });
      }, body);

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('sends the wait and shows the updated estimate', (tester) async {
    late http.Request sent;
    await openPlace(tester, (request) {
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
      expect(find.text('Quiet now'), findsOneWidget);
      expect(find.text('Quietest around 11:00, about 8 min wait.'), findsOneWidget);
      expect(find.text('Written by AI from the details above.'), findsOneWidget);
      await tap(tester, 'How long did you wait?');
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Send'))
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
      expect(find.text('An estimate, adjusted using 1 visitor report.'), findsOneWidget);

      expect(find.textContaining('Go here instead'), findsOneWidget);
      expect(find.text('About 14 min drive, 8 min wait'), findsOneWidget);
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
    await openPlace(tester, (_) => http.Response('', 429), () async {
      await tap(tester, 'How long did you wait?');
      await tap(tester, 'No wait');
      await tap(tester, 'Send');
      expect(find.textContaining('reported just now'), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);
      expect(find.textContaining('No visitor reports'), findsOneWidget);
    });
  });

  testWidgets('says when to come instead', (tester) async {
    await openPlace(tester, (_) => http.Response('', 503), () async {
      expect(find.text('Come tomorrow 09:00 instead'), findsOneWidget);
      expect(find.textContaining('12 min less than now'), findsOneWidget);
    });
  });
}
