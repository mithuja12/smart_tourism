import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:smart_tourism/screens/destination.dart';
import 'package:smart_tourism/screens/parking.dart';

import 'helpers.dart';

Map<String, dynamic> page(Map<String, dynamic>? parking) => {
      'slug': 'bryant-park',
      'weather': {'temperature': 18, 'humidity': 80, 'condition': 'Clouds'},
      'crowd': {
        'crowd_percentage': 20,
        'crowd_level': 'Low',
        'waiting_time': '5-10 min',
        'visitor_reports': 0,
      },
      'open_now': true,
      'opens': '09:00',
      'closes': '18:00',
      'parking': ?parking,
    };

const nearby = {'lat': 10.2321102, 'lon': 77.4913533, 'metres': 130};

void main() {
  const screen = DestinationScreen(destinationName: 'Bryant Park');

  for (final width in [360.0, 1200.0]) {
    testWidgets('shows parking and sends a report at $width', (tester) async {
      late http.Request sent;
      await open(tester, screen, (request) {
        if (request.method == 'GET') {
          return json(page({'nearest': nearby, 'reports': null}));
        }
        sent = request;
        return json({
          'parking': {
            'nearest': nearby,
            'reports': {'when': 'recent', 'easy': 0, 'hard': 1, 'full': 2},
          },
        }, 201);
      }, () async {
        expect(find.textContaining('about 130 m away'), findsOneWidget);
        expect(find.text('Directions'), findsOneWidget);
        expect(find.textContaining('spaces free'), findsNothing);
        await tester.tap(find.text('How was the parking?'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Full'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        expect(sent.url.path, '/parking-reports');
        expect(jsonDecode(sent.body),
            {'place': 'Bryant Park', 'answer': 'full', 'hours_ago': 0});
        expect(find.text('Visitors in the last 2 hours: 2 said full, 1 said hard.'),
            findsOneWidget);
      }, width: width);
    });
  }

  testWidgets('says when no parking is mapped nearby', (tester) async {
    await open(
      tester,
      screen,
      (_) => json(page({
        'nearest': null,
        'reports': {'when': 'usual', 'easy': 3, 'hard': 0, 'full': 0},
      })),
      () async {
        expect(find.textContaining('No parking is mapped'), findsOneWidget);
        expect(find.text('Directions'), findsNothing);
        expect(find.text('Visitors around this time of day: 3 said easy.'),
            findsOneWidget);
      },
      textScale: 2,
    );
  });

  testWidgets('works with a backend that sends no parking', (tester) async {
    await open(tester, screen, (_) => json(page(null)), () async {
      expect(find.text('Quiet now'), findsOneWidget);
      expect(find.text('Parking'), findsNothing);
    });
  });

  test('directions go to the parking area', () {
    expect(directionsTo(10.5, 77.25).toString(),
        'https://www.google.com/maps/dir/?api=1&destination=10.5%2C77.25&travelmode=driving');
  });
}
