// destination.dart
import 'package:flutter/material.dart';
import '../auth.dart';
import '../layout.dart';
import '../photos.dart';
import '../theme.dart';
import 'api_service.dart';
import 'hour_strip.dart';
import 'parking.dart';
import 'sign_in.dart';
import 'wait_report.dart';

/// Whether to go to one place now, and when it is quieter.
class DestinationScreen extends StatefulWidget {
  final String destinationName;

  const DestinationScreen({super.key, required this.destinationName});

  @override
  State<DestinationScreen> createState() => _DestinationScreenState();
}

class _DestinationScreenState extends State<DestinationScreen> {
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await ApiService.getTourism(widget.destinationName);
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _reportWait() async {
    final updated = await showWaitReport(context, widget.destinationName);
    if (updated == null || !mounted) return;
    setState(() => _data = {...?_data, ...updated});
    _say('Thank you! The estimate is updated.');
  }

  Future<void> _reportParking() async {
    final updated = await showParkingReport(context, widget.destinationName);
    if (updated == null || !mounted) return;
    setState(() => _data = {...?_data, ...updated});
    _say('Thank you! Other visitors can now see this.');
  }

  Future<void> _toggleFavourite(String slug) async {
    if (Auth.user.value == null) return _push(const SignInScreen());
    try {
      await Auth.toggleFavourite(slug);
    } catch (e) {
      if (mounted) _say(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final slug = data?['slug'] as String?;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (Auth.enabled && slug != null)
            ValueListenableBuilder(
              valueListenable: Auth.favourites,
              builder: (context, favourites, _) {
                final on = favourites.contains(slug);
                return IconButton(
                  tooltip: on ? 'Remove from favourites' : 'Add to favourites',
                  onPressed: () => _toggleFavourite(slug),
                  icon: Icon(on
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded),
                );
              },
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (data == null || !isWide(context)) ...[
                if (data != null) _buildPhoto(data),
                _buildTitle(),
              ],
              if (data != null)
                _buildDetails(data)
              else if (_error != null) ...[
                Text(_error!, style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('Try again')),
              ] else
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTitle() => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Semantics(
          header: true,
          child: Text(widget.destinationName,
              style: Theme.of(context).textTheme.displaySmall),
        ),
      );

  Widget _buildPhoto(Map<String, dynamic> data) {
    final photo = photos[data['slug']];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 3 / 2,
            child: PlacePhoto(
              slug: data['slug'] as String?,
              category: data['category'] as String?,
              large: true,
            ),
          ),
        ),
        if (photo != null) PhotoCredit(photo: photo),
      ],
    );
  }

  Widget _buildDetails(Map<String, dynamic> data) {
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    final crowd = data['crowd'] as Map<String, dynamic>;
    final weather = data['weather'] as Map<String, dynamic>;
    final outlook = data['outlook'] as Map<String, dynamic>?;
    final others = (data['alternatives'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final level = crowd['crowd_level'] as String?;
    final reports = (crowd['visitor_reports'] as num?)?.toInt() ?? 0;
    final open = data['open_now'] != false;
    final note = data['note'] as String? ?? '';
    final unconfirmed = data['hours_verified'] == true ? '' : ' (not confirmed)';

    final status = <Widget>[
      Text(
        open ? '${crowdWord(level)} now' : 'Probably closed now',
        style: text.headlineSmall!
            .copyWith(color: open ? colors.crowd(level) : colors.moderate),
      ),
      if (open)
        Text('Expect to wait ${crowd['waiting_time']}.', style: text.bodyLarge),
      const SizedBox(height: 4),
      Text(
        switch (reports) {
          0 => 'An estimate. No visitor reports for this time yet.',
          1 => 'An estimate, adjusted using 1 visitor report.',
          _ => 'An estimate, adjusted using $reports visitor reports.',
        },
        style: text.bodySmall,
      ),
    ];
    final better = data['better_hour'] as Map<String, dynamic>?;
    if (open && better != null) {
      status.addAll([
        const SizedBox(height: 14),
        Panel(
          borderColor: colors.quiet,
          child: Row(
            children: [
              Icon(Icons.schedule_rounded, color: colors.quiet),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      better['day'] == 'today'
                          ? 'Come at ${betterTime(better)} instead'
                          : 'Come ${betterTime(better)} instead',
                      style: text.titleLarge,
                    ),
                    Text(
                      'About ${better['wait_minutes']} min wait, '
                      '${better['saves_minutes']} min less than now.',
                      style: text.bodyLarge,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ]);
    }
    final instead = [
        Text('Go here instead', style: text.titleLarge),
        const SizedBox(height: 4),
        for (final place in others) ...[
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox.square(
                dimension: 52,
                child: PlacePhoto(slug: place['slug'] as String?),
              ),
            ),
            title: Text(place['name'] as String, style: text.titleMedium),
            subtitle: Text(
              'About ${place['drive_minutes']} min drive, '
              '${place['wait_minutes']} min wait',
              style: text.bodyMedium,
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _push(
              DestinationScreen(destinationName: place['name'] as String),
            ),
          ),
        ],
    ];
    final report = [
      OutlinedButton.icon(
        onPressed: _reportWait,
        icon: const Icon(Icons.timer_outlined, size: 20),
        label: const Text('How long did you wait?'),
      ),
    ];
    final facts = [
      Text('Before you go', style: text.titleLarge),
      const SizedBox(height: 8),
      _Fact(
        Icons.schedule_rounded,
        'Listed hours: ${data['opens']} to ${data['closes']}$unconfirmed',
      ),
      _Fact(
        Icons.cloud_outlined,
        '${(weather['temperature'] as num).round()}°C, '
        '${weather['description'] ?? weather['condition']}',
      ),
      if (data['visit_minutes'] != null)
        _Fact(
          Icons.directions_walk_rounded,
          'Most visits take about ${data['visit_minutes']} min',
        ),
      if (note.isNotEmpty) _Fact(Icons.info_outline_rounded, note),
    ];
    final advice = [
      Text('Advice', style: text.titleLarge),
      const SizedBox(height: 4),
      Text(data['ai_recommendation'] as String? ?? '', style: text.bodyLarge),
      if (data['ai_source'] == 'gemini')
        Text('Written by AI from the details above.', style: text.bodySmall),
    ];

    Widget panel(List<Widget> children) => Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        );
    Widget column(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 20,
          children: children,
        );
    final now = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: status,
    );
    final hours = outlook == null ? null : panel([HourStrip(outlook: outlook)]);
    final parkingData = data['parking'] as Map<String, dynamic>?;
    final parking = parkingData == null
        ? null
        : Panel(
            child: ParkingInfo(parking: parkingData, onReport: _reportParking),
          );
    if (!isWide(context)) {
      return column([
        now,
        if (others.isNotEmpty) panel(instead),
        ?hours,
        ...report,
        ?parking,
        panel(facts),
        panel(advice),
      ]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: column([
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_buildTitle(), now],
          ),
          ...report,
          ?hours,
          panel(advice),
        ])),
        const SizedBox(width: 24),
        Expanded(
          flex: 2,
          child: column([
            _buildPhoto(data),
            if (others.isNotEmpty) panel(instead),
            ?parking,
            panel(facts),
          ]),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  final IconData icon;
  final String label;

  const _Fact(this.icon, this.label);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 20, color: context.colors.muted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
            ),
          ],
        ),
      );
}
