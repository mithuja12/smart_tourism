// planner.dart
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'start_picker.dart';
import '../theme.dart';

const _maxDays = 5;
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

String _formatTime(TimeOfDay t) =>
    '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';

Color _crowdColor(AppColors colors, String level) => switch (level) {
      'High' => colors.red,
      'Medium' => colors.amber,
      _ => colors.teal,
    };

/// Lets the user pick dates and places, then shows a timed plan for each day.
class PlannerScreen extends StatefulWidget {
  /// Places as returned by [ApiService.getPlaces]. Must not be empty.
  final List<Map<String, dynamic>> places;

  const PlannerScreen({super.key, required this.places});

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  late String _region;
  late Set<String> _selected;
  late DateTime _startDate;
  int _days = 2;
  TimeOfDay _dayStart = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _dayEnd = const TimeOfDay(hour: 18, minute: 30);
  StartPoint? _start; // null means the town centre

  bool _isLoading = false;
  String? _error;
  Map<String, dynamic>? _plan;

  /// Region slug to name, in the order the backend sent them.
  Map<String, String> get _regions => {
        for (final p in widget.places)
          p['region_slug'] as String: p['region'] as String,
      };

  List<Map<String, dynamic>> get _regionPlaces =>
      widget.places.where((p) => p['region_slug'] == _region).toList();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, now.day + 1);
    _region = widget.places.first['region_slug'] as String;
    _selectAllPlaces();
  }

  void _selectAllPlaces() =>
      _selected = {for (final p in _regionPlaces) p['slug'] as String};

  /// Applies a change to the form. The old plan no longer matches, so drop it.
  void _change(VoidCallback update) {
    setState(() {
      update();
      _plan = null;
      _error = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (picked != null && mounted) _change(() => _startDate = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _dayStart : _dayEnd,
      helpText: start ? 'Leave the hotel at' : 'Be back by',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    _change(() => start ? _dayStart = picked : _dayEnd = picked);
  }

  Future<void> _pickStart() async {
    final picked = await showStartPicker(
      context,
      region: _region,
      regionName: _regions[_region]!,
    );
    if (picked != null && mounted) _change(() => _start = picked);
  }

  /// Why a plan cannot be made yet, or null if it can.
  String? get _problem {
    if (_selected.isEmpty) return 'Choose at least one place';
    if (!_dayStart.isBefore(_dayEnd)) return 'Return must be after leaving';
    return null;
  }

  Future<void> _createPlan() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _plan = null;
    });
    try {
      final plan = await ApiService.getPlan(
        region: _region,
        startDate: _startDate,
        days: _days,
        places: _selected.toList(),
        dayStart: _formatTime(_dayStart),
        dayEnd: _formatTime(_dayEnd),
        startLat: _start?.lat,
        startLon: _start?.lon,
      );
      if (!mounted) return;
      setState(() => _plan = plan);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        backgroundColor: context.colors.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: context.colors.text,
        title: const Text(
          'Plan a trip',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The form is locked while loading so the plan always matches it.
                AbsorbPointer(absorbing: _isLoading, child: _buildForm()),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.colors.red, fontSize: 13),
                  ),
                ],
                if (plan != null) ..._buildPlan(plan),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    final regions = _regions;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (regions.length > 1) ...[
            const _Label('Where'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in regions.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: entry.key == _region,
                    onSelected: (_) => _change(() {
                      _region = entry.key;
                      _start = null;
                      _selectAllPlaces();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          const _Label('Start date'),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_rounded, size: 16),
            label: Text(_formatDate(_startDate)),
          ),
          const SizedBox(height: 18),
          const _Label('Number of days'),
          Row(
            children: [
              IconButton.outlined(
                tooltip: 'Fewer days',
                onPressed: _days > 1 ? () => _change(() => _days--) : null,
                icon: const Icon(Icons.remove_rounded, size: 18),
              ),
              SizedBox(
                width: 48,
                child: Text(
                  '$_days',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.colors.text,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton.outlined(
                tooltip: 'More days',
                onPressed:
                    _days < _maxDays ? () => _change(() => _days++) : null,
                icon: const Icon(Icons.add_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const _Label('Where you are staying'),
          Row(
            children: [
              Flexible(
                child: OutlinedButton.icon(
                  onPressed: _pickStart,
                  icon: const Icon(Icons.hotel_rounded, size: 16),
                  label: Text(
                    _start?.name ?? 'Town centre (tap to add your hotel)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (_start != null)
                IconButton(
                  tooltip: 'Use the town centre',
                  onPressed: () => _change(() => _start = null),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const _Label('Daily hours'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => _pickTime(start: true),
                child: Text('Leave at ${_formatTime(_dayStart)}'),
              ),
              OutlinedButton(
                onPressed: () => _pickTime(start: false),
                child: Text('Back by ${_formatTime(_dayEnd)}'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const _Label('Places to visit'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final place in _regionPlaces)
                FilterChip(
                  label: Text(place['name'] as String),
                  selected: _selected.contains(place['slug']),
                  onSelected: (on) => _change(() {
                    final slug = place['slug'] as String;
                    on ? _selected.add(slug) : _selected.remove(slug);
                  }),
                ),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _isLoading || _problem != null ? null : _createPlan,
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _problem ?? 'Create my plan',
                    ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildPlan(Map<String, dynamic> plan) {
    final days = (plan['days'] as List).cast<Map<String, dynamic>>();
    final missed = (plan['not_scheduled'] as List).cast<String>();
    final notes = (plan['assumptions'] as List).cast<String>();
    return [
      const SizedBox(height: 24),
      Row(
        children: [
          Expanded(
            child: _Total(
              icon: Icons.hourglass_bottom_rounded,
              label: 'Estimated waiting',
              minutes: plan['total_wait_minutes'] as int,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Total(
              icon: Icons.directions_car_filled_rounded,
              label: 'Estimated driving',
              minutes: plan['total_drive_minutes'] as int,
            ),
          ),
        ],
      ),
      if (missed.isNotEmpty) ...[
        const SizedBox(height: 14),
        _Card(
          borderColor: context.colors.amber,
          child: Text(
            'Not enough time for: ${missed.join(', ')}. '
            'Try adding a day, longer hours or fewer places.',
            style: TextStyle(color: context.colors.text, fontSize: 13, height: 1.4),
          ),
        ),
      ],
      for (final (index, day) in days.indexed) ...[
        const SizedBox(height: 14),
        _DayCard(number: index + 1, day: day),
      ],
      const SizedBox(height: 18),
      Text(
        '${notes.join('\n')}\n© OpenStreetMap contributors',
        style: TextStyle(color: context.colors.muted, fontSize: 11, height: 1.5),
      ),
    ];
  }
}

class _DayCard extends StatelessWidget {
  final int number;
  final Map<String, dynamic> day;

  const _DayCard({required this.number, required this.day});

  @override
  Widget build(BuildContext context) {
    final stops = (day['stops'] as List).cast<Map<String, dynamic>>();
    final busy = (day['busy_because'] as List).cast<String>();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Day $number · ${_formatDate(DateTime.parse(day['date'] as String))}',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (busy.isNotEmpty) ...[
            const SizedBox(height: 6),
            _IconText(
              icon: Icons.warning_amber_rounded,
              color: context.colors.amber,
              text: 'Expect crowds: ${busy.join(', ')}',
            ),
          ],
          const SizedBox(height: 14),
          if (stops.isEmpty)
            Text(
              'Nothing scheduled. This day is free.',
              style: TextStyle(color: context.colors.muted, fontSize: 13),
            )
          else ...[
            _IconText(
              icon: Icons.home_rounded,
              text: 'Leave at ${day['leave_at']}',
            ),
            for (final stop in stops) _Stop(stop: stop),
            const SizedBox(height: 14),
            _IconText(
              icon: Icons.home_rounded,
              text: 'Back by ${day['back_by']}',
            ),
          ],
        ],
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  final Map<String, dynamic> stop;

  const _Stop({required this.stop});

  @override
  Widget build(BuildContext context) {
    final level = stop['crowd_level'] as String;
    final weather = stop['weather'] as Map<String, dynamic>?;
    final note = stop['note'] as String;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (stop['lunch_before'] as bool) ...[
            const _IconText(
              icon: Icons.restaurant_rounded,
              text: 'Lunch break, 1 hour',
            ),
            const SizedBox(height: 14),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 52,
                child: Text(
                  stop['arrive'] as String,
                  style: TextStyle(
                    color: context.colors.teal,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stop['name'] as String,
                      style: TextStyle(
                        color: context.colors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    _IconText(
                      icon: Icons.people_rounded,
                      color: _crowdColor(context.colors, level),
                      text: '$level crowd, about ${stop['wait_minutes']} min wait',
                    ),
                    if (weather != null)
                      _IconText(
                        icon: Icons.cloud_rounded,
                        text: '${weather['description']}, '
                            '${(weather['temperature'] as num).round()}°C',
                      ),
                    _IconText(
                      icon: Icons.schedule_rounded,
                      text: 'Leave at ${stop['leave']}',
                    ),
                    if (note.isNotEmpty)
                      _IconText(
                        icon: Icons.info_outline_rounded,
                        color: context.colors.amber,
                        text: note,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  final IconData icon;
  final String label;
  final int minutes;

  const _Total({required this.icon, required this.label, required this.minutes});

  @override
  Widget build(BuildContext context) {
    final hours = minutes ~/ 60;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.colors.teal, size: 18),
          const SizedBox(height: 8),
          Text(
            hours == 0 ? '$minutes min' : '$hours h ${minutes % 60} min',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(label, style: TextStyle(color: context.colors.muted, fontSize: 11)),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final Color? borderColor;

  const _Card({required this.child, this.borderColor});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor ?? context.colors.border),
        ),
        child: child,
      );
}

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _IconText extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;

  const _IconText({required this.icon, required this.text, this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 14, color: color ?? context.colors.muted),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: color ?? context.colors.muted,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
}
