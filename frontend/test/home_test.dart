import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:smart_tourism/screens/destination.dart';
import 'package:smart_tourism/screens/home.dart';

import 'helpers.dart';

final places = [
  place('lake', 'Test Lake', category: 'lake', wait: 38, level: 'High', better: {
    'day': 'today', 'hour': 13, 'wait_minutes': 20, 'saves_minutes': 18,
  }),
  place('closed', 'Closed Museum', category: 'museum', open: false),
  place('park', 'Test Park', wait: 8),
];

void main() {
  http.Response now(http.Request request) => switch (request.url.path) {
        '/now' => json({
            'weather': {'temperature': 15.6, 'description': 'light rain'},
            'places': places,
          }),
        '/lookup' => json(request.url.queryParameters['q'] == 'tets lake'
            ? {'did_you_mean': ['Test Lake'], 'on_map': []}
            : request.url.queryParameters['q'] == 'Hill Hotel'
                ? {
                    'did_you_mean': [],
                    'on_map': [
                      {
                        'name': 'Hill Hotel',
                        'address': 'Lake Road',
                        'nearest': 'Test Park',
                        'nearest_km': 0.4,
                      },
                    ],
                  }
                : {'did_you_mean': [], 'on_map': []}),
        _ => http.Response('', 503),
      };

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('lists open places first, shortest wait on top', (tester) async {
    await open(tester, const HomeScreen(), now, () async {
      expect(find.textContaining('16°C, light rain'), findsOneWidget);
      expect(top(tester, 'Test Park'), lessThan(top(tester, 'Test Lake')));
      expect(top(tester, 'Test Lake'), lessThan(top(tester, 'Closed Museum')));
      expect(find.text('38 min wait'), findsOneWidget);
      expect(find.text('Better at 13:00, about 20 min'), findsOneWidget);
      expect(find.text('Busy'), findsOneWidget);
      expect(find.text('Probably closed, opens 09:00'), findsOneWidget);
      expect(find.textContaining('not live counts'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Lakes'));
      await tester.pumpAndSettle();
      expect(find.text('Test Park'), findsNothing);
    });
  });

  testWidgets('a search with no match gets a useful answer', (tester) async {
    await open(tester, const HomeScreen(), now, () async {
      Future<void> search(String query) async {
        await tester.enterText(find.byType(TextField), query);
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
      }

      await search('Eiffel Tower');
      expect(find.textContaining('could not find "Eiffel Tower"'), findsOneWidget);
      await search('Hill Hotel');
      expect(find.textContaining('no crowd estimates for them'), findsOneWidget);
      expect(find.text('Nearest place we cover: Test Park, 0.4 km'), findsOneWidget);
      await search('tets lake');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Test Lake'));
      await tester.pumpAndSettle();
      expect(find.byType(DestinationScreen), findsOneWidget);
    });
  });

  testWidgets('offers a retry when places cannot be loaded', (tester) async {
    await open(tester, const HomeScreen(), (_) => http.Response('', 503), () async {
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  testWidgets('works with large text and meets tap target guidelines',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, const HomeScreen(), now, () async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }, textScale: 1.6);
    semantics.dispose();
  });

  for (final width in [700.0, 900.0, 1440.0]) {
    testWidgets('shows cards side by side at $width', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, const HomeScreen(), now, () async {
        expect(tester.takeException(), isNull);
        expect(top(tester, 'Test Park'), top(tester, 'Test Lake'));
        expect(find.text('Busy, 38 min wait'), findsOneWidget);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }, width: width);
      semantics.dispose();
    });
  }
}
