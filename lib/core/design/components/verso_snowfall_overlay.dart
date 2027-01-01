import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// A lightweight, non-blocking snowfall & starlight overlay for December / Noel.
///
/// Uses integer loop cycles so wrapping from 1.0 -> 0.0 is completely seamless
/// and isolates repaints inside a [RepaintBoundary] + [IgnorePointer].
class VersoSnowfallOverlay extends StatefulWidget {
  const VersoSnowfallOverlay({
    required this.enabled,
    super.key,
  });

  final bool enabled;

  @override
  State<VersoSnowfallOverlay> createState() => _VersoSnowfallOverlayState();
}

class _VersoSnowfallOverlayState extends State<VersoSnowfallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_SnowFlake> _flakes;

  static const _cycleDuration = Duration(seconds: 18);
  static const _flakeCount = 26;

  @override
  void initState() {
    super.initState();
    _flakes = _generateFlakes();
    _controller = AnimationController(vsync: this, duration: _cycleDuration);
    if (widget.enabled) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant VersoSnowfallOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.enabled && _controller.isAnimating) {
      _controller.stop();
    }
  }

  List<_SnowFlake> _generateFlakes() {
    final rng = Random(1225);
    return List.generate(_flakeCount, (index) {
      return _SnowFlake(
        xNorm: rng.nextDouble(),
        yOffset: rng.nextDouble(),
        radius: 1.4 + rng.nextDouble() * 2.4,
        cycles: 1 + rng.nextInt(2), // 1 or 2 loops per cycle -> seamless wrap
        swayAmplitude: 8 + rng.nextDouble() * 14,
        phase: rng.nextDouble() * 2 * pi,
        opacity: 0.18 + rng.nextDouble() * 0.24,
        isStarlight: index % 6 == 0,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }

    final isLight = Theme.of(context).brightness == Brightness.light;
    final snowColor =
        isLight ? const Color(0xFF8FA1B1) : const Color(0xFFF5EFE6);
    final starColor =
        isLight ? const Color(0xFFC98B20) : const Color(0xFFE4A93C);

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return CustomPaint(
              painter: _SnowfallPainter(
                progress: _controller.value,
                flakes: _flakes,
                snowColor: snowColor,
                starColor: starColor,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _SnowFlake {
  const _SnowFlake({
    required this.xNorm,
    required this.yOffset,
    required this.radius,
    required this.cycles,
    required this.swayAmplitude,
    required this.phase,
    required this.opacity,
    required this.isStarlight,
  });

  final double xNorm;
  final double yOffset;
  final double radius;
  final int cycles;
  final double swayAmplitude;
  final double phase;
  final double opacity;
  final bool isStarlight;
}

class _SnowfallPainter extends CustomPainter {
  const _SnowfallPainter({
    required this.progress,
    required this.flakes,
    required this.snowColor,
    required this.starColor,
  });

  final double progress;
  final List<_SnowFlake> flakes;
  final Color snowColor;
  final Color starColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final paint = Paint()..style = PaintingStyle.fill;
    final totalHeight = size.height + 24;

    for (final flake in flakes) {
      final yNorm = (flake.yOffset + progress * flake.cycles) % 1.0;
      final y = yNorm * totalHeight - 12;
      final sway = sin(progress * flake.cycles * 2 * pi + flake.phase) *
          flake.swayAmplitude;
      final x = (flake.xNorm * size.width + sway) % size.width;

      if (flake.isStarlight) {
        final twinkle =
            0.55 + 0.45 * sin(progress * 4 * pi + flake.phase).abs();
        paint.color = starColor.withValues(alpha: flake.opacity * twinkle);
        _drawFourPointStar(canvas, Offset(x, y), flake.radius * 1.45, paint);
      } else {
        paint.color = snowColor.withValues(alpha: flake.opacity);
        canvas.drawCircle(Offset(x, y), flake.radius, paint);
      }
    }
  }

  void _drawFourPointStar(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    final inner = radius * 0.34;
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + inner, center.dy - inner)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx + inner, center.dy + inner)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - inner, center.dy + inner)
      ..lineTo(center.dx - radius, center.dy)
      ..lineTo(center.dx - inner, center.dy - inner)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SnowfallPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.snowColor != snowColor ||
      oldDelegate.starColor != starColor;
}
