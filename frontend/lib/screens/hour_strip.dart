// hour_strip.dart
import 'package:flutter/material.dart';
import '../layout.dart';
import '../theme.dart';

String _clock(int hour) => '${'$hour'.padLeft(2, '0')}:00';

/// The estimated crowd for each opening hour, as one bar per hour.
class HourStrip extends StatelessWidget {
  final Map<String, dynamic> outlook;

  const HourStrip({super.key, required this.outlook});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    final hours = (outlook['hours'] as List).cast<Map<String, dynamic>>();
    final best = outlook['best'] as Map<String, dynamic>;
    final current = outlook['current_hour'] as int?;
    final scale = isWide(context) ? 1.6 : 0.8;
    final day = outlook['day'] == 'today' ? 'Today' : 'Tomorrow';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$day, hour by hour', style: text.titleLarge),
        Text(
          'Quietest around ${_clock(best['hour'] as int)}, '
          'about ${best['wait_minutes']} min wait.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 14),
        Semantics(
          label: [
            for (final h in hours)
              '${_clock(h['hour'] as int)} ${crowdWord(h['crowd_level'] as String)}',
          ].join(', '),
          child: ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final h in hours)
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          height: 8 + (h['crowd_percentage'] as num) * scale,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            // Hours that have passed are faded.
                            color: colors
                                .crowd(h['crowd_level'] as String)
                                .withAlpha(
                                  current != null && (h['hour'] as int) < current
                                      ? 90
                                      : 255,
                                ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3),
                            ),
                          ),
                        ),
                        Container(
                          height: 3,
                          margin: const EdgeInsets.only(top: 3),
                          color: h['hour'] == current ? colors.text : null,
                        ),
                        Text(
                          '${h['hour']}',
                          style: text.bodySmall!.copyWith(
                            color: h['hour'] == current
                                ? colors.text
                                : colors.muted,
                            fontWeight: h['hour'] == current
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            for (final level in ['Low', 'Medium', 'High'])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 10, height: 10, color: colors.crowd(level)),
                  const SizedBox(width: 6),
                  Text(crowdWord(level), style: text.bodySmall),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
