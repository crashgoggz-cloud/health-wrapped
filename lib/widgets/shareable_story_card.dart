import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/wrapped_analytics.dart';
import '../theme/wrapped_palettes.dart';
import 'giant_pizza_widget.dart';
import 'hotdog_row_widget.dart';
import 'weight_trend_widget.dart';

/// Fixed 9:16 (360 x 640 logical px) Instagram Story Card widget.
/// When captured with `RenderRepaintBoundary.toImage(pixelRatio: 3.0)`,
/// it outputs a razor-sharp 1080 x 1920 PNG (or 1080 x 1920 MP4 frames when
/// driving [animProgress] from `0.0` to `1.0`).
class ShareableStoryCard extends StatelessWidget {
  const ShareableStoryCard({
    super.key,
    required this.report,
    required this.slideId,
    required this.palette,
    required this.useMiles,
    this.animProgress = 1.0,
    this.options = const WrappedMetricsOptions(),
  });

  final WrappedReport report;
  final String slideId;
  final WrappedPalette palette;
  final bool useMiles;

  /// Deterministic timeline progress in `0.0..1.0`. Defaults to `1.0` (final resting frame).
  final double animProgress;
  final WrappedMetricsOptions options;

  bool get _isAnimated => animProgress < 0.999;

  /// Evaluates a sub-interval `[start, end]` of [animProgress] with [curve].
  double _interval(double start, double end, [Curve curve = Curves.easeOutCubic]) {
    if (!_isAnimated) return 1.0;
    final t = ((animProgress - start) / (end - start)).clamp(0.0, 1.0);
    return curve.transform(t);
  }

