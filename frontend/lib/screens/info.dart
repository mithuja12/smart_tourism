// info.dart
import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../theme.dart';

class InfoScreen extends StatefulWidget {
  final String cardId;
  final String cardTitle;
  final String destinationName;
  final Color accentColor;

  /// Full raw API response already fetched by DestinationScreen.
  /// No additional network call is made here.
  final Map<String, dynamic> destinationData;

  const InfoScreen({
    super.key,
    required this.cardId,
    required this.cardTitle,
    required this.destinationName,
    required this.accentColor,
    required this.destinationData,
  });

  @override
  State<InfoScreen> createState() => _InfoScreenState();
}

class _InfoScreenState extends State<InfoScreen>
    with TickerProviderStateMixin {
  late AnimationController _entryController;
  late AnimationController _pulseController;
  late AnimationController _ringController;
  late Animation<double> _entry;
  late Animation<double> _pulse;
  late Animation<double> _ring;

  @override
  void initState() {
    super.initState();

    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();

    _entry = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutCubic,
    );
    _pulse = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _ring = CurvedAnimation(parent: _ringController, curve: Curves.linear);
  }

  @override
  void dispose() {
    _entryController.dispose();
    _pulseController.dispose();
    _ringController.dispose();
    super.dispose();
  }

  // ---- Safe accessors into the raw API response ----
  Map<String, dynamic> get _weather =>
      (widget.destinationData['weather'] as Map<String, dynamic>?) ??
      const {};
  Map<String, dynamic> get _crowd =>
      (widget.destinationData['crowd'] as Map<String, dynamic>?) ?? const {};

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
      (_weather['description'] as String?) ?? 'No description available';
  String get _aiRecommendation =>
      (widget.destinationData['ai_recommendation'] as String?)?.trim() ??
      'No AI recommendation available for this destination yet.';

  Color get _accent => context.colors.accent(widget.accentColor);

  /// Whether this card has a meaningful numeric metric to show in the gauge.
  bool get _hasNumericMetric =>
      widget.cardId == 'crowd' || widget.cardId == 'parking';

  int get _primaryMetric {
    switch (widget.cardId) {
      case 'crowd':
        return _crowdPercentage;
      case 'parking':
        if (_parkingTotal == 0) return 0;
        return (((_parkingTotal - _parkingAvailable) / _parkingTotal) * 100)
            .round();
      default:
        return 0;
    }
  }

  String get _primaryLabel {
    switch (widget.cardId) {
      case 'crowd':
        return _crowdLabel;
      case 'parking':
        return 'Occupied';
      default:
        return '';
    }
  }

  IconData get _heroIcon {
    switch (widget.cardId) {
      case 'crowd':
        return Icons.people_rounded;
      case 'parking':
        return Icons.local_parking_rounded;
      case 'besttime':
        return Icons.schedule_rounded;
      case 'ai':
        return Icons.auto_awesome_rounded;
      default:
        return Icons.info_rounded;
    }
  }

  String get _heroHeadline {
    switch (widget.cardId) {
      case 'crowd':
        return 'Currently $_crowdLabel crowd density\nin ${widget.destinationName}';
      case 'parking':
        return '$_parkingAvailable of $_parkingTotal spots\nare available right now';
      case 'besttime':
        return 'AI-recommended timing for\n${widget.destinationName}';
      case 'ai':
        return 'Smart recommendations for\n${widget.destinationName}';
      default:
        return widget.destinationName;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildAppBar(),
          _buildHeroSection(),
          _buildSectionHeader('Details'),
          _buildDetailContent(),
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
            widget.cardTitle,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: context.colors.text,
              letterSpacing: -0.3,
            ),
          ),
          Text(
            widget.destinationName,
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
            color: _accent.withAlpha(26),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _accent.withAlpha(77)),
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
                      color: _accent,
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
                  letterSpacing: 1.2,
                  color: _accent,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeroSection() {
    final metric = _primaryMetric;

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
              colors: [
                Color.alphaBlend(_accent.withAlpha(31), context.colors.surface),
                context.colors.heroEnd,
              ],
            ),
            borderRadius: BorderRadius.circular(26),
            border:
                Border.all(color: _accent.withAlpha(64), width: 1),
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
                      animation: Listenable.merge([_ring, _entry]),
                      builder: (context, child) {
                        return CustomPaint(
                          painter: _RadialGaugePainter(
                            progress: _ring.value,
                            value: metric * _entry.value,
                            color: _accent,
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
                              color: context.colors.heroEnd,
                              border: Border.all(
                                color: _accent.withAlpha(128),
                                width: 2,
                              ),
                            ),
                            child: _hasNumericMetric
                                ? Column(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '$metric%',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: _accent,
                                          letterSpacing: -0.5,
                                        ),
                                      ),
                                      Text(
                                        _primaryLabel.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 7,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1.0,
                                          color: context.colors.muted,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  )
                                : Icon(
                                    _heroIcon,
                                    color: _accent,
                                    size: 26,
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
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _accent.withAlpha(26),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: _accent.withAlpha(51)),
                      ),
                      child:
                          Icon(_heroIcon, color: _accent, size: 20),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _heroHeadline,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.colors.text,
                        height: 1.35,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.update_rounded,
                          size: 13,
                          color: context.colors.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Estimated, not measured',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.colors.muted,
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
                color: _accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailContent() {
    switch (widget.cardId) {
      case 'crowd':
        return _buildCrowdDetail();
      case 'parking':
        return _buildParkingDetail();
      case 'besttime':
        return _buildBestTimeDetail();
      case 'ai':
        return _buildAiDetail();
      default:
        return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
  }

  // ---------- CROWD ----------
  Widget _buildCrowdDetail() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.timer_outlined,
                    label: 'Wait Time',
                    value: _waitingTime,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.people_alt_rounded,
                    label: 'Crowd Level',
                    value: _crowdLabel,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildTipCard(
              icon: Icons.lightbulb_outline_rounded,
              title: 'AI Recommendation',
              message: _aiRecommendation,
            ),
          ],
        ),
      ),
    );
  }

  // ---------- PARKING ----------
  Widget _buildParkingDetail() {
    final available = _parkingAvailable;
    final total = _parkingTotal;

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.local_parking_rounded,
                    label: 'Available',
                    value: '$available spots',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.garage_rounded,
                    label: 'Assumed Capacity',
                    value: '$total spots',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildOccupancyBar(available, total),
            const SizedBox(height: 14),
            _buildTipCard(
              icon: Icons.directions_car_filled_rounded,
              title: 'AI Recommendation',
              message: _aiRecommendation,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOccupancyBar(int available, int total) {
    final occupied = total - available;
    final ratio = total == 0 ? 0.0 : (occupied / total).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Occupancy',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.colors.text,
                ),
              ),
              Text(
                '${(ratio * 100).round()}%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedBuilder(
            animation: _entry,
            builder: (context, child) {
              return ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: ratio * _entry.value,
                  minHeight: 10,
                  backgroundColor: context.colors.border,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(_accent),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------- BEST TIME ----------
  Widget _buildBestTimeDetail() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.wb_sunny_rounded,
                    label: 'Temperature',
                    value: '${_temperature.toStringAsFixed(1)}°C',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.cloud_rounded,
                    label: 'Condition',
                    value: _weatherDescription,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildTipCard(
              icon: Icons.auto_awesome_rounded,
              title: 'Best Time To Visit',
              message: _aiRecommendation,
            ),
          ],
        ),
      ),
    );
  }

  // ---------- AI RECOMMENDATION ----------
  Widget _buildAiDetail() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.people_rounded,
                    label: 'Crowd',
                    value: '$_crowdPercentage% · $_crowdLabel',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    icon: Icons.local_parking_rounded,
                    label: 'Parking',
                    value: '$_parkingAvailable / $_parkingTotal',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildTipCard(
              icon: Icons.route_rounded,
              title: 'AI Recommendation',
              message: _aiRecommendation,
            ),
          ],
        ),
      ),
    );
  }

  // ---------- SHARED WIDGETS ----------
  Widget _buildMetricCard({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(
        children: [
          Icon(icon, color: _accent, size: 18),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: context.colors.text,
              letterSpacing: -0.3,
            ),
            textAlign: TextAlign.center,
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
          ),
        ],
      ),
    );
  }

  Widget _buildTipCard({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                _accent.withAlpha(20),
                context.colors.teal.withAlpha(13),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _accent.withAlpha(51)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_accent, context.colors.violet],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: _accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.colors.textSoft,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// Signature element: animated radial gauge (matches DestinationScreen's pulse ring style)
class _RadialGaugePainter extends CustomPainter {
  final double progress;
  final double value;
  final Color color;

  _RadialGaugePainter({
    required this.progress,
    required this.value,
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

    final sweepAngle = 2 * math.pi * (value.clamp(0, 100) / 100);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerRadius - 4),
      -math.pi / 2,
      sweepAngle,
      false,
      arcPaint,
    );

    final outerAlpha = ((1 - (progress % 1.0)) * 180).round().clamp(0, 255);
    final outerRingPaint = Paint()
      ..color = color.withAlpha(outerAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final outerRingRadius = (outerRadius - 4) + (12 * (progress % 1.0));
    canvas.drawCircle(center, outerRingRadius, outerRingPaint);

    final secondProgress = (progress + 0.5) % 1.0;
    final secondAlpha = ((1 - secondProgress) * 120).round().clamp(0, 255);
    final secondRingPaint = Paint()
      ..color = color.withAlpha(secondAlpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final secondRingRadius = (outerRadius - 4) + (12 * secondProgress);
    canvas.drawCircle(center, secondRingRadius, secondRingPaint);
  }

  @override
  bool shouldRepaint(covariant _RadialGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.value != value ||
      oldDelegate.color != color;
}