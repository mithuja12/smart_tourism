import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:smart_tourism/screens/home.dart';
import 'package:smart_tourism/screens/planner.dart';

import 'helpers.dart';

final places = [
  place('bryant-park', 'Bryant Park'),
  place('guna-caves', 'Guna Caves'),
];

final plan = {
  'region': 'Kodaikanal',
  'days': [
    {
      'date': '2027-01-01',
      'busy_because': ["New Year's Day", 'Long weekend'],
      'leave_at': '08:00',
      'back_by': '14:20',
      'stops': [
        {
          'slug': 'guna-caves',
          'name': 'Guna Caves',
          'arrive': '13:10',
          'leave': '14:00',
          'drive_minutes': 21,
          'wait_minutes': 38,
          'crowd_level': 'High',
          'weather': {'temperature': 15.6, 'description': 'light rain'},
          'lunch_before': true,
          'hours_verified': false,
          'note': 'May be closed on Mondays.',
          'reason': '',
        },
      ],
    },
    {
      'date': '2027-01-02',
      'busy_because': <String>[],
      'leave_at': null,
      'back_by': null,
      'stops': <Object>[],
    },
  ],
  'not_scheduled': ['Bryant Park'],
  'total_drive_minutes': 42,
  'total_wait_minutes': 78,
  'assumptions': ['Crowds are estimates.'],
};

