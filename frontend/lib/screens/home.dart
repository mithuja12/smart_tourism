// home.dart
import 'package:flutter/material.dart';
import '../auth.dart';
import '../theme.dart';
import 'account.dart';
import 'api_service.dart';
import 'destination.dart';
import 'lookup.dart';
import 'planner.dart';
import 'sign_in.dart';

const _region = 'kodaikanal'; // the only town covered so far

const _categories = {
  'viewpoint': 'Viewpoints',
  'lake': 'Lakes',
  'waterfall': 'Waterfalls',
  'park': 'Parks',
  'forest': 'Forest',
  'cave': 'Caves',
  'temple': 'Worship',
  'museum': 'Museums',
};

/// Every place, with the shortest wait first.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  String? _category;
  String? _lookup; // a submitted search that matched nothing

  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _weather;
  List<Map<String, dynamic>> _places = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final now = await ApiService.getNow(_region);
      if (!mounted) return;
      setState(() {
        _weather = now['weather'] as Map<String, dynamic>?;
        _places = (now['places'] as List).cast<Map<String, dynamic>>();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Favourites first, then open places, then the shortest wait.
  List<Map<String, dynamic>> get _visible {
    final query = _search.text.trim().toLowerCase();
    final favourites = Auth.favourites.value;
    num rank(Map<String, dynamic> p) =>
        (favourites.contains(p['slug']) ? 0 : 1000000) +
        (p['open_now'] == true ? 0 : 10000) +
        (p['wait_minutes'] as int) +
        ((p['crowd_percentage'] as num?) ?? 0) / 1000; // settles equal waits
    return _places
        .where((p) => (p['name'] as String).toLowerCase().contains(query))
        .where((p) => _category == null || p['category'] == _category)
        .toList()
      ..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  void _onSubmitted(String value) {
    final query = value.trim();
    final matches = _visible;
    if (query.isEmpty) return;
    if (matches.length == 1) return _open(matches.single['name'] as String);
    if (matches.isEmpty && query.length >= 3) setState(() => _lookup = query);
  }

  void _open(String name) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => DestinationScreen(destinationName: name),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Tourism'),
        actions: [
          const ThemeToggleButton(),
          if (Auth.enabled)
            ValueListenableBuilder(
              valueListenable: Auth.user,
              builder: (context, user, _) => IconButton(
                tooltip: user == null ? 'Sign in' : 'Your account',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => user == null
                        ? const SignInScreen()
                        : const AccountScreen(),
                  ),
                ),
                icon: Icon(user == null
                    ? Icons.person_outline_rounded
                    : Icons.person_rounded),
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [PageWidth(child: _buildContent())],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final text = Theme.of(context).textTheme;
    final weather = _weather;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Where to go in Kodaikanal right now',
              style: text.displaySmall),
        ),
        const SizedBox(height: 6),
        Text(
          weather == null
              ? 'Shortest estimated wait first.'
              : '${(weather['temperature'] as num).round()}°C, '
                  '${weather['description']}. Shortest estimated wait first.',
          style: text.bodyLarge,
        ),
        const SizedBox(height: 20),
        if (_isLoading && _places.isEmpty)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_places.isEmpty) ...[
          Text(_error ?? 'No places yet.', style: text.bodyLarge),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Try again')),
        ] else ...[
          FilledButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => PlannerScreen(places: _places),
              ),
            ),
            icon: const Icon(Icons.route_rounded, size: 20),
            label: const Text('Plan a trip'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() => _lookup = null),
            onSubmitted: _onSubmitted,
            decoration: InputDecoration(
              labelText: 'Search for a place',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(() {
                        _search.clear();
                        _lookup = null;
                      }),
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final MapEntry(key: id, value: name) in {
                  null: 'All',
                  ..._categories,
                }.entries)
                  if (id == null || _places.any((p) => p['category'] == id))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(name),
                        showCheckmark: false,
                        selected: _category == id,
                        onSelected: (_) => setState(() => _category = id),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder(
            valueListenable: Auth.favourites,
            builder: (context, _, _) => _buildList(),
          ),
        ],
      ],
    );
  }

  Widget _buildList() {
    final text = Theme.of(context).textTheme;
    final visible = _visible;
    final query = _search.text.trim();
    if (visible.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: _lookup != null
            ? LookupResult(
                key: ValueKey(_lookup),
                region: _region,
                query: _lookup!,
                onOpen: _open,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('"$query" is not one of our ${_places.length} places.',
                      style: text.bodyLarge),
                  const SizedBox(height: 12),
                  if (query.length >= 3)
                    OutlinedButton(
                      onPressed: () => setState(() => _lookup = query),
                      child: Text('Look for "$query"'),
                    ),
                ],
              ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final place in visible) ...[
          const Divider(),
          _PlaceRow(
            place: place,
            onTap: () => _open(place['name'] as String),
          ),
        ],
        const Divider(),
        const SizedBox(height: 14),
        Text(
          'Waits and crowds are estimates from the time, holidays, weather and '
          'visitor reports. They are not live counts. Opening hours are not '
          'confirmed.',
          style: text.bodySmall,
        ),
      ],
    );
  }
}

class _PlaceRow extends StatelessWidget {
  final Map<String, dynamic> place;
  final VoidCallback onTap;

  const _PlaceRow({required this.place, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    final open = place['open_now'] == true;
    final level = place['crowd_level'] as String?;
    final favourite = Auth.favourites.value.contains(place['slug']);
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: place['name'] as String),
                        if (favourite)
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Icon(Icons.favorite_rounded,
                                  size: 16,
                                  color: colors.primary,
                                  semanticLabel: 'Favourite'),
                            ),
                          ),
                      ]),
                      style: text.titleMedium,
                    ),
                    Text(
                      open
                          ? 'Open until ${place['closes']}'
                          : 'Probably closed, opens ${place['opens']}',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (open)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${place['wait_minutes']} min wait',
                        style: text.titleMedium!
                            .copyWith(color: colors.crowd(level))),
                    Text(crowdWord(level), style: text.bodySmall),
                  ],
                ),
              Icon(Icons.chevron_right_rounded, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
