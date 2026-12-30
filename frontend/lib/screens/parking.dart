// parking.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens driving directions from wherever the visitor is.
Uri directionsTo(num lat, num lon) => Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '$lat,$lon',
      'travelmode': 'driving',
    });

/// The nearest mapped parking and what visitors say about it.
class ParkingInfo extends StatelessWidget {
  final Map<String, dynamic> parking;
  final VoidCallback onReport;

  const ParkingInfo({super.key, required this.parking, required this.onReport});

  static String _said(Map<String, dynamic>? reports) {
    if (reports == null) return 'No visitor reports for this time yet.';
    final counts = [
      for (final MapEntry(key: answer, value: word)
          in const {'full': 'full', 'hard': 'hard', 'easy': 'easy'}.entries)
        if (reports[answer] != 0) '${reports[answer]} said $word',
    ].join(', ');
    return reports['when'] == 'recent'
        ? 'Visitors in the last 2 hours: $counts.'
        : 'Visitors around this time of day: $counts.';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final nearest = parking['nearest'] as Map<String, dynamic>?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Parking', style: text.titleLarge),
        const SizedBox(height: 4),
        Text(
          nearest == null
              ? 'No parking is mapped within 500 m. Ask locally before you drive up.'
              : 'Nearest mapped parking: about ${nearest['metres']} m away '
                  'in a straight line.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 4),
        Text(_said(parking['reports'] as Map<String, dynamic>?),
            style: text.bodyLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            if (nearest != null)
              FilledButton.icon(
                onPressed: () => launchUrl(
                  directionsTo(nearest['lat'] as num, nearest['lon'] as num),
                ),
                icon: const Icon(Icons.directions_rounded, size: 20),
                label: const Text('Directions'),
              ),
            OutlinedButton(
              onPressed: onReport,
              child: const Text('How was the parking?'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          nearest == null
              ? 'Reports are not checked.'
              : 'Map data © OpenStreetMap contributors. Check the signs before '
                  'you park. Reports are not checked.',
          style: text.bodySmall,
        ),
      ],
    );
  }
}