  /// Wraps a bento block in a crisp staggered slide-up + fade-in entrance.
  Widget _stagger(double start, double end, Widget child, {double offsetY = 18}) {
    if (!_isAnimated) return child;
    final t = _interval(start, end, Curves.easeOutCubic);
    return Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, (1.0 - t) * offsetY),
        child: child,
      ),
    );
  }

  String _fmtDist(double km, double miles) =>
      useMiles ? '${formatInt(miles)} mi' : '${formatInt(km)} km';

  String _fmtDistDec(double km, double miles) =>
      useMiles ? '${miles.toStringAsFixed(1)} mi' : '${km.toStringAsFixed(1)} km';

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: SizedBox(
        width: 360,
        height: 640,
        child: ClipRRect(
          borderRadius: BorderRadius.zero,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Base rich gradient
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: palette.bgColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
              // Ambient glow orbs (gently drift when animating)
              Positioned(
                top: -90 + (_isAnimated ? math.sin(animProgress * math.pi * 2) * 14 : 0),
                left: -80 + (_isAnimated ? math.cos(animProgress * math.pi * 2) * 10 : 0),
                child: _GlowOrb(size: 260, color: palette.orb1),
              ),
              Positioned(
                top: 210 + (_isAnimated ? math.cos(animProgress * math.pi * 2) * 16 : 0),
                right: -110 + (_isAnimated ? math.sin(animProgress * math.pi * 2) * 12 : 0),
                child: _GlowOrb(size: 290, color: palette.orb2),
              ),
              Positioned(
                bottom: -100 + (_isAnimated ? math.sin(animProgress * math.pi * 2 + 1.2) * 14 : 0),
                left: -60 + (_isAnimated ? math.cos(animProgress * math.pi * 2 + 1.2) * 10 : 0),
                child: _GlowOrb(size: 260, color: palette.orb3),
              ),
              // Decorative subtle rings
              Positioned(
                top: -50,
                right: -70,
                child: Container(
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withAlpha(15), width: 1.2),
                  ),
                ),
              ),
              // Card Content
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 28, 26, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 14),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          return FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.center,
                            child: SizedBox(
                              width: constraints.maxWidth,
                              child: _buildBody(),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildFooter(),
                  ],
                ),
              ),
              // Subtle diagonal glossy shimmer sweep during the finale of animated cards
              if (_isAnimated && animProgress > 0.72 && animProgress < 0.99)
                IgnorePointer(
                  child: _CardShimmerSweep(
                    progress: ((animProgress - 0.72) / 0.27).clamp(0.0, 1.0),
                    tint: palette.accent,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'HEALTH WRAPPED',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.8,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              report.labelYear,
              maxLines: 1,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(height: 1, color: Colors.white.withAlpha(41)),
      ],
    );
  }

  Widget _buildFooter() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: palette.accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'HEALTH WRAPPED',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '${report.labelYear} · #HealthWrapped',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: palette.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    switch (slideId) {
      case 'steps':
        return _stagger(0.0, 0.28, _buildStepsBody());
      case 'hotdogs':
        return _buildHotdogsBody();
      case 'pizza-orbit':
        return _stagger(0.0, 0.28, _buildPizzaOrbitBody());
      case 'peak-day':
        return _stagger(0.0, 0.28, _buildPeakDayBody());
      case 'top-exercises':
        return _stagger(0.0, 0.28, _buildTopExercisesBody());
      case 'rhythm':
        return _stagger(0.0, 0.28, _buildRhythmBody());
      case 'vitals':
        return _stagger(0.0, 0.28, _buildVitalsBody());
      case 'weight':
        return _buildWeightBody();
      case 'extras':
        return _stagger(0.0, 0.28, _buildExtrasBody());
      case 'archetype':
        return _stagger(0.0, 0.28, _buildArchetypeBody());
      case 'summary':
      case 'intro':
      default:
        return _buildSummaryBody();
    }
  }

  Widget _glassCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.cardBorder, width: 1),
      ),
      child: child,
    );
  }

  Widget _buildSummaryBody() {
    final top5 = report.topExercises.take(5).toList();
    final maxMin = top5.isNotEmpty
        ? top5.map((e) => e.totalMin).reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity)
        : 1.0;

    final stepsShown = (report.totalSteps * _interval(0.06, 0.56)).round();
    final peakShown = report.peakStepDay != null
        ? (report.peakStepDay!.steps * _interval(0.20, 0.56)).round()
        : 0;
    final streakShown = (report.streak.length * _interval(0.24, 0.56)).round();
    final hotdogsShown = (report.avgDailyHotdogs * _interval(0.32, 0.68)).round();
    final miniDogsProgress = _interval(0.34, 0.72, Curves.linear);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stagger(
          0.0,
          0.18,
          Text(
            'My Year in Motion',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              height: 1.1,
            ),
          ),
          offsetY: 12,
        ),
        const SizedBox(height: 10),
        _stagger(
          0.04,
          0.24,
          _glassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL STEPS',
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatInt(stepsShown),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.2,
                      height: 1.05,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_fmtDist(report.totalKm, report.totalMiles)}  ·  ${formatInt(report.avgDailySteps)}/day avg',
                  style: TextStyle(color: palette.textMuted, fontSize: 11.5, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _stagger(
          0.16,
          0.36,
          Row(
            children: [
              Expanded(
                child: _glassCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'BEST DAY',
                        style: TextStyle(
                          color: palette.accent2,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          report.peakStepDay != null ? formatInt(peakShown) : '—',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Text(
                        report.peakStepDay?.shortDate ?? 'steps',
                        style: TextStyle(color: palette.textMuted, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _glassCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LONGEST STREAK',
                        style: TextStyle(
                          color: palette.accent,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$streakShown days',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      Text(
                        'Peak: ${report.peakMonth.shortLabel}',
                        style: TextStyle(color: palette.textMuted, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (report.avgDailyHotdogs > 0) ...[
          const SizedBox(height: 9),
          _stagger(
            0.28,
            0.48,
            _glassCard(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const HotdogVector(width: 18, height: 10),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'HOTDOG INDEX',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.accent,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${formatInt(hotdogsShown)} / day',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(5, (idx) {
                          final filled = idx < (report.avgDailyHotdogs / 10000).ceil().clamp(1, 5);
                          final dogStart = idx * 0.14;
                          final dogRaw = ((miniDogsProgress - dogStart) / 0.44).clamp(0.0, 1.0);
                          final dogScale = dogRaw >= 1.0
                              ? 1.0
                              : (0.35 + 0.65 * Curves.easeOutBack.transform(dogRaw)).clamp(0.0, 1.25);
                          return Padding(
                            padding: const EdgeInsets.only(left: 2),
                            child: Opacity(
                              opacity: dogRaw,
                              child: Transform.scale(
                                scale: dogScale,
                                child: HotdogVector(width: 16, height: 9.5, filled: filled),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${report.totalYearHotdogs >= 1000000 ? '${(report.totalYearHotdogs / 1000000).toStringAsFixed(1)}M' : formatInt(report.totalYearHotdogs)} all year',
                        style: TextStyle(color: palette.textMuted, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 9),
        _stagger(
          0.40,
          0.60,
          _glassCard(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOP EXERCISES',
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 8),
                if (top5.isEmpty)
                  Text(
                    '${report.totalActiveHours} active hours logged',
                    style: TextStyle(color: palette.textMuted, fontSize: 12),
                  )
                else
                  ...List.generate(top5.length, (i) {
                    final ex = top5[i];
                    final targetPct = (ex.totalMin / maxMin).clamp(0.14, 1.0);
                    final barT = _interval(0.46 + i * 0.045, 0.72 + i * 0.04);
                    return Padding(
                      padding: EdgeInsets.only(bottom: i == top5.length - 1 ? 0 : 7),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 18,
                                child: Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    color: palette.accent,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  '${ex.emoji} ${ex.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                '${ex.count}× · ${ex.totalHours.toStringAsFixed(1)}h',
                                style: TextStyle(color: palette.textMuted, fontSize: 10.5),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Padding(
                            padding: const EdgeInsets.only(left: 18),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: targetPct * barT,
                                minHeight: 4,
                                backgroundColor: Colors.white.withAlpha(31),
                                valueColor: AlwaysStoppedAnimation(ex.color),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _stagger(
          0.56,
          0.76,
          _glassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FITNESS AURA',
                        style: TextStyle(
                          color: palette.accent2,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        report.archetype.title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: palette.accent.withAlpha(46),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: palette.accent.withAlpha(128)),
                  ),
                  child: Text(
                    '${report.workoutCount} WORKOUTS',
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepsBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'STEP EMPIRE',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'In ${report.labelYear}, I took',
          style: TextStyle(color: palette.textPrimary, fontSize: 19, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatInt(report.totalSteps),
            style: TextStyle(
              color: palette.accent,
              fontSize: 48,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.5,
              height: 1.0,
            ),
          ),
        ),
        Text(
          'STEPS',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w900,
            letterSpacing: 3.0,
          ),
        ),
        const SizedBox(height: 22),
        _glassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TOTAL DISTANCE',
                style: TextStyle(
                  color: palette.accent2,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _fmtDist(report.totalKm, report.totalMiles),
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${report.distanceComparison.headline} — ${report.distanceComparison.sub}',
                style: TextStyle(color: palette.textMuted, fontSize: 12.5, height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _glassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatInt(report.avgDailySteps),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text('Avg Steps / Day', style: TextStyle(color: palette.textMuted, fontSize: 11)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _glassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatInt(report.days10k),
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text('10k+ Step Days', style: TextStyle(color: palette.textMuted, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHotdogsBody() {
    final totalDogsLabel = report.totalYearHotdogs >= 1000000
        ? '${(report.totalYearHotdogs / 1000000).toStringAsFixed(1)}M'
        : formatInt(report.totalYearHotdogs);
    final counterShown = (report.avgDailyHotdogs * _interval(0.08, 0.56)).round();
    final meterProgress = _interval(0.20, 0.78, Curves.linear);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stagger(
          0.0,
          0.20,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const HotdogVector(width: 22, height: 13),
                  const SizedBox(width: 7),
                  Text(
                    'THE HOTDOG INDEX',
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'My average day, laid end-to-end in hotdogs.',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
            ],
          ),
          offsetY: 14,
        ),
        const SizedBox(height: 12),
        _stagger(
          0.06,
          0.28,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatInt(counterShown),
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: 52,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.6,
                    height: 1.0,
                  ),
                ),
              ),
              Text(
                'HOTDOGS PER DAY',
                style: TextStyle(
                  color: palette.accent2,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${formatInt(report.avgDailySteps)} avg steps/day · 15 cm standard frankfurter',
                style: TextStyle(color: palette.textMuted, fontSize: 11),
              ),
            ],
          ),
          offsetY: 16,
        ),
        const SizedBox(height: 18),
        _stagger(
          0.16,
          0.36,
          _glassCard(
            padding: const EdgeInsets.all(14),
            child: HotdogRowMeter(
              avgDailyHotdogs: report.avgDailyHotdogs,
              accentColor: palette.accent,
              mutedColor: palette.textMuted,
              compact: true,
              progress: meterProgress,
            ),
          ),
        ),
        const SizedBox(height: 14),
        _stagger(
          0.48,
          0.74,
          Row(
            children: [
              Expanded(
                child: _glassCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        totalDogsLabel,
                        style: TextStyle(
                          color: palette.accent,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text('Hotdogs All Year', style: TextStyle(color: palette.textMuted, fontSize: 10.5)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _glassCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fmtDistDec(report.avgDailyKm, report.avgDailyMiles),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text('Daily Sausage Line', style: TextStyle(color: palette.textMuted, fontSize: 10.5)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPizzaOrbitBody() {
    final p = report.pizzaOrbit;
    final diamStr = useMiles
        ? '${p.diameterMiles >= 100 ? formatInt(p.diameterMiles) : p.diameterMiles.toStringAsFixed(1)} mi'
        : '${p.diameterKm >= 100 ? formatInt(p.diameterKm) : p.diameterKm.toStringAsFixed(1)} km';
    final circStr = _fmtDist(report.totalKm, report.totalMiles);
    final wideLabel = p.standardPizzasWide >= 1000000
        ? '${(p.standardPizzasWide / 1000000).toStringAsFixed(1)}M'
        : formatInt(p.standardPizzasWide);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PIZZA CIRCUMFERENCE',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'I walked around a pizza $diamStr wide.',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 21,
            fontWeight: FontWeight.w900,
            height: 1.18,
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: GiantPizzaOrbit(
            diameterLabel: diamStr,
            circumferenceLabel: circStr,
            accentColor: palette.accent,
            size: 170,
            compact: true,
          ),
        ),
        const SizedBox(height: 14),
        _glassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'REAL-WORLD SCALE',
                style: TextStyle(
                  color: palette.accent2,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                p.scaleHeadline,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                p.scaleDetail,
                style: TextStyle(color: palette.textMuted, fontSize: 11.5, height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _glassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '12" PIZZAS ACROSS',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '$wideLabel pies wide',
                style: TextStyle(
                  color: palette.accent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPeakDayBody() {
    final p = report.peakStepDay;
    if (p == null) return _buildSummaryBody();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'RECORD BREAKER',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'My biggest step day of ${report.labelYear}',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 21,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: palette.accent,
            borderRadius: BorderRadius.circular(30),
          ),
          alignment: Alignment.center,
          child: Text(
            p.niceDate,
            style: const TextStyle(
              color: Color(0xFF0B061F),
              fontSize: 14.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 22),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatInt(p.steps),
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 54,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.8,
              height: 1.0,
            ),
          ),
        ),
        Text(
          'STEPS IN ONE DAY',
          style: TextStyle(
            color: palette.accent2,
            fontSize: 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.2,
          ),
        ),
        const SizedBox(height: 18),
        _glassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Text(
            '🔥  ${p.multiplier}× my average daily steps',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _glassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fmtDistDec(p.km, p.miles),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text('Distance Covered', style: TextStyle(color: palette.textMuted, fontSize: 11)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _glassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.calories > 0 ? formatInt(p.calories) : '—',
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text('Calories Burned', style: TextStyle(color: palette.textMuted, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTopExercisesBody() {
    final top5 = report.topExercises.take(5).toList();
    if (top5.isEmpty) return _buildSummaryBody();
    final maxMin = top5.map((e) => e.totalMin).reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'TOP EXERCISES',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${formatInt(report.workoutCount)} Workouts',
          style: TextStyle(color: palette.textPrimary, fontSize: 27, fontWeight: FontWeight.w900),
        ),
        Text(
          '${report.totalWorkoutHours} hours trained in ${report.labelYear}',
          style: TextStyle(color: palette.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 16),
        ...List.generate(top5.length, (i) {
          final ex = top5[i];
          final pct = (ex.totalMin / maxMin).clamp(0.14, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _glassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: palette.accent,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${ex.emoji} ${ex.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              '${ex.count}× · ${ex.totalHours.toStringAsFixed(1)}h',
                              style: TextStyle(color: palette.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 6,
                            backgroundColor: Colors.white.withAlpha(31),
                            valueColor: AlwaysStoppedAnimation(ex.color),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        if (report.longestWorkout != null)
          _glassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(
              '🏆 Longest: ${report.longestWorkout!.name} · ${report.longestWorkout!.durationMin} min (${report.longestWorkout!.shortDate})',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRhythmBody() {
    final maxM = report.monthly
        .map((m) => m.steps)
        .fold<int>(1, (a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'CONSISTENCY & RHYTHM',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${report.peakMonth.fullLabel} was my unstoppable month.',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w900,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 18),
        _glassCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MONTHLY MOMENTUM',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 110,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: report.monthly.map((m) {
                    final frac = (m.steps / maxM).clamp(0.08, 1.0);
                    final isPeak = m.fullLabel == report.peakMonth.fullLabel;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: frac,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: isPeak
                                          ? palette.accent
                                          : Colors.white.withAlpha(71),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              m.shortLabel[0],
                              style: TextStyle(
                                color: isPeak ? palette.accent : palette.textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _glassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LONGEST STREAK',
                      style: TextStyle(color: palette.accent2, fontSize: 9, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${report.streak.length} days',
                      style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
                    ),
                    Text('Active days in a row', style: TextStyle(color: palette.textMuted, fontSize: 10.5)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _glassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STRONGEST DAY',
                      style: TextStyle(color: palette.accent, fontSize: 9, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        report.bestDow.fullLabel,
                        style: TextStyle(color: palette.textPrimary, fontSize: 21, fontWeight: FontWeight.w900),
                      ),
                    ),
                    Text(
                      '${formatInt(report.bestDow.avgSteps)} avg steps',
                      style: TextStyle(color: palette.textMuted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _glassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('WORKOUT SCHEDULE', style: TextStyle(color: palette.textMuted, fontSize: 10, fontWeight: FontWeight.w700)),
              Text(report.peakTimeSlot, style: TextStyle(color: palette.accent, fontSize: 13.5, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVitalsBody() {
    final tiles = <({String icon, String label, String value, String sub})>[];
    if (report.totalCalories > 0) {
      tiles.add((
        icon: '🔥',
        label: 'CALORIES BURNED',
        value: '${formatInt(report.totalCalories)} kcal',
        sub: 'Roughly ${formatInt(report.pizzaSlices)} slices of pizza powered through',
      ));
    }
    if (report.avgRestingHr != null) {
      tiles.add((
        icon: '❤️',
        label: 'AVG RESTING HEART RATE',
        value: '${report.avgRestingHr} bpm',
        sub: 'Cardiovascular baseline across ${report.labelYear}',
      ));
    } else if (report.totalHeartPoints > 0) {
      tiles.add((
        icon: '💚',
        label: 'HEART POINTS / AZM',
        value: '${formatInt(report.totalHeartPoints)} pts',
        sub: 'Earned through cardio & elevated heart rate effort',
      ));
    }
    if (report.sleep.avgHours != null) {
      tiles.add((
        icon: '🌙',
        label: 'AVERAGE SLEEP',
        value: '${report.sleep.avgHours} hrs / night',
        sub: '${formatInt(report.sleep.totalHours)} hrs across ${report.sleep.nightsTracked} nights',
      ));
    } else {
      tiles.add((
        icon: '⏱️',
        label: 'ACTIVE TIME',
        value: '${report.totalActiveHours} hrs',
        sub: '${formatInt(report.totalActiveMinutes)} total active minutes',
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'ENGINE ROOM',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Burn, heart & recovery.',
          style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 18),
        ...tiles.map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _glassCard(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t.icon}  ${t.label}',
                      style: TextStyle(
                        color: palette.accent2,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.value,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(t.sub, style: TextStyle(color: palette.textMuted, fontSize: 11.5)),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  String _fmtWeight(double kg, double lbs) =>
      useMiles ? '${lbs.toStringAsFixed(1)} lbs' : '${kg.toStringAsFixed(1)} kg';

  String _fmtWeightDelta(double deltaKg, double deltaLbs) {
    final v = useMiles ? deltaLbs : deltaKg;
    final unit = useMiles ? 'lbs' : 'kg';
    if (v.abs() < 0.05) return 'Steady (0.0 $unit)';
    final sign = v > 0 ? '+' : '';
    return '$sign${v.toStringAsFixed(1)} $unit';
  }

  String _fmtSigned(double v, String suffix) {
    if (v.abs() < 0.05) return '0.0$suffix';
    return '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}$suffix';
  }

  Widget _deltaRow(String start, String end, Color textColor, Color arrowColor, double fontSize) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(start, style: TextStyle(color: textColor, fontSize: fontSize, fontWeight: FontWeight.w900)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Icon(Icons.arrow_forward_rounded, color: arrowColor, size: fontSize * 0.85),
          ),
          Text(end, style: TextStyle(color: textColor, fontSize: fontSize, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _buildWeightBody() {
    final w = options.showWeight ? report.weight : null;
    final bf = options.showBodyFat ? report.extras.bodyFat : null;
    final bmi = options.showBmi ? report.extras.bmi : null;
    if (w == null && bf == null && bmi == null) return _buildSummaryBody();

    final chartProgress = _interval(0.18, 0.78, Curves.easeOutCubic);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stagger(
          0.0,
          0.20,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'BODY COMPOSITION',
                style: TextStyle(
                  color: palette.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2.0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Start to finish in ${report.labelYear}.',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 1.18,
                ),
              ),
            ],
          ),
          offsetY: 12,
        ),
        if (w != null) ...[
          const SizedBox(height: 14),
          _stagger(
            0.08,
            0.30,
            Row(
              children: [
                Expanded(
                  child: _glassCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('START · ${w.startDate.toUpperCase()}',
                            style: TextStyle(color: palette.accent2, fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _fmtWeight(w.startKg, w.startLbs),
                            style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _glassCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('END · ${w.endDate.toUpperCase()}',
                            style: TextStyle(color: palette.accent, fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _fmtWeight(w.endKg, w.endLbs),
                            style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _stagger(
            0.16,
            0.40,
            _glassCard(
              padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('NET CHANGE',
                          style: TextStyle(color: palette.textMuted, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: palette.accent.withAlpha(42),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: palette.accent.withAlpha(130)),
                        ),
                        child: Text(
                          _fmtWeightDelta(w.deltaKg, w.deltaLbs),
                          style: TextStyle(color: palette.accent, fontSize: 11, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  WeightTrendChart(
                    points: w.points,
                    accentColor: palette.accent,
                    secondaryColor: palette.accent2,
                    startLabel: '${w.startDate} · ${_fmtWeight(w.startKg, w.startLbs)}',
                    endLabel: '${w.endDate} · ${_fmtWeight(w.endKg, w.endLbs)}',
                    height: 92,
                    compact: true,
                    progress: chartProgress,
                  ),
                ],
              ),
            ),
          ),
        ],
        if (bf != null || bmi != null) ...[
          const SizedBox(height: 10),
          _stagger(
            0.42,
            0.68,
            Row(
              children: [
                if (bf != null)
                  Expanded(
                    child: _glassCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('BODY FAT %',
                              style: TextStyle(color: palette.accent, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                          const SizedBox(height: 4),
                          _deltaRow(
                            '${bf.start.toStringAsFixed(1)}%',
                            '${bf.end.toStringAsFixed(1)}%',
                            palette.textPrimary,
                            palette.accent,
                            17,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_fmtSigned(bf.delta, '%')} change',
                            style: TextStyle(color: palette.textMuted, fontSize: 10.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (bf != null && bmi != null) const SizedBox(width: 10),
                if (bmi != null)
                  Expanded(
                    child: _glassCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('BMI',
                              style: TextStyle(color: palette.accent2, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                          const SizedBox(height: 4),
                          _deltaRow(
                            bmi.start.toStringAsFixed(1),
                            bmi.end.toStringAsFixed(1),
                            palette.textPrimary,
                            palette.accent2,
                            17,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_fmtSigned(bmi.delta, '')} change',
                            style: TextStyle(color: palette.textMuted, fontSize: 10.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildExtrasBody() {
    final ex = report.extras;
    final tiles = <({IconData icon, String label, Widget valueWidget, String sub})>[];

    if (options.showVo2Max && ex.vo2Max != null) {
      final v = ex.vo2Max!;
      tiles.add((
        icon: Icons.air_rounded,
        label: 'VO2 MAX · CARDIO FITNESS',
        valueWidget: v.count >= 2
            ? _deltaRow(
                v.start.toStringAsFixed(1),
                v.end.toStringAsFixed(1),
                palette.textPrimary,
                palette.accent,
                23,
              )
            : Text(
                v.end.toStringAsFixed(1),
                style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
              ),
        sub: v.count >= 2
            ? '${_fmtSigned(v.delta, '')} mL/kg/min across ${v.count} readings'
            : 'mL/kg/min cardio fitness score',
      ));
    }
    if (options.showHrv && ex.avgHrvMs != null) {
      tiles.add((
        icon: Icons.monitor_heart_rounded,
        label: 'AVG HRV (RMSSD)',
        valueWidget: Text(
          '${ex.avgHrvMs} ms',
          style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
        ),
        sub: 'Heart rate variability recovery baseline',
      ));
    }
    if (options.showSpo2 && ex.avgSpo2 != null) {
      tiles.add((
        icon: Icons.bloodtype_rounded,
        label: 'BLOOD OXYGEN (SpO2)',
        valueWidget: Text(
          '${ex.avgSpo2!.toStringAsFixed(1)}%',
          style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
        ),
        sub: ex.minSpo2 != null ? 'Avg saturation · min ${ex.minSpo2!.toStringAsFixed(1)}%' : 'Average blood oxygen',
      ));
    }
    if (options.showFloors && ex.totalFloors > 0) {
      final burj = (ex.totalFloors / 163.0).toStringAsFixed(1);
      tiles.add((
        icon: Icons.stairs_rounded,
        label: 'FLOORS CLIMBED',
        valueWidget: Text(
          '${formatInt(ex.totalFloors)} floors',
          style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
        ),
        sub: 'Like climbing the Burj Khalifa $burj×',
      ));
    }
    if (options.showHydration && ex.totalWaterLiters > 0) {
      final valStr = useMiles
          ? '${formatInt(ex.totalWaterLiters * 0.264172)} gal'
          : '${formatInt(ex.totalWaterLiters)} L';
      final avgStr = useMiles
          ? '${(ex.avgDailyWaterLiters * 33.814).round()} fl oz/day'
          : '${ex.avgDailyWaterLiters.toStringAsFixed(1)} L/day avg';
      tiles.add((
        icon: Icons.water_drop_rounded,
        label: 'HYDRATION LOGGED',
        valueWidget: Text(
          valStr,
          style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
        ),
        sub: avgStr,
      ));
    }

    if (tiles.isEmpty) return _buildSummaryBody();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'BONUS METRICS',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Deep telemetry from ${report.labelYear}.',
          style: TextStyle(color: palette.textPrimary, fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 14),
        ...tiles.take(4).map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _glassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(t.icon, color: palette.accent2, size: 13),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            t.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.accent2,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    t.valueWidget,
                    const SizedBox(height: 2),
                    Text(t.sub, style: TextStyle(color: palette.textMuted, fontSize: 11)),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildArchetypeBody() {
    final a = report.archetype;
    final emoji = report.topExercises.isNotEmpty ? report.topExercises.first.emoji : '⚡';

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'MY FITNESS AURA',
          style: TextStyle(
            color: palette.accent,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.0,
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: 128,
          height: 128,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [a.gradient[0], a.gradient[1], a.gradient[2].withAlpha(26)],
            ),
            boxShadow: [
              BoxShadow(color: a.gradient[0].withAlpha(115), blurRadius: 34, spreadRadius: 6),
            ],
          ),
          alignment: Alignment.center,
          child: Text(emoji, style: const TextStyle(fontSize: 52)),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: palette.accent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            a.badge,
            style: const TextStyle(
              color: Color(0xFF0B061F),
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.6,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          a.title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          a.tagline,
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textMuted, fontSize: 13, height: 1.35),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            ...a.traits,
            report.peakTimeSlot,
          ].map((t) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: palette.cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: palette.cardBorder),
              ),
              child: Text(
                t,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withAlpha(0)],
        ),
      ),
    );
  }
}

/// Sleek diagonal gloss sweep rendered over animated story cards during the finale hold.
class _CardShimmerSweep extends StatelessWidget {
  const _CardShimmerSweep({required this.progress, required this.tint});
  final double progress;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final pos = -1.6 + progress * 3.2;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(pos - 0.65, -1.0),
          end: Alignment(pos + 0.65, 1.0),
          colors: [
            Colors.transparent,
            tint.withAlpha(24),
            Colors.white.withAlpha(46),
            tint.withAlpha(20),
            Colors.transparent,
          ],
          stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
        ),
      ),
    );
  }
}
