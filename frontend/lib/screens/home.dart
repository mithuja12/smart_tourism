// home.dart
import 'package:flutter/material.dart';
import 'destination.dart';
import 'planner.dart';
import 'api_service.dart';
import '../theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TickerProviderStateMixin {
  late AnimationController _entryController;
  late AnimationController _pulseController;
  late Animation<double> _entry;
  late Animation<double> _pulse;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Default destination shown on first load.
  static const String _defaultDestination = 'Bryant Park';
  String _currentDestination = _defaultDestination;

  bool _isLoadingBanner = true;
  String? _bannerError;
  Map<String, dynamic>? _bannerData;

  bool _isLoadingPlaces = true;
  String? _placesError;
  List<Map<String, dynamic>> _places = [];

  // Card styling by place category. Unknown categories use _defaultStyle.
  static const Map<String, Map<String, dynamic>> _categoryStyles = {
    'viewpoint': {
      'icon': Icons.terrain_rounded,
      'gradient': [Color(0xFF1A1040), Color(0xFF0F0A28)],
      'accentColor': Color(0xFF69F0AE),
    },
    'park': {
      'icon': Icons.local_florist_rounded,
      'gradient': [Color(0xFF1A0A30), Color(0xFF10061E)],
      'accentColor': Color(0xFFE040FB),
    },
    'waterfall': {
      'icon': Icons.water_rounded,
      'gradient': [Color(0xFF0A2040), Color(0xFF061428)],
      'accentColor': Color(0xFF448AFF),
    },
    'cave': {
      'icon': Icons.landscape_rounded,
      'gradient': [Color(0xFF1A2A0A), Color(0xFF0F1A06)],
      'accentColor': Color(0xFF00C9B1),
    },
  };
  static const Map<String, dynamic> _defaultStyle = {
    'icon': Icons.forest_rounded,
    'gradient': [Color(0xFF0F1E35), Color(0xFF0A1628)],
    'accentColor': Color(0xFFFFB347),
  };

  List<Map<String, dynamic>> get _filteredDestinations {
    if (_searchQuery.isEmpty) return _places;
    return _places
        .where((d) => (d['name'] as String)
            .toLowerCase()
            .contains(_searchQuery.toLowerCase()))
        .toList();
  }

  @override
  void initState() {
    super.initState();

    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _entry = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutCubic,
    );
    _pulse = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });

    _fetchPlaces();
    _fetchBannerData(_defaultDestination);
  }

  @override
  void dispose() {
    _entryController.dispose();
    _pulseController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchPlaces() async {
    setState(() {
      _isLoadingPlaces = true;
      _placesError = null;
    });

    try {
      final places = await ApiService.getPlaces();
      if (!mounted) return;
      setState(() {
        _places = [
          for (final place in places)
            {
              ...place,
              ...(_categoryStyles[place['category']] ?? _defaultStyle),
              'location': '${place['region']}, ${place['state']}',
            },
        ];
        _isLoadingPlaces = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _placesError = e.toString();
        _isLoadingPlaces = false;
      });
    }
  }

  Future<void> _fetchBannerData(String destination) async {
    setState(() {
      _isLoadingBanner = true;
      _bannerError = null;
      _currentDestination = destination;
    });

    try {
      final data = await ApiService.getTourism(destination);
      if (!mounted) return;
      setState(() {
        _bannerData = data;
        _isLoadingBanner = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = e.toString();
        _isLoadingBanner = false;
      });
    }
  }

  void _onSearchSubmitted(String value) {
    final query = value.trim();
    if (query.isEmpty) return;
    _fetchBannerData(query);
  }

  void _navigateToDestination(String name) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            DestinationScreen(destinationName: name),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity:
                CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.05),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              )),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 380),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildAppBar(),
          _buildSearchBar(),
          _buildAiBanner(),
          if (_places.isNotEmpty) _buildPlannerCard(),
          _buildSectionHeader('Popular Destinations'),
          _buildDestinationsList(),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _buildAppBar() {
    return SliverAppBar(
      expandedHeight: 0,
      floating: true,
      pinned: true,
      backgroundColor: context.colors.background,
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: false,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Smart Tourism AI',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: context.colors.text,
              letterSpacing: -0.3,
            ),
          ),
          Text(
            'AI-powered destination insights',
            style: TextStyle(
              fontSize: 11,
              color: context.colors.muted,
            ),
          ),
        ],
      ),
      actions: [
        const ThemeToggleButton(),
        Container(
          margin: const EdgeInsets.only(left: 4, right: 16, top: 10, bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: context.colors.teal.withAlpha(26),
            borderRadius: BorderRadius.circular(10),
            border:
                Border.all(color: context.colors.teal.withAlpha(77)),
          ),
          child: Row(
            children: [
              AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) => Transform.scale(
                  scale: _pulse.value,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: context.colors.teal,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                'BETA',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                  color: context.colors.teal,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return SliverToBoxAdapter(
      child: FadeTransition(
        opacity: _entry,
        child: Container(
          margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.colors.border),
          ),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: _onSearchSubmitted,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 14,
            ),
            decoration: InputDecoration(
              hintText: 'Search a destination and press enter...',
              hintStyle: TextStyle(color: context.colors.muted),
              prefixIcon: Icon(
                Icons.search_rounded,
                color: context.colors.muted,
                size: 20,
              ),
              suffixIcon: _searchQuery.isNotEmpty
                  ? GestureDetector(
                      onTap: () => _searchController.clear(),
                      child: Icon(
                        Icons.close_rounded,
                        color: context.colors.muted,
                        size: 18,
                      ),
                    )
                  : null,
              filled: true,
              fillColor: Colors.transparent,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAiBanner() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            return Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    context.colors.pink.withAlpha(20),
                    context.colors.teal.withAlpha(13),
                  ],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: context.colors.pink.withAlpha(51),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Transform.scale(
                    scale: _pulse.value * 0.97 + 0.05,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [context.colors.pink, context.colors.violet],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: _buildAiBannerContent()),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPlannerCard() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
        child: Material(
          color: context.colors.teal.withAlpha(26),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: context.colors.teal.withAlpha(77)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            leading: Icon(Icons.route_rounded, color: context.colors.teal),
            title: Text(
              'Plan a trip',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.colors.text,
              ),
            ),
            subtitle: Text(
              'Get a timed plan with less waiting',
              style: TextStyle(fontSize: 12, color: context.colors.textSoft),
            ),
            trailing: Icon(
              Icons.arrow_forward_rounded,
              color: context.colors.teal,
              size: 18,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PlannerScreen(places: _places),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAiBannerContent() {
    if (_isLoadingBanner) {
      return Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor:
                  AlwaysStoppedAnimation<Color>(context.colors.pink),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Fetching AI insight for $_currentDestination...',
              style: TextStyle(
                fontSize: 13,
                color: context.colors.textSoft,
              ),
            ),
          ),
        ],
      );
    }

    if (_bannerError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Couldn\'t load AI insight',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: context.colors.red,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _bannerError!,
            style: TextStyle(
              fontSize: 12,
              color: context.colors.textSoft,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => _fetchBannerData(_currentDestination),
            child: Text(
              'Tap to retry',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.colors.teal,
              ),
            ),
          ),
        ],
      );
    }

    final data = _bannerData;
    final recommendation = (data?['ai_recommendation'] as String?)?.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'AI Insight · $_currentDestination',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: context.colors.pink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          (recommendation == null || recommendation.isEmpty)
              ? 'No AI recommendation available for this destination yet.'
              : recommendation,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            color: context.colors.textSoft,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 14),
        child: Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: context.colors.text,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.teal,
              ),
            ),
            const Spacer(),
            Text(
              '${_filteredDestinations.length} places',
              style: TextStyle(
                fontSize: 12,
                color: context.colors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDestinationsList() {
    if (_isLoadingPlaces) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_placesError != null) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            children: [
              Text(
                _placesError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.colors.textSoft, fontSize: 13),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _fetchPlaces,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final destinations = _filteredDestinations;

    if (destinations.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            children: [
              Icon(
                Icons.search_off_rounded,
                color: context.colors.muted,
                size: 40,
              ),
              const SizedBox(height: 12),
              Text(
                'No destinations found for "$_searchQuery"',
                style:
                    TextStyle(color: context.colors.muted, fontSize: 13),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => _navigateToDestination(_searchQuery),
                child: Text(
                  'Search "$_searchQuery" anyway',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.colors.teal,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final destination = destinations[index];
            return AnimatedBuilder(
              animation: _entry,
              builder: (context, child) {
                final delay = index * 0.1;
                final progress =
                    ((_entry.value - delay) / (1.0 - delay)).clamp(0.0, 1.0);
                return Opacity(
                  opacity: progress,
                  child: Transform.translate(
                    offset: Offset(0, 24 * (1 - progress)),
                    child: child,
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _buildDestinationCard(destination),
              ),
            );
          },
          childCount: destinations.length,
        ),
      ),
    );
  }

  Widget _buildDestinationCard(Map<String, dynamic> destination) {
    final brightAccent = destination['accentColor'] as Color;
    final accentColor = context.colors.accent(brightAccent);
    final name = destination['name'] as String;

    return GestureDetector(
      onTap: () => _navigateToDestination(name),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: context.colors.cardGradient(
              brightAccent,
              destination['gradient'] as List<Color>,
            ),
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accentColor.withAlpha(51), width: 1),
          boxShadow: [
            BoxShadow(
              color: accentColor.withAlpha(20),
              blurRadius: 18,
              offset: const Offset(0, 8),
              spreadRadius: -4,
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: accentColor.withAlpha(26),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accentColor.withAlpha(51)),
              ),
              child: Icon(
                destination['icon'] as IconData,
                color: accentColor,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: context.colors.text,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 11,
                        color: context.colors.muted,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          destination['location'] as String,
                          style: TextStyle(
                            fontSize: 11,
                            color: context.colors.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap for insights',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: accentColor.withAlpha(26),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                Icons.arrow_forward_rounded,
                color: accentColor,
                size: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}