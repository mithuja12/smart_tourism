// destination.dart
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'info.dart';
import 'api_service.dart';
import 'wait_report.dart';
import '../theme.dart';

class DestinationScreen extends StatefulWidget {
  final String destinationName;

  const DestinationScreen({super.key, required this.destinationName});

  @override
  State<DestinationScreen> createState() => _DestinationScreenState();
}

class _DestinationScreenState extends State<DestinationScreen>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _entryController;
  late AnimationController _ringController;
  late Animation<double> _pulse;
  late Animation<double> _entry;
  late Animation<double> _ring;

  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _apiData;

  final List<Map<String, dynamic>> _cardMeta = [
    {
      'id': 'crowd',
      'title': 'Crowd Analysis',
      'subtitle': 'Estimated density & wait',
      'icon': Icons.people_rounded,
      'gradient': [Color(0xFF1A1040), Color(0xFF0F0A28)],
      'accentColor': Color(0xFFFF5252),
    },
    {
      'id': 'parking',
      'title': 'Parking Availability',
      'subtitle': 'Estimated availability',
      'icon': Icons.local_parking_rounded,
      'gradient': [Color(0xFF0A2040), Color(0xFF061428)],
      'accentColor': Color(0xFF448AFF),
    },
    {
      'id': 'besttime',
      'title': 'Best Visiting Time',
      'subtitle': 'AI-powered timing insights',
      'icon': Icons.schedule_rounded,
      'gradient': [Color(0xFF1A2A0A), Color(0xFF0F1A06)],
      'accentColor': Color(0xFF69F0AE),
    },
    {
      'id': 'ai',
      'title': 'AI Recommendation',
      'subtitle': 'Smart alternatives & routes',
      'icon': Icons.auto_awesome_rounded,
      'gradient': [Color(0xFF1A0A30), Color(0xFF10061E)],
      'accentColor': Color(0xFFE040FB),
    },
  ];

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();

    _pulse = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _entry = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutCubic,
    );
    _ring = CurvedAnimation(parent: _ringController, curve: Curves.linear);

    _loadData();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _entryController.dispose();
    _ringController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data = await ApiService.getTourism(widget.destinationName);
      if (!mounted) return;
      setState(() {
        _apiData = data;
        _isLoading = false;
      });
      _entryController.forward(from: 0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  // ---- Helpers to safely read API fields ----
  Map<String, dynamic> get _weather =>
      (_apiData?['weather'] as Map<String, dynamic>?) ?? const {};
  Map<String, dynamic> get _crowd =>
      (_apiData?['crowd'] as Map<String, dynamic>?) ?? const {};

  int get _crowdPercentage =>
      (_crowd['crowd_percentage'] as num?)?.toInt() ?? 0;
  String get _crowdLabel => (_crowd['crowd_level'] as String?) ?? 'Unknown';
  String get _waitingTime => (_crowd['waiting_time'] as String?) ?? 'N/A';
  int get _parkingAvailable =>
      (_crowd['parking_available'] as num?)?.toInt() ?? 0;
  int get _parkingTotal => (_crowd['parking_total'] as num?)?.toInt() ?? 0;
  double get _temperature =>
      (_weather['temperature'] as num?)?.toDouble() ?? 0.0;
  int get _humidity => (_weather['humidity'] as num?)?.toInt() ?? 0;
  String get _condition => (_weather['condition'] as String?) ?? 'N/A';
  String get _weatherDescription =>
      (_weather['description'] as String?) ?? '';
  String get _aiRecommendation =>
      (_apiData?['ai_recommendation'] as String?)?.trim() ??
      'No AI recommendation available right now.';

  Color get _crowdColor {
    switch (_crowdLabel.toLowerCase()) {
      case 'high':
        return context.colors.red;
      case 'medium':
        return context.colors.amber;
      case 'low':
        return context.colors.teal;
      default:
        return context.colors.muted;
    }
  }

  void _navigateToInfo(String cardId, String cardTitle, Color accentColor) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => InfoScreen(
          cardId: cardId,
          cardTitle: cardTitle,
          destinationName: widget.destinationName,
          accentColor: accentColor,
          destinationData: _apiData ?? const {},
        ),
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
    if (_isLoading) {
      return _buildStateScaffold(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(context.colors.teal),
            ),
            SizedBox(height: 16),
            Text(
              'Loading destination...',
              style: TextStyle(color: context.colors.textSoft, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return _buildStateScaffold(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                color: context.colors.red,
                size: 40,
              ),
              const SizedBox(height: 16),
              Text(
                'Couldn\'t load this destination',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style:
                    TextStyle(color: context.colors.textSoft, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _loadData,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildAppBar(),
          _buildCrowdPulseBanner(),
          _buildClosedNotice(),
          _buildAlternatives(),
          _buildStatsRow(),
          _buildWaitReport(),
          _buildSectionHeader('Dashboard'),
          _buildDashboardCards(),
          _buildAiInsightBanner(),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _buildStateScaffold({required Widget child}) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(
        backgroundColor: context.colors.background,
        elevation: 0,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.border),
            ),
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: context.colors.text,
              size: 16,
            ),
          ),
        ),
        title: Text(
          widget.destinationName,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: context.colors.text,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: Center(child: child),
    );
  }

  Widget _buildAppBar() {
    return SliverAppBar(
      expandedHeight: 0,
      floating: true,
      pinned: true,
      backgroundColor: context.colors.background,
      surfaceTintColor: Colors.transparent,
      leading: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          margin: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.colors.border),
          ),
          child: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: context.colors.text,
            size: 16,
          ),
        ),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.destinationName,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: context.colors.text,
              letterSpacing: -0.3,
            ),
          ),
          Text(
            'Live weather, estimated crowd',
            style: TextStyle(
              fontSize: 11,
              color: context.colors.muted,
            ),
          ),
        ],
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 16, top: 10, bottom: 10),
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
                'ESTIMATE',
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

  Widget _buildCrowdPulseBanner() {
    final crowdLevel = _crowdPercentage;
    final crowdColor = _crowdColor;

    return SliverToBoxAdapter(
      child: FadeTransition(
        opacity: _entry,
        child: Container(
          margin: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [context.colors.hero, context.colors.heroEnd],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: context.colors.heroBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: context.colors.shadow,
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              SizedBox(
                width: 100,
                height: 100,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _ring,
                      builder: (context, child) {
                        return CustomPaint(
                          painter: _PulseRingPainter(
                            progress: _ring.value,
                            crowdLevel: crowdLevel,
                            color: crowdColor,
                          ),
                          size: const Size(100, 100),
                        );
                      },
                    ),
                    AnimatedBuilder(
                      animation: _pulse,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _pulse.value * 0.97,
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: context.colors.hero,
                              border: Border.all(
                                color: crowdColor.withAlpha(128),
                                width: 2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '$crowdLevel%',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: crowdColor,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                Text(
                                  'CROWD',
                                  style: TextStyle(
                                    fontSize: 7,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                    color: context.colors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: crowdColor.withAlpha(26),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _crowdLabel.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                              color: crowdColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Congestion',
                          style: TextStyle(
                            fontSize: 13,
                            color: context.colors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Crowd density is currently $_crowdLabel\nin ${widget.destinationName}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.colors.text,
                        height: 1.35,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 13,
                          color: context.colors.muted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Wait: $_waitingTime  ·  $_condition',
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatsRow() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Row(
          children: [
            Expanded(
              child: _buildStatCard(
                icon: Icons.local_parking_rounded,
                value: '$_parkingAvailable',
                label: 'Parking Free',
                color: context.colors.teal,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                icon: Icons.wb_sunny_rounded,
                value: '${_temperature.toStringAsFixed(1)}°C',
                label: _condition,
                color: context.colors.amber,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                icon: Icons.water_drop_rounded,
                value: '$_humidity%',
                label: 'Humidity',
                color: context.colors.pink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClosedNotice() {
    final data = _apiData ?? const {};
    if (data['open_now'] != false) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final check = data['hours_verified'] == true ? '' : ' (not confirmed)';
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Row(
          children: [
            Icon(Icons.lock_clock_rounded,
                color: context.colors.amber, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Probably closed now. Listed hours: '
                '${data['opens']} to ${data['closes']}$check.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.colors.amber,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Quieter places to go instead. Empty unless this place is busy.
  Widget _buildAlternatives() {
    final places = (_apiData?['alternatives'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    if (places.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final colors = context.colors;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Material(
          color: colors.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colors.amber),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text(
                  'This place is busy. Go here instead:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
              ),
              for (final place in places)
                ListTile(
                  leading: Icon(Icons.alt_route_rounded, color: colors.teal),
                  title: Text(
                    place['name'] as String,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  subtitle: Text(
                    'About ${place['drive_minutes']} min drive, '
                    '${place['wait_minutes']} min wait (estimates)',
                    style: TextStyle(fontSize: 12, color: colors.muted),
                  ),
                  trailing:
                      Icon(Icons.chevron_right_rounded, color: colors.muted),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => DestinationScreen(
                        destinationName: place['name'] as String,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reportWait() async {
    final updated = await showWaitReport(context, widget.destinationName);
    if (updated == null || !mounted) return;
    setState(() => _apiData = {...?_apiData, ...updated});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Thank you! The estimate is updated.')),
    );
  }

  Widget _buildWaitReport() {
    final reports = (_crowd['visitor_reports'] as num?)?.toInt() ?? 0;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _reportWait,
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.colors.teal,
                  side: BorderSide(color: context.colors.teal),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.timer_outlined, size: 18),
                label: const Text('How long did you wait?'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              switch (reports) {
                0 => 'Estimate only. No visitor reports for this time yet.',
                1 => 'Estimate, adjusted using 1 visitor report.',
                _ => 'Estimate, adjusted using $reports visitor reports.',
              },
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: context.colors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: value.length > 5 ? 10 : 15,
              fontWeight: FontWeight.w800,
              color: context.colors.text,
              letterSpacing: -0.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: context.colors.muted,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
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
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardCards() {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 0.88,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final card = _cardMeta[index];
            return AnimatedBuilder(
              animation: _entry,
              builder: (context, child) {
                final delay = index * 0.12;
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
              child: _buildDashboardCard(card),
            );
          },
          childCount: _cardMeta.length,
        ),
      ),
    );
  }

  String _badgeTextFor(String cardId) {
    switch (cardId) {
      case 'crowd':
        return _crowdLabel.toUpperCase();
      case 'parking':
        return '$_parkingAvailable FREE';
      case 'besttime':
        return 'AI TIP';
      case 'ai':
        return 'INSIGHT';
      default:
        return '';
    }
  }

  Widget _buildDashboardCard(Map<String, dynamic> card) {
    final brightAccent = card['accentColor'] as Color;
    final accentColor = context.colors.accent(brightAccent);
    final cardId = card['id'] as String;
    final badgeColor =
        cardId == 'crowd' ? _crowdColor : accentColor;

    return GestureDetector(
      onTap: () => _navigateToInfo(
        cardId,
        card['title'] as String,
        brightAccent,
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: context.colors.cardGradient(
              brightAccent,
              card['gradient'] as List<Color>,
            ),
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: accentColor.withAlpha(51),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: accentColor.withAlpha(20),
              blurRadius: 20,
              offset: const Offset(0, 8),
              spreadRadius: -4,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accentColor.withAlpha(26),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: accentColor.withAlpha(51),
                      ),
                    ),
                    child: Icon(
                      card['icon'] as IconData,
                      color: accentColor,
                      size: 22,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: badgeColor.withAlpha(26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _badgeTextFor(cardId),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: badgeColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                card['title'] as String,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: context.colors.text,
                  letterSpacing: -0.2,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                card['subtitle'] as String,
                style: TextStyle(
                  fontSize: 11,
                  color: context.colors.muted,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'View details',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: accentColor,
                    ),
                  ),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiInsightBanner() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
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
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [context.colors.pink, context.colors.violet],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.tips_and_updates_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Insight',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: context.colors.pink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _aiRecommendation,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.colors.textSoft,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// Signature element: animated crowd pulse ring
class _PulseRingPainter extends CustomPainter {
  final double progress;
  final int crowdLevel;
  final Color color;

  _PulseRingPainter({
    required this.progress,
    required this.crowdLevel,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2;

    final trackPaint = Paint()
      ..color = color.withAlpha(26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, outerRadius - 4, trackPaint);

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final sweepAngle = 2 * math.pi * (crowdLevel.clamp(0, 100) / 100);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerRadius - 4),
      -math.pi / 2,
      sweepAngle,
      false,
      arcPaint,
    );

    final outerAlpha =
        ((1 - (progress % 1.0)) * 180).round().clamp(0, 255);
    final outerRingPaint = Paint()
      ..color = color.withAlpha(outerAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final outerRingRadius = (outerRadius - 4) + (12 * (progress % 1.0));
    canvas.drawCircle(center, outerRingRadius, outerRingPaint);

    final secondProgress = (progress + 0.5) % 1.0;
    final secondAlpha =
        ((1 - secondProgress) * 120).round().clamp(0, 255);
    final secondRingPaint = Paint()
      ..color = color.withAlpha(secondAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final secondRingRadius = (outerRadius - 4) + (12 * secondProgress);
    canvas.drawCircle(center, secondRingRadius, secondRingPaint);
  }

  @override
  bool shouldRepaint(covariant _PulseRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.crowdLevel != crowdLevel ||
      oldDelegate.color != color;
}