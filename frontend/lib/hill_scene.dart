// hill_scene.dart
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'theme.dart';

/// The Palani hills with mist drifting between them and a rowing boat on the
/// lake. It is drawn, so it is sharp at any size. It follows the theme: a misty
/// morning in light, a moonlit night in dark.
///
/// Holds still for people who have asked their device for less motion.
class HillScene extends StatefulWidget {
  /// Whether to include the lake at the bottom, for tall spaces.
  final bool lake;

  const HillScene({super.key, this.lake = false});

  @override
  State<HillScene> createState() => _HillSceneState();
}

class _HillSceneState extends State<HillScene>
    with SingleTickerProviderStateMixin {
  // Everything that moves makes a whole number of trips per turn, so the
  // scene repeats without a visible jump.
  late final _time =
      AnimationController(vsync: this, duration: const Duration(seconds: 80));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 0.2;
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: ClipRect(
            child: CustomPaint(
              size: Size.infinite,
              painter: HillPainter(
                time: _time,
                dark: context.colors.isDark,
                lake: widget.lake,
              ),
            ),
          ),
        ),
      );
}

class HillPainter extends CustomPainter {
  final Animation<double> time;
  final bool dark;
  final bool lake;

  HillPainter({required this.time, required this.dark, this.lake = false})
      : super(repaint: time);

  Color _pick(int light, int night) => Color(dark ? night : light);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, t = time.value;
    final ground = lake ? h * 0.74 : h;
    // Hills keep their shape instead of stretching with the window.
    final unit = math.min(h, 700.0);

    canvas.drawRect(Offset.zero & size, Paint()..color = _pick(0xFFDFEAE4, 0xFF111C1A));
    canvas.drawCircle(
      Offset(w * 0.8, ground * 0.2 + 10),
      unit * 0.07,
      Paint()..color = _pick(0xFFF7E7B4, 0xFFD9DDCB),
    );
    if (!lake) _birds(canvas, w, h, t);

