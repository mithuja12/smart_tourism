// home.dart
import 'package:flutter/material.dart';
import '../auth.dart';
import '../hill_scene.dart';
import '../layout.dart';
import '../photos.dart';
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

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Tourism'),
        titleSpacing: pageGutter(context),
        actions: [
          const ThemeToggleButton(),
          const SizedBox(width: 4),
          ValueListenableBuilder(
            valueListenable: Auth.user,
            builder: (context, user, _) => user == null
                ? Tooltip(
                    message: 'Sign in',
                    excludeFromSemantics: true,
                    child: OutlinedButton(
                      onPressed: () => _push(const SignInScreen()),
                      child: const Text('Sign in'),
                    ),
                  )
                : IconButton(
                    tooltip: 'Your account',
                    onPressed: () => _push(const AccountScreen()),
                    icon: const Icon(Icons.person_rounded),
                  ),
          ),
          SizedBox(width: pageGutter(context)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            _buildHero(),
            const SizedBox(height: 20),
            PageWidth(child: _buildContent()),
          ],
        ),
      ),
    );
  }

  /// The hills, with the question the app answers and the two ways to start.
  Widget _buildHero() {
    final text = Theme.of(context).textTheme;
    final wide = isWide(context);
    final weather = _weather;
    final search = TextField(
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() => _lookup = null),
      onSubmitted: _onSubmitted,
      decoration: InputDecoration(
        hintText: 'Search for a place',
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
    );
    final plan = FilledButton.icon(
      onPressed: () => _push(PlannerScreen(places: _places)),
      icon: const Icon(Icons.route_rounded, size: 20),
      label: const Text('Plan a trip'),
    );
    return Stack(
      children: [
        const Positioned.fill(child: HillScene()),
        PageWidth(
          child: Padding(
            padding: EdgeInsets.only(top: wide ? 52 : 28, bottom: wide ? 84 : 56),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Where to go in Kodaikanal right now',
                    style: text.displaySmall!
                        .copyWith(fontSize: wide ? 46 : 32),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  weather == null
                      ? 'Shortest estimated wait first.'
                      : '${(weather['temperature'] as num).round()}°C, '
                          '${weather['description']}. Shortest estimated wait first.',
                  style: text.bodyLarge!
                      .copyWith(
                          color: context.colors.text, fontSize: wide ? 18 : 16),
                ),
                if (_places.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  if (wide)
                    Row(children: [
                      SizedBox(width: 520, child: search),
                      const SizedBox(width: 12),
                      plan,
                    ])
                  else ...[
                    search,
                    const SizedBox(height: 12),
                    plan,
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The answer in one tap: the open place with the shortest wait.
  Widget _buildBest() {
    final open = _places.where((p) => p['open_now'] == true).toList()
      ..sort((a, b) =>
          (a['wait_minutes'] as int).compareTo(b['wait_minutes'] as int));
    if (open.isEmpty) return const SizedBox.shrink();
    final best = open.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Panel(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 8,
          children: [
            Text(
              'Not sure? Start with the shortest wait, about '
              '${best['wait_minutes']} min.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            OutlinedButton(
              onPressed: () => _open(best['name'] as String),
              child: const Text('Show me'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final text = Theme.of(context).textTheme;
    if (_isLoading && _places.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_places.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_error ?? 'No places yet.', style: text.bodyLarge),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Try again')),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_search.text.isEmpty) _buildBest(),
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
        const SizedBox(height: 16),
        ValueListenableBuilder(
          valueListenable: Auth.favourites,
          builder: (context, _, _) => _buildList(),
        ),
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
    final open = visible.where((p) => p['open_now'] == true);
    final quiet = open.where((p) => p['crowd_level'] == 'Low').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          open.isEmpty
              ? 'Probably all closed at this hour'
              : '${open.length} open now, ${quiet == 0 ? 'none' : quiet} '
                  'of them quiet',
          style: text.titleLarge,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, box) {
          final columns = (box.maxWidth / 290).floor().clamp(1, 5);
          void Function() tap(Map<String, dynamic> place) =>
              () => _open(place['name'] as String);
          if (columns == 1) {
            return Column(children: [
              for (final place in visible) ...[
                _PlaceRow(place: place, onTap: tap(place)),
                const Divider(),
              ],
            ]);
          }
          return EvenGrid(columns: columns, children: [
            for (final place in visible)
              _PlaceCard(place: place, onTap: tap(place)),
          ]);
        }),
        const SizedBox(height: 20),
        Text(
          'Waits and crowds are estimates from the time, holidays, weather and '
          'visitor reports. They are not live counts. Opening hours are not '
          'confirmed.',
          style: text.bodySmall,
        ),
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: () => showPhotoCredits(context),
          child: const Text('Photo credits'),
        ),
      ],
    );
  }
}

String _hours(Map<String, dynamic> place) => place['open_now'] == true
    ? 'Open until ${place['closes']}'
    : 'Probably closed, opens ${place['opens']}';

/// When a busy place is worth coming back to, or null.
String? _better(Map<String, dynamic> place) {
  final better = place['better_hour'] as Map<String, dynamic>?;
  if (better == null) return null;
  return 'Better ${better['day'] == 'today' ? 'at ' : ''}${betterTime(better)}, '
      'about ${better['wait_minutes']} min';
}

/// A place as a photo card, for screens with room for several columns.
class _PlaceCard extends StatelessWidget {
  final Map<String, dynamic> place;
  final VoidCallback onTap;

  const _PlaceCard({required this.place, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.colors;
    final level = place['crowd_level'] as String?;
    final favourite = Auth.favourites.value.contains(place['slug']);
    return MergeSemantics(
      child: Material(
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 170,
                child: PlacePhoto(
                  slug: place['slug'] as String?,
                  category: place['category'] as String?,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(place['name'] as String,
                            style: text.titleMedium),
                      ),
                      if (favourite)
                        Icon(Icons.favorite_rounded,
                            size: 18,
                            color: colors.primary,
                            semanticLabel: 'Favourite'),
                    ]),
                    Text(_hours(place), style: text.bodySmall),
                    if (place['open_now'] == true) ...[
                      const SizedBox(height: 10),
                      Text(
                        '${crowdWord(level)}, ${place['wait_minutes']} min wait',
                        style: text.titleMedium!
                            .copyWith(color: colors.crowd(level)),
                      ),
                      if (_better(place) case final better?)
                        Text(better, style: text.bodySmall),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox.square(
                  dimension: 64,
                  child: PlacePhoto(
                    slug: place['slug'] as String?,
                    category: place['category'] as String?,
                  ),
                ),
              ),
              const SizedBox(width: 14),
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
                    Text(_hours(place), style: text.bodySmall),
                    if (_better(place) case final better?)
                      Text(better, style: text.bodySmall),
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
            ],
          ),
        ),
      ),
    );
  }
}
