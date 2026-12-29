// comparison.dart
import 'dart:async';

import 'package:flutter/material.dart';
import '../layout.dart';
import '../theme.dart';

typedef _Stop = ({int day, String arrive, int wait, String level});

String _duration(int minutes) => minutes < 60
    ? '$minutes min'
    : '${minutes ~/ 60} h${minutes % 60 == 0 ? '' : ' ${minutes % 60} min'}';

/// The same trip in two orders: nearest place first, and this plan. The stops
/// slide from one order to the other, so it is easy to see what moved.
class TripComparison extends StatefulWidget {
  /// A plan from the backend that has a `comparison`.
  final Map<String, dynamic> plan;

  const TripComparison({super.key, required this.plan});

  @override
  State<TripComparison> createState() => _TripComparisonState();
}

class _TripComparisonState extends State<TripComparison> {
  bool _showPlan = false;
  Timer? _timer;
  final _names = <String, String>{};
  final _plan = <String, _Stop>{};
  final _nearest = <String, _Stop>{};

  Map<String, dynamic> get _comparison =>
      widget.plan['comparison'] as Map<String, dynamic>;

  @override
  void initState() {
    super.initState();
    final days = (widget.plan['days'] as List).cast<Map<String, dynamic>>();
    for (final (index, day) in days.indexed) {
      for (final stop in (day['stops'] as List).cast<Map<String, dynamic>>()) {
        _names[stop['slug'] as String] = stop['name'] as String;
        _plan[stop['slug'] as String] = _read(stop, index + 1);
      }
    }
    for (final stop
        in (_comparison['stops'] as List).cast<Map<String, dynamic>>()) {
      _nearest[stop['slug'] as String] = _read(stop, stop['day'] as int);
    }
  }

  static _Stop _read(Map<String, dynamic> stop, int day) => (
        day: day,
        arrive: stop['arrive'] as String,
        wait: stop['wait_minutes'] as int,
        level: stop['crowd_level'] as String,
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _showPlan = true;
    } else {
      // Long enough to read the first order before it changes.
      _timer ??= Timer(const Duration(milliseconds: 1600), () => _show(true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _show(bool plan) {
    _timer?.cancel();
    if (mounted) setState(() => _showPlan = plan);
  }

  /// What the plan gains, or honestly that it gains nothing.
  (String, String) get _message {
    final missed = (_comparison['missed'] as List).cast<String>();
    final saved = _comparison['saved_minutes'] as int?;
    final basis = 'Compared with always driving to the nearest place next.';
    if (missed.isNotEmpty) {
      return (
        missed.length == 1
            ? 'Fits in one more place'
            : 'Fits in ${missed.length} more places',
        '$basis That order has no time left for ${missed.join(' and ')}.',
      );
    }
    if (saved == null) return ('Two ways to do this trip', basis);
    if (saved >= 5) {
      return ('About ${_duration(saved)} less waiting', '$basis Same places.');
    }
    final dry = _comparison['dry_stops_gained'] as int? ?? 0;
    if (dry > 0) {
      return (
        'Keeps $dry ${dry == 1 ? 'stop' : 'stops'} out of the rain',
        saved <= -5
            ? '$basis Waiting is about ${_duration(-saved)} longer, because '
                'places are emptier in the rain.'
            : '$basis The waiting is about the same.',
      );
    }
    if (saved <= -5) {
      return (
        'Waits about ${_duration(-saved)} longer',
        '$basis This plan accepts that to lose less time '
            'elsewhere.',
      );
    }
    return (
      'Nearest first is just as good here',
      'Both orders have about the same waiting. Another day, or an earlier '
          'start, may make a difference.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (title, detail) = _message;
    final shown = _showPlan ? _plan : _nearest;
    final slugs = _names.keys.toList();
    final order = [...slugs]..sort((a, b) {
        String at(String slug) => switch (shown[slug]) {
              final stop? => '${stop.day} ${stop.arrive}',
              null => '9', // after every real stop
            };
        return at(a).compareTo(at(b));
      });
    final row = MediaQuery.textScalerOf(context).scale(46).clamp(46.0, 100.0);
    final still = MediaQuery.disableAnimationsOf(context);
    final move = still ? Duration.zero : const Duration(milliseconds: 900);
    final waits = {
      false: _comparison['wait_minutes'] as int,
      true: widget.plan['total_wait_minutes'] as int,
    };
    final longest = [1, ...waits.values].reduce((a, b) => a > b ? a : b);

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.headlineSmall),
          Text(detail, style: text.bodyMedium),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, plan) in [
                ('Nearest first', false),
                ('This plan', true),
              ])
                ChoiceChip(
                  label: Text(label),
                  showCheckmark: false,
                  selected: _showPlan == plan,
                  onSelected: (_) => _show(plan),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text('${_duration(waits[_showPlan]!)} waiting, estimated',
              style: text.titleMedium),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, box) => Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: move,
                curve: Curves.easeInOutCubic,
                height: 8,
                width: box.maxWidth * waits[_showPlan]! / longest,
                decoration: BoxDecoration(
                  color: context.colors.primary,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: row * slugs.length,
            child: Stack(
              children: [
                for (final slug in slugs)
                  AnimatedPositioned(
                    key: ValueKey(slug),
                    duration: move,
                    curve: Curves.easeInOutCubic,
                    top: row * order.indexOf(slug),
                    left: 0,
                    right: 0,
                    height: row,
                    child: _Row(
                      name: _names[slug]!,
                      stop: shown[slug],
                      showDay: (widget.plan['days'] as List).length > 1,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String name;
  final _Stop? stop; // null if there was no time for it
  final bool showDay;

  const _Row({required this.name, required this.stop, required this.showDay});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    final stop = this.stop;
    return MergeSemantics(
      child: Row(
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(showDay ? 88 : 48),
            child: Text(
              stop == null
                  ? 'No time'
                  : showDay
                      ? 'Day ${stop.day} ${stop.arrive}'
                      : stop.arrive,
              maxLines: 1,
              style: text.bodySmall,
            ),
          ),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleMedium!
                  .copyWith(color: stop == null ? colors.muted : colors.text),
            ),
          ),
          if (stop != null) ...[
            const SizedBox(width: 8),
            Text(
              '${crowdWord(stop.level)}, ${stop.wait} min',
              style: text.bodyMedium!.copyWith(
                color: colors.crowd(stop.level),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