    _ridge(canvas, w, ground, unit * 0.52, 0.0, 420, _pick(0xFFCBDCD3, 0xFF182826));
    _mist(canvas, w, ground - unit * 0.30, unit, t, 1, 0.0);
    _ridge(canvas, w, ground, unit * 0.36, 2.1, 330, _pick(0xFFAFC9BB, 0xFF1D3330));
    _mist(canvas, w, ground - unit * 0.17, unit, t, 2, 0.45);
    _ridge(canvas, w, ground, unit * 0.20, 4.4, 260, _pick(0xFF7FA590, 0xFF1B3B33));
    _pines(canvas, w, ground, unit);
    if (lake) _lake(canvas, size, ground, t);
  }

  double _height(double x, double height, double seed, double width) =>
      height *
      (0.72 +
          0.20 * math.sin(x / width + seed) +
          0.08 * math.sin(x / width * 2.7 + seed * 3));

  void _ridge(Canvas canvas, double w, double ground, double height, double seed,
      double width, Color color) {
    final path = Path()..moveTo(0, ground);
    for (var x = 0.0; x <= w + 8; x += 8) {
      path.lineTo(x, ground - _height(x, height, seed, width));
    }
    path
      ..lineTo(w + 8, ground)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  /// Three long soft banks that cross the whole width and come back around.
  void _mist(Canvas canvas, double w, double y, double unit, double t,
      int trips, double offset) {
    final color = _pick(0xFFF4F8F5, 0xFF6F8A86).withAlpha(dark ? 60 : 200);
    final long = math.max(w * 0.7, 420.0), high = unit * 0.16;
    for (var i = 0; i < 3; i++) {
      final at = (t * trips + offset + i / 3) % 1;
      final rect = Rect.fromCenter(
        center: Offset(-long / 2 + at * (w + long), y + (i - 1) * high * 0.3),
        width: long,
        height: high,
      );
      canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withAlpha(0)],
            transform: _Squash(rect),
          ).createShader(Rect.fromCircle(center: rect.center, radius: long / 2)),
      );
    }
  }

  void _pines(Canvas canvas, double w, double ground, double unit) {
    final paint = Paint()..color = _pick(0xFF2F5D48, 0xFF0C1D18);
    final random = math.Random(7); // the same trees every time
    for (var x = -10.0; x < w + 20; x += 13 + random.nextDouble() * 26) {
      final tall = unit * (0.05 + random.nextDouble() * 0.075);
      final path = Path();
      for (var tier = 0; tier < 3; tier++) {
        final top = ground - tall + tier * tall * 0.25;
        final half = tall * (0.13 + tier * 0.07);
        path
          ..moveTo(x, top)
          ..lineTo(x + half, top + tall * 0.42)
          ..lineTo(x - half, top + tall * 0.42)
          ..close();
      }
      canvas.drawPath(path, paint);
    }
    canvas.drawRect(
      Rect.fromLTWH(0, ground - unit * 0.02, w, unit * 0.02 + 1),
      paint,
    );
  }

  void _birds(Canvas canvas, double w, double h, double t) {
    final paint = Paint()
      ..color = _pick(0xFF4C6659, 0xFF5D7570)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    for (var i = 0; i < 4; i++) {
      final x = ((t * 2) % 1) * (w + 160) - 80 - i * 17.0;
      final y = h * 0.09 + (i.isEven ? i * 5 : -i * 4) + 5 * math.sin(t * 40 + i);
      final flap = 3.5 * math.sin(t * 2 * math.pi * 90 + i);
      canvas.drawPath(
        Path()
          ..moveTo(x - 6, y - flap)
          ..quadraticBezierTo(x - 2, y - 2, x, y)
          ..quadraticBezierTo(x + 2, y - 2, x + 6, y - flap),
        paint,
      );
    }
  }

  void _lake(Canvas canvas, Size size, double shore, double t) {
    final w = size.width, deep = size.height - shore;
    canvas.drawRect(
      Rect.fromLTWH(0, shore, w, deep),
      Paint()..color = _pick(0xFFA9C6C4, 0xFF16302F),
    );
    final ripple = Paint()
      ..color = _pick(0xFFD3E3E0, 0xFF2B4B49)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final random = math.Random(3);
    for (var i = 0; i < 26; i++) {
      final y = shore + deep * (0.08 + 0.88 * random.nextDouble());
      final x = random.nextDouble() * w + 14 * math.sin(t * 2 * math.pi * 6 + i);
      final long = 14 + random.nextDouble() * 44;
      canvas.drawLine(Offset(x, y), Offset(x + long, y), ripple);
    }

    // The boat, rowing slowly across.
    final x = (t + 0.35) % 1 * (w + 160) - 80;
    final y = shore + deep * 0.42 + 1.5 * math.sin(t * 2 * math.pi * 20);
    final hull = Paint()..color = _pick(0xFF7A3B22, 0xFFB9785A);
    final person = Paint()..color = _pick(0xFF22372D, 0xFFD5DED8);
    final oar = Paint()
      ..color = _pick(0xFF22372D, 0xFFD5DED8)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final stroke = math.sin(t * 2 * math.pi * 24);
    canvas.drawLine(Offset(x - 40, y + 13), Offset(x + 34, y + 13), ripple);
    canvas.drawCircle(Offset(x - 2, y - 19), 4.5, person);
    canvas.drawRRect(
      RRect.fromLTRBR(x - 7, y - 14, x + 3, y + 2, const Radius.circular(4)),
      person,
    );
    canvas.drawLine(Offset(x, y - 7), Offset(x + 6 + stroke * 15, y + 12), oar);
    canvas.drawPath(
      Path()
        ..moveTo(x - 32, y - 2)
        ..lineTo(x + 34, y - 4)
        ..quadraticBezierTo(x + 26, y + 11, x + 14, y + 11)
        ..lineTo(x - 20, y + 11)
        ..quadraticBezierTo(x - 29, y + 9, x - 32, y - 2)
        ..close(),
      hull,
    );
  }

  @override
  bool shouldRepaint(HillPainter old) => old.dark != dark || old.lake != lake;
}

/// Flattens a round gradient to fill a wide oval.
class _Squash extends GradientTransform {
  final Rect rect;

  const _Squash(this.rect);

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.identity()
        ..translateByDouble(rect.center.dx, rect.center.dy, 0, 1)
        ..scaleByDouble(1, rect.height / rect.width, 1, 1)
        ..translateByDouble(-rect.center.dx, -rect.center.dy, 0, 1);
}
