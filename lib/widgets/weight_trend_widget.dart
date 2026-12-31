import 'dart:math';

import 'package:flutter/material.dart';

import '../services/wrapped_analytics.dart';

/// Crisp glowing weight trend sparkline with soft gradient fill and highlighted
/// Start & End weigh-in anchor dots. Supports deterministic [progress] (`0.0..1.0`)
/// for both live slide entrance and MP4 video export.
class WeightTrendChart extends StatelessWidget {
  const WeightTrendChart({
    super.key,
    required this.points,
    required this.accentColor,
    required this.secondaryColor,
    required this.startLabel,
    required this.endLabel,
    this.height = 112,
    this.compact = false,
    this.progress = 1.0,
  });

  final List<WeightPoint> points;
  final Color accentColor;
  final Color secondaryColor;
  final String startLabel;
  final String endLabel;
  final double height;
  final bool compact;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _WeightTrendPainter(
                points: points,
                accentColor: accentColor,
                secondaryColor: secondaryColor,
                progress: progress.clamp(0.0, 1.0),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                startLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: compact ? 9.5 : 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                endLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: accentColor,
                  fontSize: compact ? 9.5 : 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _WeightTrendPainter extends CustomPainter {
  const _WeightTrendPainter({
    required this.points,
    required this.accentColor,
    required this.secondaryColor,
    required this.progress,
  });

  final List<WeightPoint> points;
  final Color accentColor;
  final Color secondaryColor;
  final double progress;

  static final Paint _gridPaint = Paint()
    ..color = Colors.white.withAlpha(24)
    ..strokeWidth = 1.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const padX = 10.0;
    const padTop = 14.0;
    const padBottom = 10.0;
    final chartW = max(1.0, size.width - padX * 2);
    final chartH = max(1.0, size.height - padTop - padBottom);

    // Subtle horizontal reference grid lines
    for (var i = 0; i < 3; i++) {
      final y = padTop + chartH * (i / 2.0);
      canvas.drawLine(Offset(padX, y), Offset(size.width - padX, y), _gridPaint);
    }

    var minVal = points.first.kg;
    var maxVal = points.first.kg;
    for (final p in points) {
      if (p.kg < minVal) minVal = p.kg;
      if (p.kg > maxVal) maxVal = p.kg;
    }
    final span = max(1.0, maxVal - minVal);
    final yMin = minVal - span * 0.14;
    final yMax = maxVal + span * 0.14;
    final yRange = max(0.5, yMax - yMin);

    final coords = <Offset>[];
    if (points.length == 1) {
      final y = padTop + chartH * 0.5;
      coords.add(Offset(padX, y));
      coords.add(Offset(size.width - padX, y));
    } else {
      for (var i = 0; i < points.length; i++) {
        final x = padX + (i / (points.length - 1)) * chartW;
        final normY = (points[i].kg - yMin) / yRange;
        final y = padTop + (1.0 - normY) * chartH;
        coords.add(Offset(x, y));
      }
    }

    // Build smooth cubic spline path
    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final midX = (p0.dx + p1.dx) * 0.5;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, size.height - padBottom)
      ..lineTo(coords.first.dx, size.height - padBottom)
      ..close();

    // Clip horizontally for smooth left-to-right animated draw-in
    canvas.save();
    final clipRight = padX + chartW * progress + 12.0;
    canvas.clipRect(Rect.fromLTWH(0, 0, clipRight, size.height));

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          accentColor.withAlpha(88),
          secondaryColor.withAlpha(18),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, padTop, size.width, chartH));
    canvas.drawPath(fillPath, fillPaint);

    // Outer soft glow stroke
    final glowPaint = Paint()
      ..color = accentColor.withAlpha(90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(linePath, glowPaint);

    // Crisp foreground line
    final strokePaint = Paint()
      ..shader = LinearGradient(
        colors: [secondaryColor, accentColor],
      ).createShader(Rect.fromLTWH(padX, 0, chartW, size.height))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    canvas.restore();

    // Start anchor dot
    if (progress > 0.04) {
      final startDot = coords.first;
      canvas.drawCircle(startDot, 5.5, Paint()..color = secondaryColor);
      canvas.drawCircle(startDot, 2.5, Paint()..color = const Color(0xFF061520));
    }

    // End anchor dot (pops in once trace reaches the end)
    if (progress > 0.92) {
      final endDot = coords.last;
      canvas.drawCircle(endDot, 9.0, Paint()..color = accentColor.withAlpha(75));
      canvas.drawCircle(endDot, 5.5, Paint()..color = accentColor);
      canvas.drawCircle(endDot, 2.4, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _WeightTrendPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.points != points;
}
