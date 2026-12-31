import 'package:flutter/material.dart';

/// Crisp, zero-font-dependency vector Hotdog illustration (bun + frankfurter + mustard squiggle)
/// so the Hotdog Row renders identically on every Android device and 1080x1920 PNG export.
class HotdogVector extends StatelessWidget {
  const HotdogVector({
    super.key,
    this.width = 28,
    this.height = 16,
    this.filled = true,
  });

  final double width;
  final double height;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(width, height),
        painter: _HotdogPainter(filled: filled),
      ),
    );
  }
}

class _HotdogPainter extends CustomPainter {
  const _HotdogPainter({required this.filled});
  final bool filled;

  static final Paint _bunFilled = Paint()..color = const Color(0xFFF4A24C);
  static final Paint _bunDim = Paint()..color = const Color(0x38F4A24C);
  static final Paint _sausageFilled = Paint()..color = const Color(0xFFE0483E);
  static final Paint _sausageDim = Paint()..color = const Color(0x38E0483E);
  static final Paint _frontBunFilled = Paint()..color = const Color(0xFFFFC470);
  static final Paint _frontBunDim = Paint()..color = const Color(0x38FFC470);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final mustardPaint = Paint()
      ..color = filled ? const Color(0xFFFFE047) : const Color(0x40FFE047)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (h * 0.13).clamp(1.2, 2.6)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Upper bun silhouette
    final upperBun = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.10, h * 0.10, w * 0.80, h * 0.48),
      Radius.circular(h * 0.28),
    );
    canvas.drawRRect(upperBun, filled ? _bunFilled : _bunDim);

    // Frankfurter body
    final sausage = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, h * 0.27, w, h * 0.44),
      Radius.circular(h * 0.22),
    );
    canvas.drawRRect(sausage, filled ? _sausageFilled : _sausageDim);

    // Lower front bun lip
    final lowerBun = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.10, h * 0.56, w * 0.80, h * 0.34),
      Radius.circular(h * 0.22),
    );
    canvas.drawRRect(lowerBun, filled ? _frontBunFilled : _frontBunDim);

    // Wavy mustard squiggle across the frankfurter
    final path = Path();
    final startX = w * 0.14;
    final endX = w * 0.86;
    final midY = h * 0.47;
    final amp = h * 0.11;
    const waves = 4;
    final segW = (endX - startX) / waves;

    path.moveTo(startX, midY);
    for (var i = 0; i < waves; i++) {
      final x1 = startX + segW * (i + 0.5);
      final x2 = startX + segW * (i + 1.0);
      final yPeak = i.isEven ? midY - amp : midY + amp;
      path.quadraticBezierTo(x1, yPeak, x2, midY);
    }
    canvas.drawPath(path, mustardPaint);
  }

  @override
  bool shouldRepaint(covariant _HotdogPainter oldDelegate) => oldDelegate.filled != filled;
}

/// Visualizes daily average hotdogs laid end-to-end as a glowing stadium row of hotdogs.
/// Pass [progress] in `0.0..1.0` to animate hotdogs popping in sequentially down the row.
class HotdogRowMeter extends StatelessWidget {
  const HotdogRowMeter({
    super.key,
    required this.avgDailyHotdogs,
    required this.accentColor,
    required this.mutedColor,
    this.compact = false,
    this.progress = 1.0,
  });

  final int avgDailyHotdogs;
  final Color accentColor;
  final Color mutedColor;
  final bool compact;
  final double progress;

  @override
  Widget build(BuildContext context) {
    // 10 hotdog slots in a row; each hotdog represents 5,000 daily hotdogs (= ~1,000 steps)
    // Scale dynamically if user's daily average exceeds 50k hotdogs so the visual always feels vivid!
    const totalSlots = 10;
    final perDog = avgDailyHotdogs > 55000 ? 10000 : 5000;
    final exactFilled = (avgDailyHotdogs / perDog).clamp(0.5, totalSlots.toDouble());
    final fullDogs = exactFilled.floor().clamp(1, totalSlots);
    final overflow = avgDailyHotdogs > totalSlots * perDog;

    final dogW = compact ? 24.0 : 28.0;
    final dogH = compact ? 14.0 : 17.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'HOTDOGS LAID END-TO-END',
              style: TextStyle(
                color: accentColor,
                fontSize: compact ? 9.0 : 10.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.4,
              ),
            ),
            if (overflow)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor.withAlpha(46),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accentColor.withAlpha(140)),
                ),
                child: Text(
                  'OFF THE CHARTS',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: compact ? 8 : 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: compact ? 10 : 14),

        // Glowing end-to-end hotdog parade row
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: compact ? 10 : 14,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(72),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accentColor.withAlpha(64)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(totalSlots, (idx) {
                final isFilled = idx < fullDogs;
                // Staggered spring wave across all 10 slots when progress < 1.0
                final slotStart = idx * 0.068;
                final slotEnd = (slotStart + 0.32).clamp(0.01, 1.0);
                final rawT = ((progress - slotStart) / (slotEnd - slotStart)).clamp(0.0, 1.0);
                final curvedT = rawT >= 1.0 ? 1.0 : Curves.easeOutBack.transform(rawT);
                final opacity = rawT.clamp(0.0, 1.0);
                final dy = (1.0 - curvedT) * (compact ? 7.0 : 9.0);
                final scale = rawT >= 1.0 ? 1.0 : (0.35 + 0.65 * curvedT).clamp(0.0, 1.25);

                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 1.5 : 2.0),
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: Offset(0, dy),
                      child: Transform.scale(
                        scale: scale,
                        child: HotdogVector(
                          width: dogW,
                          height: dogH,
                          filled: isFilled,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        SizedBox(height: compact ? 7 : 10),

        // Ruler scale underneath
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '0',
              style: TextStyle(color: mutedColor, fontSize: compact ? 9 : 10.5, fontWeight: FontWeight.w700),
            ),
            Text(
              '1 icon = ${(perDog ~/ 1000)}k hotdogs',
              style: TextStyle(color: mutedColor, fontSize: compact ? 9 : 10.5, fontWeight: FontWeight.w600),
            ),
            Text(
              '${(totalSlots * perDog ~/ 1000)}k+',
              style: TextStyle(color: accentColor, fontSize: compact ? 9 : 10.5, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ],
    );
  }
}
