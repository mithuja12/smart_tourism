// planner.dart
import 'package:flutter/material.dart';
import '../auth.dart';
import '../layout.dart';
import '../photos.dart';
import '../theme.dart';
import 'api_service.dart';
import 'comparison.dart';
import 'sign_in.dart';
import 'start_picker.dart';

const _maxDays = 5;
const _suggested = 6; // places selected to begin with, enough for two days
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

String _formatTime(TimeOfDay t) =>
    '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';

/// Lets the user pick dates and places, then shows a timed plan for each day.
class PlannerScreen extends StatefulWidget {
  /// Places as returned by [ApiService.getNow]. Must not be empty.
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
  bool _isSaving = false;
  bool _isSaved = false;
  String? _error;
  Map<String, dynamic>? _plan;
  final _result = GlobalKey();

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
    _selectPlaces();
  }

  void _selectPlaces() =>
      _selected = {
        for (final p in _regionPlaces.take(_suggested)) p['slug'] as String,
      };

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
      setState(() {
        _plan = plan;
        _isSaved = false;
      });
      // The plan appears below the form, so bring it into view.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final result = _result.currentContext;
        if (result == null) return;
        Scrollable.ensureVisible(result, duration: const Duration(milliseconds: 300));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Saves the plan, after signing in if needed.
  Future<void> _save() async {
    final plan = _plan!;
    if (Auth.user.value == null) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
      );
      if (!mounted || Auth.user.value == null) return;
    }
    setState(() => _isSaving = true);
    String message = 'Trip saved. Find it under your account.';
    try {
      await ApiService.saveTrip(
        '${plan['region']}, ${_formatDate(_startDate)}',
        plan,
      );
      if (mounted) setState(() => _isSaved = true);
    } catch (e) {
      message = e.toString();
    }
    if (!mounted) return;
    setState(() => _isSaving = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(title: const Text('Plan a trip')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 8, bottom: 40),
        child: PageWidth(
          child: isWide(context)
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 400, child: _buildInput()),
                    const SizedBox(width: 32),
                    Expanded(
                      child: plan == null ? _buildPicker() : _buildResult(plan),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildInput(),
                    if (plan != null) ...[
                      const SizedBox(height: 24),
                      _buildResult(plan),
                    ],
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildInput() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The form is locked while loading so the plan always matches it.
          AbsorbPointer(absorbing: _isLoading, child: _buildForm()),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.busy, fontSize: 15),
            ),
          ],
        ],
      );

  Widget _buildResult(Map<String, dynamic> plan) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isWide(context)) // the picker makes room for the plan
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _change(() {}),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Change places'),
              ),
            ),
          PlanView(key: _result, plan: plan),
          if (Auth.enabled) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _isSaving || _isSaved ? null : _save,
              icon: const Icon(Icons.bookmark_border_rounded, size: 20),
              label: Text(_isSaved ? 'Saved to your account' : 'Save this trip'),
            ),
          ],
        ],
      );

  void _toggle(String slug) => _change(() {
        if (!_selected.remove(slug)) _selected.add(slug);
      });

  /// Every place as a photo to select. Phones use chips in the form instead.
  Widget _buildPicker() {
    final text = Theme.of(context).textTheme;
    final count = _selected.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Places to visit',
          style: text.headlineSmall,
        ),
        Text(
          '$count chosen. The plan puts them in the order with the least waiting.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) => EvenGrid(
            columns: (box.maxWidth / 200).floor().clamp(2, 5),
            gap: 14,
            children: [
              for (final place in _regionPlaces)
                _PlaceTile(
                  place: place,
                  selected: _selected.contains(place['slug']),
                  onTap: _isLoading
                      ? null
                      : () => _toggle(place['slug'] as String),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildForm() {
    final regions = _regions;
    return Panel(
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
                      _selectPlaces();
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
          if (!isWide(context)) ...[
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
                  onSelected: (_) => _toggle(place['slug'] as String),
                ),
            ],
          ),
          ],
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
}

class _PlaceTile extends StatelessWidget {
  final Map<String, dynamic> place;
  final bool selected;
  final VoidCallback? onTap;

  const _PlaceTile({
    required this.place,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        checked: selected,
        child: Material(
          color: colors.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: selected ? colors.primary : colors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 110,
                  child: PlacePhoto(
                    slug: place['slug'] as String?,
                    category: place['category'] as String?,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(place['name'] as String,
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: selected ? colors.primary : colors.muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A finished plan, with one card per day.
class PlanView extends StatelessWidget {
  final Map<String, dynamic> plan;

  const PlanView({super.key, required this.plan});

  @override
  Widget build(BuildContext context) {
    final days = (plan['days'] as List).cast<Map<String, dynamic>>();
    final missed = (plan['not_scheduled'] as List).cast<String>();
    final notes = (plan['assumptions'] as List).cast<String>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        Panel(
          borderColor: context.colors.moderate,
          child: Text(
            'Not enough time for: ${missed.join(', ')}. '
            'Try adding a day, longer hours or fewer places.',
            style: TextStyle(color: context.colors.text, fontSize: 15, height: 1.4),
          ),
        ),
      ],
      // Trips saved by older versions have no comparison.
      if (plan['comparison'] != null && plan['total_wait_minutes'] != 0) ...[
        const SizedBox(height: 14),
        TripComparison(key: ObjectKey(plan), plan: plan),
      ],
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, box) => EvenGrid(
          columns: box.maxWidth > 640 && days.length > 1 ? 2 : 1,
          gap: 14,
          children: [
            for (final (index, day) in days.indexed)
              _DayCard(number: index + 1, day: day),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Text(
        '${notes.join('\n')}\n© OpenStreetMap contributors',
        style: TextStyle(color: context.colors.muted, fontSize: 14, height: 1.5),
      ),
    ]);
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
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Day $number · ${_formatDate(DateTime.parse(day['date'] as String))}',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (busy.isNotEmpty) ...[
            const SizedBox(height: 6),
            _IconText(
              icon: Icons.warning_amber_rounded,
              color: context.colors.moderate,
              text: 'Expect crowds: ${busy.join(', ')}',
            ),
          ],
          const SizedBox(height: 14),
          if (stops.isEmpty)
            Text(
              'Nothing scheduled. This day is free.',
              style: TextStyle(color: context.colors.muted, fontSize: 15),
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
                    color: context.colors.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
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
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    _IconText(
                      icon: Icons.people_rounded,
                      color: context.colors.crowd(level),
                      text: '${crowdWord(level)}, about ${stop['wait_minutes']} min wait',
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
                        color: context.colors.moderate,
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
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.colors.primary, size: 18),
          const SizedBox(height: 8),
          Text(
            hours == 0 ? '$minutes min' : '$hours h ${minutes % 60} min',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(label, style: TextStyle(color: context.colors.muted, fontSize: 14)),
        ],
      ),
    );
  }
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
            fontSize: 15,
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
              child: Icon(icon, size: 18, color: color ?? context.colors.muted),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: color ?? context.colors.muted,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
}