void main() {
  testWidgets('sends the chosen days and places, then shows the plan',
      (tester) async {
    late Uri asked;
    await open(tester, PlannerScreen(places: places), (request) async {
      asked = request.url;
      return json(plan);
    }, () async {
      await tester.tap(find.text('Bryant Park')); // unselect
      await tester.tap(find.byTooltip('More days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create my plan'));
      await tester.pumpAndSettle();

      expect(asked.path, '/plan');
      expect(asked.queryParametersAll['place'], ['guna-caves']);
      expect(asked.queryParameters['days'], '3');
      expect(asked.queryParameters['region'], 'kodaikanal');
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      expect(DateTime.parse(asked.queryParameters['start_date']!), tomorrow);

      expect(find.text('Day 1 · Fri, 1 Jan 2027'), findsOneWidget);
      expect(find.textContaining("New Year's Day, Long weekend"), findsOneWidget);
      expect(find.text('Busy, about 38 min wait'), findsOneWidget);
      expect(find.text('light rain, 16°C'), findsOneWidget);
      expect(find.text('Lunch break, 1 hour'), findsOneWidget);
      expect(find.text('1 h 18 min'), findsOneWidget);
      expect(find.textContaining('Not enough time for: Bryant Park'), findsOneWidget);
      expect(find.text('Nothing scheduled. This day is free.'), findsOneWidget);

      // Changing the form removes a plan that no longer matches it.
      await tester.tap(find.byTooltip('Fewer days'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Day 1'), findsNothing);
    });
  });

  testWidgets('scrolls to the finished plan', (tester) async {
    await open(tester, PlannerScreen(places: places), (_) => json(plan), () async {
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create my plan'));
      await tester.tap(find.text('Create my plan'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Estimated waiting')).dy, lessThan(300));
    });
  });

  testWidgets('needs a place, and shows errors', (tester) async {
    await open(tester, PlannerScreen(places: places),
        (_) async => http.Response('', 503), () async {
      await tester.tap(find.text('Create my plan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Server error (503)'), findsOneWidget);

      await tester.tap(find.text('Bryant Park'));
      await tester.tap(find.text('Guna Caves'));
      await tester.pumpAndSettle();
      expect(find.text('Choose at least one place'), findsOneWidget);
    });
  });

  testWidgets('plans from the chosen hotel and hours', (tester) async {
    final asked = <Uri>[];
    await open(tester, PlannerScreen(places: places), (request) async {
      asked.add(request.url);
      if (request.url.path == '/plan') return json(plan);
      return json([
        {'name': 'Hill Hotel', 'address': 'Lake Road', 'lat': 10.25, 'lon': 77.5},
      ]);
    }, () async {
      await tester.tap(find.textContaining('Town centre'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Type at least 3 letters.'), findsOneWidget);
      expect(asked, isEmpty);

      await tester.enterText(find.byType(TextField), 'hill');
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      expect(asked.single.queryParameters, {'region': 'kodaikanal', 'q': 'hill'});
      await tester.tap(find.text('Hill Hotel'));
      await tester.pumpAndSettle();

      Future<void> setHour(String button, String hour) async {
        await tester.tap(find.textContaining(button));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.keyboard_outlined));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, hour);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }

      await setHour('Leave at', '19');
      expect(find.text('Return must be after leaving'), findsOneWidget);
      await setHour('Leave at', '10');
      await tester.tap(find.text('Create my plan'));
      await tester.pumpAndSettle();
      final sent = asked.last.queryParameters;
      expect(sent['day_start'], '10:00');
      expect(sent['day_end'], '18:30');
      expect(sent['start_lat'], '10.25');
      expect(sent['start_lon'], '77.5');

      await tester.tap(find.byTooltip('Use the town centre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create my plan'));
      await tester.pumpAndSettle();
      expect(asked.last.queryParameters.containsKey('start_lat'), isFalse);
    });
  });

  testWidgets('switching town switches the places', (tester) async {
    final all = [...places, place('doddabetta', 'Doddabetta Peak', region: 'Ooty')];
    await open(tester, PlannerScreen(places: all), (_) async => json(plan),
        () async {
      expect(find.text('Doddabetta Peak'), findsNothing);
      await tester.tap(find.text('Ooty'));
      await tester.pumpAndSettle();
      expect(find.text('Doddabetta Peak'), findsOneWidget);
      expect(find.text('Guna Caves'), findsNothing);
    });
  });

  testWidgets('leaving while a plan loads is safe', (tester) async {
    final pending = Completer<http.Response>();
    await open(tester, PlannerScreen(places: places), (_) => pending.future,
        () async {
      await tester.tap(find.text('Create my plan'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      pending.complete(json(plan));
      await tester.pump(const Duration(minutes: 2));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('opens from the home screen', (tester) async {
    await open(
      tester,
      const HomeScreen(),
      (_) async => json(
        {'weather': null, 'places': places},
      ),
      () async {
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(find.text('Plan a trip'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(PlannerScreen), findsOneWidget);
        expect(find.text('Create my plan'), findsOneWidget);
      },
    );
  });

  testWidgets('shows the plan beside the form on a wide screen', (tester) async {
    await open(tester, PlannerScreen(places: places), (_) => json(plan), () async {
      expect(find.textContaining('2 chosen'), findsOneWidget);
      await tester.tap(find.text('Bryant Park'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 chosen'), findsOneWidget);
      await tester.tap(find.text('Create my plan'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('chosen'), findsNothing);
      expect(tester.getTopLeft(find.text('Estimated waiting')).dx,
          greaterThan(tester.getTopRight(find.text('Create my plan')).dx));
      await tester.tap(find.text('Change places'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 chosen'), findsOneWidget);
    }, width: 1440);
  });

  group('comparison with nearest first', () {
    Map<String, dynamic> compared(int? saved, List<String> missed) => {
          ...plan,
          'comparison': {
            'wait_minutes': 96,
            'drive_minutes': 40,
            'saved_minutes': saved,
            'missed': missed,
            'stops': [
              if (missed.isEmpty)
                {
                  'slug': 'guna-caves', 'day': 1, 'arrive': '11:00',
                  'wait_minutes': 96, 'crowd_level': 'High',
                },
            ],
          },
        };

    Future<void> show(WidgetTester tester, Map<String, dynamic> plan,
            Future<void> Function() body) =>
        open(tester, Scaffold(body: ListView(children: [PlanView(plan: plan)])),
            (_) => http.Response('', 503), body, textScale: 1.3);

    testWidgets('shows the saving and both orders', (tester) async {
      await show(tester, compared(18, []), () async {
        expect(tester.takeException(), isNull);
        expect(find.text('About 18 min less waiting'), findsOneWidget);
        expect(find.text('1 h 18 min waiting, estimated'), findsOneWidget);
        await tester.tap(find.text('Nearest first'));
        await tester.pumpAndSettle();
        expect(find.text('1 h 36 min waiting, estimated'), findsOneWidget);
        expect(find.text('Day 1 11:00'), findsOneWidget);
      });
    });

    testWidgets('does not claim a saving that is not there', (tester) async {
      await show(tester, compared(0, []), () async {
        expect(find.text('Nearest first is just as good here'), findsOneWidget);
        expect(find.textContaining('less waiting'), findsNothing);
      });
      final rainy = compared(-18, []);
      (rainy['comparison'] as Map)['dry_stops_gained'] = 1;
      await show(tester, rainy, () async {
        expect(find.text('Keeps 1 stop out of the rain'), findsOneWidget);
        expect(find.textContaining('about 18 min longer'), findsOneWidget);
      });
      await show(tester, compared(null, ['Guna Caves']), () async {
        expect(find.text('Fits in one more place'), findsOneWidget);
        expect(find.textContaining('less waiting'), findsNothing);
      });
    });
  });
}
