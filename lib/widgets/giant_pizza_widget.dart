import 'dart:math';

import 'package:flutter/material.dart';

/// Stylized, zero-font-dependency Giant Pizza Orbit graphic showing:
///  - Blistered golden crust, tomato sauce, melted mozzarella, pepperoni & basil
///  - Glowing dashed orbit ring tracing the circumference you walked around
///  - Crisp horizontal diameter callout badge (`936 km`) across the pizza
class GiantPizzaOrbit extends StatelessWidget {
  const GiantPizzaOrbit({
    super.key,
    required this.diameterLabel,
    required this.circumferenceLabel,
    required this.accentColor,
    this.size = 188,
    this.compact = false,
  });

  final String diameterLabel;
  final String circumferenceLabel;
  final Color accentColor;
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: size + (compact ? 24 : 30),
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size(size + 28, size + 28),
              painter: _GiantPizzaPainter(accentColor: accentColor),
            ),
          ),
          // Horizontal diameter badge across the center of the pizza
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 10 : 13,
                  vertical: compact ? 4 : 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xE812070B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accentColor, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(150),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chevron_left_rounded, color: accentColor, size: compact ? 15 : 17),
                    Text(
                      diameterLabel,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: compact ? 11.5 : 13.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: accentColor, size: compact ? 15 : 17),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha(170),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'DIAMETER',
                  style: TextStyle(
                    color: Colors.white.withAlpha(220),
                    fontSize: compact ? 7.5 : 8.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
            ],
          ),
          // Orbit circumference pill at bottom edge of the dashed ring
          Positioned(
            bottom: 0,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 9 : 12,
                vertical: compact ? 3 : 4,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF1F0A10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.refresh_rounded,
                    color: accentColor,
                    size: compact ? 11.5 : 13,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$circumferenceLabel crust walked',
                    style: TextStyle(
                      color: Colors.white.withAlpha(230),
                      fontSize: compact ? 9.5 : 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GiantPizzaPainter extends CustomPainter {
  const _GiantPizzaPainter({required this.accentColor});
  final Color accentColor;

  static final Paint _crustOuterPaint = Paint()..color = const Color(0xFFE08E3B);
  static final Paint _crustInnerPaint = Paint()..color = const Color(0xFFF3B05A);
  static final Paint _saucePaint = Paint()..color = const Color(0xFFD6362B);
  static final Paint _cheesePaint = Paint()..color = const Color(0xFFFDD663);
  static final Paint _slicePaint = Paint()
    ..color = const Color(0x45B45309)
    ..strokeWidth = 1.2;
  static final Paint _pepPaint = Paint()..color = const Color(0xFFC82829);
  static final Paint _pepHighlight = Paint()..color = const Color(0x55FF8A80);
  static final Paint _basilPaint = Paint()..color = const Color(0xFF22C55E);
  static final Paint _diamLine = Paint()
    ..color = Colors.white.withAlpha(210)
    ..strokeWidth = 1.6;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 - 4);
    final outerOrbitR = min(size.width, size.height) * 0.46;
    final pizzaR = outerOrbitR * 0.84;

    // 1. Soft warm glow behind pizza
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          accentColor.withAlpha(90),
          const Color(0xFFFF4D6D).withAlpha(35),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: outerOrbitR * 1.15));
    canvas.drawCircle(center, outerOrbitR * 1.15, glowPaint);

    // 2. Dashed orbit ring around the crust
    final orbitPaint = Paint()
      ..color = accentColor.withAlpha(190)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const dashCount = 36;
    const sweep = (2 * pi) / dashCount;
    final orbitRect = Rect.fromCircle(center: center, radius: outerOrbitR);
    for (var i = 0; i < dashCount; i++) {
      canvas.drawArc(orbitRect, i * sweep, sweep * 0.55, false, orbitPaint);
    }

    // Orbit direction dot on top-right
    const dotAngle = -pi / 4;
    final dotPos = Offset(
      center.dx + outerOrbitR * cos(dotAngle),
      center.dy + outerOrbitR * sin(dotAngle),
    );
    canvas.drawCircle(dotPos, 5.0, Paint()..color = accentColor);

    // 3. Golden crust ring
    canvas.drawCircle(center, pizzaR, _crustOuterPaint);
    canvas.drawCircle(center, pizzaR * 0.94, _crustInnerPaint);

    // 4. Tomato sauce ring
    canvas.drawCircle(center, pizzaR * 0.84, _saucePaint);

    // 5. Melted mozzarella cheese base
    canvas.drawCircle(center, pizzaR * 0.78, _cheesePaint);

    // 6. Subtle 8-slice cut lines
    for (var i = 0; i < 4; i++) {
      final a = i * pi / 4;
      final dx = pizzaR * 0.82 * cos(a);
      final dy = pizzaR * 0.82 * sin(a);
      canvas.drawLine(
        Offset(center.dx - dx, center.dy - dy),
        Offset(center.dx + dx, center.dy + dy),
        _slicePaint,
      );
    }

    // 7. Pepperoni slices arranged cleanly around the pie
    const pepCoords = <Offset>[
      Offset(-0.46, -0.36),
      Offset(0.05, -0.52),
      Offset(0.48, -0.30),
      Offset(-0.52, 0.24),
      Offset(0.50, 0.28),
      Offset(-0.18, 0.50),
      Offset(0.24, 0.48),
    ];
    final pr = pizzaR * 0.135;
    for (final p in pepCoords) {
      final pos = Offset(center.dx + p.dx * pizzaR, center.dy + p.dy * pizzaR);
      canvas.drawCircle(pos, pr, _pepPaint);
      canvas.drawCircle(Offset(pos.dx - pr * 0.25, pos.dy - pr * 0.25), pr * 0.25, _pepHighlight);
    }

    // 8. Fresh basil leaf accents
    const basilCoords = <Offset>[
      Offset(-0.22, -0.48),
      Offset(0.32, -0.44),
      Offset(-0.36, 0.44),
      Offset(0.38, 0.04),
    ];
    final bw = pizzaR * 0.13;
    final bh = pizzaR * 0.075;
    for (final b in basilCoords) {
      final pos = Offset(center.dx + b.dx * pizzaR, center.dy + b.dy * pizzaR);
      canvas.drawOval(Rect.fromCenter(center: pos, width: bw, height: bh), _basilPaint);
    }

    // 9. Horizontal diameter measurement line right through center
    canvas.drawLine(Offset(center.dx - pizzaR, center.dy), Offset(center.dx + pizzaR, center.dy), _diamLine);
    canvas.drawLine(Offset(center.dx - pizzaR, center.dy - 7), Offset(center.dx - pizzaR, center.dy + 7), _diamLine);
    canvas.drawLine(Offset(center.dx + pizzaR, center.dy - 7), Offset(center.dx + pizzaR, center.dy + 7), _diamLine);
  }

  @override
  bool shouldRepaint(covariant _GiantPizzaPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}
