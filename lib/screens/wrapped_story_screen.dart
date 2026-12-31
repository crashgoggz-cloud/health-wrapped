import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/health_dataset.dart';
import '../services/wrapped_analytics.dart';
import '../theme/wrapped_palettes.dart';
import '../widgets/giant_pizza_widget.dart';
import '../widgets/hotdog_row_widget.dart';
import '../widgets/instagram_share_sheet.dart';
import '../widgets/weight_trend_widget.dart';

class _StorySlideDef {
  const _StorySlideDef({required this.id, required this.label});
  final String id;
  final String label;
}

class WrappedStoryScreen extends StatefulWidget {
  const WrappedStoryScreen({
    super.key,
    required this.dataset,
    this.isDemo = false,
  });

  final HealthDataset dataset;
  final bool isDemo;

  @override
  State<WrappedStoryScreen> createState() => _WrappedStoryScreenState();
}

class _WrappedStoryScreenState extends State<WrappedStoryScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _slideDuration = Duration(seconds: 8);

  late List<YearOption> _years;
  late String _selectedYear;
  final Map<String, WrappedReport> _reportCache = {};
  late WrappedReport _report;
  late List<_StorySlideDef> _slides;

  bool _useMiles = false;
  WrappedMetricsOptions _options = const WrappedMetricsOptions();
  int _currentIndex = 0;
  bool _isPaused = false;

  late AnimationController _progressController;

  @override
  void initState() {
    super.initState();
    _years = getAvailableYears(widget.dataset);
    _selectedYear = pickDefaultYear(widget.dataset, _years);
    _rebuildReport();

    _progressController = AnimationController(vsync: this, duration: _slideDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _nextSlide(auto: true);
        }
      });
    _startProgress();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  void _rebuildReport() {
    _report = _reportCache.putIfAbsent(
      _selectedYear,
      () => buildWrappedReport(widget.dataset, selectedYear: _selectedYear),
    );
    _slides = [
      const _StorySlideDef(id: 'intro', label: 'Intro'),
      if (_report.totalSteps > 0) const _StorySlideDef(id: 'steps', label: 'Steps'),
      if (_report.totalKm > 0) const _StorySlideDef(id: 'pizza-orbit', label: 'Pizza Orbit'),
      if (_report.avgDailyHotdogs > 0) const _StorySlideDef(id: 'hotdogs', label: 'Hotdogs'),
      if (_report.peakStepDay != null) const _StorySlideDef(id: 'peak-day', label: 'Peak Day'),
      if (_report.topExercises.isNotEmpty)
        const _StorySlideDef(id: 'top-exercises', label: 'Top Exercises'),
      const _StorySlideDef(id: 'rhythm', label: 'Rhythm'),
      if (_report.hasVitals) const _StorySlideDef(id: 'vitals', label: 'Vitals'),
      if (_options.hasVisibleBodyStats(_report))
        const _StorySlideDef(id: 'weight', label: 'Body Stats'),
      if (_options.hasVisibleBonusStats(_report))
        const _StorySlideDef(id: 'extras', label: 'Bonus Metrics'),
      const _StorySlideDef(id: 'archetype', label: 'Aura'),
      const _StorySlideDef(id: 'summary', label: 'Summary'),
    ];
    if (_currentIndex >= _slides.length) {
      _currentIndex = _slides.length - 1;
    }
  }

  void _startProgress() {
    _progressController.reset();
    if (!_isPaused) {
      _progressController.forward();
    }
  }

  void _nextSlide({bool auto = false}) {
    if (_currentIndex < _slides.length - 1) {
      setState(() => _currentIndex++);
      _startProgress();
    } else if (!auto) {
      // Loop back to start on manual tap at end
      setState(() => _currentIndex = 0);
      _startProgress();
    }
  }

  void _prevSlide() {
    if (_currentIndex > 0) {
      setState(() => _currentIndex--);
      _startProgress();
    } else {
      _startProgress();
    }
  }

  void _togglePause() {
    setState(() {
      _isPaused = !_isPaused;
      if (_isPaused) {
        _progressController.stop();
      } else {
        _progressController.forward();
      }
    });
  }

  Future<void> _openShareSheet({String? forceSlideId}) async {
    final wasPaused = _isPaused;
    _progressController.stop();
    HapticFeedback.lightImpact();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => InstagramShareSheet(
        report: _report,
        initialSlideId: forceSlideId ?? _slides[_currentIndex].id,
        useMiles: _useMiles,
        options: _options,
      ),
    );

    if (mounted && !wasPaused) {
      _progressController.forward();
    }
  }

  Future<void> _openOptionsSheet() async {
    final wasPaused = _isPaused;
    _progressController.stop();
    HapticFeedback.selectionClick();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MetricsOptionsSheet(
        report: _report,
        useMiles: _useMiles,
        initialOptions: _options,
        onChanged: (next) {
          setState(() {
            final currentId = _slides[_currentIndex].id;
            _options = next;
            _rebuildReport();
            final keptIdx = _slides.indexWhere((s) => s.id == currentId);
            if (keptIdx != -1) _currentIndex = keptIdx;
          });
        },
      ),
    );

    if (mounted && !wasPaused) {
      _progressController.forward();
    }
  }

  String _fmtWeight(double kg, double lbs) =>
      _useMiles ? '${lbs.toStringAsFixed(1)} lbs' : '${kg.toStringAsFixed(1)} kg';

  String _fmtWeightDelta(double deltaKg, double deltaLbs) {
    final v = _useMiles ? deltaLbs : deltaKg;
    final unit = _useMiles ? 'lbs' : 'kg';
    if (v.abs() < 0.05) return 'Steady (0.0 $unit)';
    final sign = v > 0 ? '+' : '';
    return '$sign${v.toStringAsFixed(1)} $unit';
  }

  String _fmtSigned(double v, String suffix) {
    if (v.abs() < 0.05) return '0.0$suffix';
    return '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}$suffix';
  }

  String _fmtDist(double km, double miles) =>
      _useMiles ? '${formatInt(miles)} mi' : '${formatInt(km)} km';

  String _fmtDistDec(double km, double miles) =>
      _useMiles ? '${miles.toStringAsFixed(1)} mi' : '${km.toStringAsFixed(1)} km';

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_currentIndex];
    final palette = paletteForSlide(slide.id);

    return Scaffold(
      backgroundColor: const Color(0xFF090910),
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: palette.bgColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Ambient kinetic background orbs
            Positioned(
              top: -80,
              left: -80,
              child: RepaintBoundary(child: _AmbientOrb(size: 320, color: palette.orb1)),
            ),
            Positioned(
              bottom: -100,
              right: -90,
              child: RepaintBoundary(child: _AmbientOrb(size: 340, color: palette.orb2)),
            ),

            // Tap & swipe navigation layer
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPressStart: (_) => _progressController.stop(),
              onLongPressEnd: (_) {
                if (!_isPaused) _progressController.forward();
              },
              onTapUp: (details) {
                final width = MediaQuery.of(context).size.width;
                if (details.globalPosition.dx < width * 0.34) {
                  _prevSlide();
                } else {
                  _nextSlide();
                }
              },
              onHorizontalDragEnd: (details) {
                final vx = details.primaryVelocity ?? 0;
                if (vx < -250) {
                  _nextSlide();
                } else if (vx > 250) {
                  _prevSlide();
                }
              },
              child: SafeArea(
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    _buildProgressBars(),
                    const SizedBox(height: 12),
                    _buildTopBar(palette),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 340),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, anim) {
                          return FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.04),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          );
                        },
                        child: KeyedSubtree(
                          key: ValueKey('${_selectedYear}_${slide.id}_$_useMiles'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: _buildSlideContent(slide.id, palette),
                          ),
                        ),
                      ),
                    ),
                    _buildBottomBar(palette, slide.id),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBars() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: List.generate(_slides.length, (i) {
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 3.5,
                  child: i < _currentIndex
                      ? Container(color: Colors.white)
                      : i > _currentIndex
                          ? Container(color: Colors.white24)
                          : RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _progressController,
                                builder: (_, __) => LinearProgressIndicator(
                                  value: _progressController.value,
                                  backgroundColor: Colors.white24,
                                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                                ),
                              ),
                            ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildTopBar(WrappedPalette palette) {
    final yearOptions = [
      ..._years.map((y) => y.year),
      if (_years.length > 1) 'all',
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // Sleek compact Year picker pill
          PopupMenuButton<String>(
            initialValue: _selectedYear,
            color: const Color(0xFF141524),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Colors.white12),
            ),
            onSelected: (val) {
              if (val == _selectedYear) return;
              setState(() {
                _selectedYear = val;
                _currentIndex = 0;
                _rebuildReport();
              });
              _startProgress();
            },
            itemBuilder: (_) => yearOptions
                .map((y) => PopupMenuItem<String>(
                      value: y,
                      child: Text(
                        y == 'all' ? 'All-Time' : y,
                        style: TextStyle(
                          color: y == _selectedYear ? palette.accent : Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ))
                .toList(),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _selectedYear == 'all' ? 'All-Time' : _selectedYear,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 17),
                ],
              ),
            ),
          ),
          if (widget.isDemo) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: palette.accent.withAlpha(51),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.accent.withAlpha(140)),
              ),
              child: Text(
                'DEMO',
                style: TextStyle(
                  color: palette.accent,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
            ),
          ],
          const Spacer(),
          if (_report.hasAnyOptionalMetrics) ...[
            GestureDetector(
              onTap: _openOptionsSheet,
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune_rounded, color: Colors.white, size: 15),
                    SizedBox(width: 5),
                    Text(
                      'Stats',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          // km / mi unit toggle
          GestureDetector(
            onTap: () => setState(() => _useMiles = !_useMiles),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white24),
              ),
              alignment: Alignment.center,
              child: Text(
                _useMiles ? 'MI' : 'KM',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Close / pick new file
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.black38,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24),
              ),
              child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(WrappedPalette palette, String slideId) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(
        children: [
          GestureDetector(
            onTap: _togglePause,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(31),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24),
              ),
              child: Icon(
                _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: () => _openShareSheet(
                forceSlideId: slideId == 'intro' ? 'summary' : slideId,
              ),
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  gradient: kInstagramGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFDD2A7B).withAlpha(90),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.ios_share_rounded, color: Colors.white, size: 19),
                    SizedBox(width: 8),
                    Text(
                      'Share to Instagram',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassCard(WrappedPalette palette, {required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.cardBorder),
      ),
      child: child,
    );
  }

  Widget _buildSlideContent(String id, WrappedPalette palette) {
    switch (id) {
      case 'intro':
        return _slideIntro(palette);
      case 'steps':
        return _slideSteps(palette);
      case 'hotdogs':
        return _slideHotdogs(palette);
      case 'pizza-orbit':
        return _slidePizzaOrbit(palette);
      case 'peak-day':
        return _slidePeakDay(palette);
      case 'top-exercises':
        return _slideTopExercises(palette);
      case 'rhythm':
        return _slideRhythm(palette);
      case 'vitals':
        return _slideVitals(palette);
      case 'weight':
        return _slideWeight(palette);
      case 'extras':
        return _slideExtras(palette);
      case 'archetype':
        return _slideArchetype(palette);
      case 'summary':
      default:
        return _slideSummary(palette);
    }
  }

  Widget _slideIntro(WrappedPalette palette) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'HEALTH WRAPPED',
          style: TextStyle(
            color: palette.accent,
            fontSize: 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 3.0,
          ),
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _report.labelYear,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 82,
              fontWeight: FontWeight.w900,
              letterSpacing: -3.0,
              height: 0.96,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Every step told a story.',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'We crunched ${formatInt(_report.daysTracked)} days of movement'
          '${_report.workoutCount > 0 ? ' and ${formatInt(_report.workoutCount)} workouts' : ''}'
          ' right on your device.',
          style: TextStyle(color: palette.textMuted, fontSize: 16, height: 1.45),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ..._report.sources.map((s) => _pill(s, palette.accent, filled: true)),
            _pill('100% On-Device', Colors.white70, filled: false),
          ],
        ),
        const SizedBox(height: 36),
        Row(
          children: [
            Icon(Icons.touch_app_rounded, color: palette.textMuted, size: 16),
            const SizedBox(width: 6),
            Text(
              'Tap right to continue · Hold to pause',
              style: TextStyle(color: palette.textMuted, fontSize: 12.5),
            ),
          ],
        ),
      ],
    );
  }

  Widget _slideSteps(WrappedPalette palette) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'STEP EMPIRE',
          style: TextStyle(
            color: palette.accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'In ${_report.labelYear}, you took',
          style: TextStyle(color: palette.textPrimary, fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        TweenAnimationBuilder<int>(
          tween: IntTween(begin: 0, end: _report.totalSteps),
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeOutCubic,
          builder: (_, val, __) => FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatInt(val),
              style: TextStyle(
                color: palette.accent,
                fontSize: 60,
                fontWeight: FontWeight.w900,
                letterSpacing: -2.0,
                height: 1.0,
              ),
            ),
          ),
        ),
        Text(
          'STEPS',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 3.5,
          ),
        ),
        const SizedBox(height: 24),
        _glassCard(
          palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TOTAL DISTANCE COVERED',
                style: TextStyle(
                  color: palette.accent2,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _fmtDist(_report.totalKm, _report.totalMiles),
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_report.distanceComparison.headline} — ${_report.distanceComparison.sub}',
                style: TextStyle(color: palette.textMuted, fontSize: 14, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _glassCard(
                palette,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatInt(_report.avgDailySteps),
                      style: TextStyle(color: palette.textPrimary, fontSize: 26, fontWeight: FontWeight.w900),
                    ),
                    Text('Avg Steps / Day', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _glassCard(
                palette,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatInt(_report.days10k),
                      style: TextStyle(color: palette.accent, fontSize: 26, fontWeight: FontWeight.w900),
                    ),
                    Text('10k+ Step Days', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _slideHotdogs(WrappedPalette palette) {
    final totalDogsLabel = _report.totalYearHotdogs >= 1000000
        ? '${(_report.totalYearHotdogs / 1000000).toStringAsFixed(1)}M'
        : formatInt(_report.totalYearHotdogs);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const HotdogVector(width: 26, height: 15),
            const SizedBox(width: 8),
            Text(
              'THE HOTDOG INDEX',
              style: TextStyle(
                color: palette.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.6,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Your average day, laid end-to-end in hotdogs.',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            height: 1.18,
          ),
        ),
        const SizedBox(height: 12),
        TweenAnimationBuilder<int>(
          tween: IntTween(begin: 0, end: _report.avgDailyHotdogs),
          duration: const Duration(milliseconds: 1000),
          curve: Curves.easeOutCubic,
          builder: (_, val, __) => FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatInt(val),
              style: TextStyle(
                color: palette.accent,
                fontSize: 62,
                fontWeight: FontWeight.w900,
                letterSpacing: -2.0,
                height: 1.0,
              ),
            ),
          ),
        ),
        Text(
          'HOTDOGS PER DAY',
          style: TextStyle(
            color: palette.accent2,
            fontSize: 14.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'From ${formatInt(_report.avgDailySteps)} avg steps/day · 15 cm standard frankfurter',
          style: TextStyle(color: palette.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 20),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 1450),
          curve: Curves.linear,
          builder: (_, t, __) => _glassCard(
            palette,
            padding: const EdgeInsets.all(16),
            child: HotdogRowMeter(
              avgDailyHotdogs: _report.avgDailyHotdogs,
              accentColor: palette.accent,
              mutedColor: palette.textMuted,
              progress: t,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _glassCard(
                palette,
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      totalDogsLabel,
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text('Hotdogs All Year', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _glassCard(
                palette,
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fmtDistDec(_report.avgDailyKm, _report.avgDailyMiles),
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text('Daily Sausage Line', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _slidePizzaOrbit(WrappedPalette palette) {
    final p = _report.pizzaOrbit;
    final diamStr = _useMiles
        ? '${p.diameterMiles >= 100 ? formatInt(p.diameterMiles) : p.diameterMiles.toStringAsFixed(1)} mi'
        : '${p.diameterKm >= 100 ? formatInt(p.diameterKm) : p.diameterKm.toStringAsFixed(1)} km';
    final circStr = _fmtDist(_report.totalKm, _report.totalMiles);
    final wideLabel = p.standardPizzasWide >= 1000000
        ? '${(p.standardPizzasWide / 1000000).toStringAsFixed(1)}M'
        : formatInt(p.standardPizzasWide);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PIZZA CIRCUMFERENCE',
          style: TextStyle(
            color: palette.accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'You walked all the way around a pizza $diamStr wide.',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 23,
            fontWeight: FontWeight.w900,
            height: 1.18,
          ),
        ),
        const SizedBox(height: 18),
        Center(
          child: GiantPizzaOrbit(
            diameterLabel: diamStr,
            circumferenceLabel: circStr,
            accentColor: palette.accent,
            size: 196,
          ),
        ),
        const SizedBox(height: 18),
        _glassCard(
          palette,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'REAL-WORLD SCALE',
                style: TextStyle(
                  color: palette.accent2,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                p.scaleHeadline,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                p.scaleDetail,
                style: TextStyle(color: palette.textMuted, fontSize: 13.5, height: 1.38),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _glassCard(
          palette,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '12" PIZZAS ACROSS',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              Text(
                '$wideLabel pies wide',
                style: TextStyle(
                  color: palette.accent,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _slidePeakDay(WrappedPalette palette) {
    final p = _report.peakStepDay!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'RECORD BREAKER',
          style: TextStyle(
            color: palette.accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'One day, you simply didn’t stop.',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.18,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          decoration: BoxDecoration(
            color: palette.accent,
            borderRadius: BorderRadius.circular(28),
          ),
          alignment: Alignment.center,
          child: Text(
            p.niceDate,
            style: const TextStyle(
              color: Color(0xFF0B061F),
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 22),
        TweenAnimationBuilder<int>(
          tween: IntTween(begin: 0, end: p.steps),
          duration: const Duration(milliseconds: 950),
          curve: Curves.easeOutCubic,
          builder: (_, val, __) => FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatInt(val),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 64,
                fontWeight: FontWeight.w900,
                letterSpacing: -2.0,
                height: 1.0,
              ),
            ),
          ),
        ),
        Text(
          'STEPS IN A SINGLE DAY',
          style: TextStyle(
            color: palette.accent2,
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.4,
          ),
        ),
        const SizedBox(height: 20),
        _glassCard(
          palette,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Text(
            '🔥  ${p.multiplier}× your average daily steps',
            style: TextStyle(color: palette.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _glassCard(
                palette,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _fmtDistDec(p.km, p.miles),
                      style: TextStyle(color: palette.textPrimary, fontSize: 25, fontWeight: FontWeight.w900),
                    ),
                    Text('Distance That Day', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _glassCard(
                palette,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.calories > 0 ? formatInt(p.calories) : '—',
                      style: TextStyle(color: palette.accent, fontSize: 25, fontWeight: FontWeight.w900),
                    ),
                    Text('Calories Burned', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _slideTopExercises(WrappedPalette palette) {
    final top5 = _report.topExercises.take(5).toList();
    final maxMin = top5.map((e) => e.totalMin).reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR TOP EXERCISES',
          style: TextStyle(
            color: palette.accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${formatInt(_report.workoutCount)} workouts · ${_report.totalWorkoutHours} hrs logged',
          style: TextStyle(color: palette.textMuted, fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 18),
        ...List.generate(top5.length, (i) {
          final ex = top5[i];
          final pct = (ex.totalMin / maxMin).clamp(0.14, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 11),
            child: _glassCard(
              palette,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(ex.emoji, style: const TextStyle(fontSize: 24)),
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
                                ex.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              '${ex.count}× · ${ex.totalHours.toStringAsFixed(1)}h',
                              style: TextStyle(color: palette.textMuted, fontSize: 12.5),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: pct),
                          duration: Duration(milliseconds: 650 + i * 110),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: LinearProgressIndicator(
                              value: v,
                              minHeight: 7,
                              backgroundColor: Colors.white12,
                              valueColor: AlwaysStoppedAnimation(ex.color),
                            ),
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
        if (_report.longestWorkout != null)
          _glassCard(
            palette,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              '🏆 Longest session: ${_report.longestWorkout!.emoji} ${_report.longestWorkout!.name} · ${_report.longestWorkout!.durationMin} min (${_report.longestWorkout!.shortDate})',
              style: TextStyle(color: palette.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }

  Widget _slideRhythm(WrappedPalette palette) {
    final maxM = _report.monthly.map((m) => m.steps).fold<int>(1, (a, b) => a > b ? a : b);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR RHYTHM',
          style: TextStyle(
            color: palette.accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${_report.peakMonth.fullLabel} was your unstoppable month.',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 26,
            fontWeight: FontWeight.w900,
            height: 1.18,
          ),
        ),
        const SizedBox(height: 20),
        _glassCard(
          palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MONTHLY MOMENTUM',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 132,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: _report.monthly.map((m) {
                    final frac = (m.steps / maxM).clamp(0.08, 1.0);
                    final isPeak = m.fullLabel == _report.peakMonth.fullLabel;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0.08, end: frac),
                                  duration: const Duration(milliseconds: 700),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, h, __) => FractionallySizedBox(
                                    heightFactor: h,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isPeak ? palette.accent : Colors.white24,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              m.shortLabel[0],
                              style: TextStyle(
                                color: isPeak ? palette.accent : palette.textMuted,
                                fontSize: 11.5,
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
                palette,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_report.streak.length} days',
                      style: TextStyle(color: palette.textPrimary, fontSize: 26, fontWeight: FontWeight.w900),
                    ),
                    Text('Longest Active Streak', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _glassCard(
                palette,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _report.bestDow.fullLabel,
                        style: TextStyle(color: palette.accent, fontSize: 24, fontWeight: FontWeight.w900),
                      ),
                    ),
                    Text('Strongest Day', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _glassCard(
          palette,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('FAVORITE WORKOUT WINDOW', style: TextStyle(color: palette.textMuted, fontSize: 11, fontWeight: FontWeight.w800)),
              Text(_report.peakTimeSlot, style: TextStyle(color: palette.accent2, fontSize: 14, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _slideVitals(WrappedPalette palette) {
    final tiles = <({String icon, String label, String value, String sub})>[];
    if (_report.totalCalories > 0) {
      tiles.add((
        icon: '🔥',
        label: 'CALORIES BURNED',
        value: '${formatInt(_report.totalCalories)} kcal',
        sub: 'Roughly ${formatInt(_report.pizzaSlices)} slices of pizza worth of fuel',
      ));
    }
    if (_report.avgRestingHr != null) {
      tiles.add((
        icon: '❤️',
        label: 'AVG RESTING HEART RATE',
        value: '${_report.avgRestingHr} bpm',
        sub: 'Average resting baseline across ${_report.labelYear}',
      ));
    } else if (_report.totalHeartPoints > 0) {
      tiles.add((
        icon: '💚',
        label: 'HEART POINTS / AZM',
        value: '${formatInt(_report.totalHeartPoints)} pts',
        sub: 'Earned through cardio & elevated heart rate sessions',
      ));
    }
    if (_report.sleep.avgHours != null) {
      tiles.add((
        icon: '🌙',
        label: 'AVERAGE SLEEP',
        value: '${_report.sleep.avgHours} hrs / night',
        sub: '${formatInt(_report.sleep.totalHours)} hrs across ${_report.sleep.nightsTracked} nights'
            '${_report.sleep.avgEfficiency != null ? ' · ${_report.sleep.avgEfficiency}% efficiency' : ''}',
      ));
    } else {
      tiles.add((
        icon: '⏱️',
        label: 'ACTIVE MOVEMENT',
        value: '${_report.totalActiveHours} hrs',
        sub: '${formatInt(_report.totalActiveMinutes)} total active minutes logged',
      ));
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ENGINE ROOM',
          style: TextStyle(
            color: palette.accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Fuel burned, heartbeats & recovery.',
          style: TextStyle(color: palette.textPrimary, fontSize: 25, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 22),
        ...tiles.map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _glassCard(
                palette,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t.icon}  ${t.label}',
                      style: TextStyle(
                        color: palette.accent2,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t.value,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 31,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(t.sub, style: TextStyle(color: palette.textMuted, fontSize: 13.5, height: 1.35)),
                  ],
                ),
              ),
            )),
      ],
    );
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
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.arrow_forward_rounded, color: arrowColor, size: fontSize * 0.85),
          ),
          Text(end, style: TextStyle(color: textColor, fontSize: fontSize, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _slideWeight(WrappedPalette palette) {
    final w = _options.showWeight ? _report.weight : null;
    final bf = _options.showBodyFat ? _report.extras.bodyFat : null;
    final bmi = _options.showBmi ? _report.extras.bmi : null;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'BODY COMPOSITION',
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2.6,
                  ),
                ),
                GestureDetector(
                  onTap: _openOptionsSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Text(
                      'OPTIONAL · EDIT',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Start to finish in ${_report.labelYear}.',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                height: 1.15,
              ),
            ),
            if (w != null) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _glassCard(
                      palette,
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'START · ${w.startDate.toUpperCase()}',
                            style: TextStyle(
                              color: palette.accent2,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _fmtWeight(w.startKg, w.startLbs),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _glassCard(
                      palette,
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'END · ${w.endDate.toUpperCase()}',
                            style: TextStyle(
                              color: palette.accent,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _fmtWeight(w.endKg, w.endLbs),
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _glassCard(
                palette,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'WEIGHT TREND (${w.weighIns} WEIGH-INS)',
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: palette.accent.withAlpha(42),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.accent.withAlpha(140)),
                          ),
                          child: Text(
                            _fmtWeightDelta(w.deltaKg, w.deltaLbs),
                            style: TextStyle(
                              color: palette.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.0, end: 1.0),
                      duration: const Duration(milliseconds: 1200),
                      curve: Curves.easeOutCubic,
                      builder: (_, t, __) => WeightTrendChart(
                        points: w.points,
                        accentColor: palette.accent,
                        secondaryColor: palette.accent2,
                        startLabel: '${w.startDate} · ${_fmtWeight(w.startKg, w.startLbs)}',
                        endLabel: '${w.endDate} · ${_fmtWeight(w.endKg, w.endLbs)}',
                        height: 112,
                        progress: t,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Range: ${_fmtWeight(w.minKg, w.minLbs)} low · ${_fmtWeight(w.maxKg, w.maxLbs)} high',
                      style: TextStyle(color: palette.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
            if (bf != null || bmi != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (bf != null)
                    Expanded(
                      child: _glassCard(
                        palette,
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'BODY FAT %',
                              style: TextStyle(
                                color: palette.accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.3,
                              ),
                            ),
                            const SizedBox(height: 5),
                            _deltaRow(
                              '${bf.start.toStringAsFixed(1)}%',
                              '${bf.end.toStringAsFixed(1)}%',
                              palette.textPrimary,
                              palette.accent,
                              20,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${_fmtSigned(bf.delta, '%')} (${bf.startDate}–${bf.endDate})',
                              style: TextStyle(color: palette.textMuted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (bf != null && bmi != null) const SizedBox(width: 12),
                  if (bmi != null)
                    Expanded(
                      child: _glassCard(
                        palette,
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'BMI',
                              style: TextStyle(
                                color: palette.accent2,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.3,
                              ),
                            ),
                            const SizedBox(height: 5),
                            _deltaRow(
                              bmi.start.toStringAsFixed(1),
                              bmi.end.toStringAsFixed(1),
                              palette.textPrimary,
                              palette.accent2,
                              20,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${_fmtSigned(bmi.delta, '')} (${bmi.startDate}–${bmi.endDate})',
                              style: TextStyle(color: palette.textMuted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _slideExtras(WrappedPalette palette) {
    final ex = _report.extras;
    final tiles = <({IconData icon, String label, Widget valueWidget, String sub})>[];

    if (_options.showVo2Max && ex.vo2Max != null) {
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
                27,
              )
            : Text(
                v.end.toStringAsFixed(1),
                style: TextStyle(color: palette.textPrimary, fontSize: 27, fontWeight: FontWeight.w900),
              ),
        sub: v.count >= 2
            ? '${_fmtSigned(v.delta, '')} mL/kg/min (${v.startDate}–${v.endDate})'
            : 'mL/kg/min cardio fitness score',
      ));
    }
    if (_options.showHrv && ex.avgHrvMs != null) {
      tiles.add((
        icon: Icons.monitor_heart_rounded,
        label: 'HEART RATE VARIABILITY (HRV)',
        valueWidget: Text(
          '${ex.avgHrvMs} ms avg',
          style: TextStyle(color: palette.textPrimary, fontSize: 27, fontWeight: FontWeight.w900),
        ),
        sub: 'Average nightly RMSSD recovery score',
      ));
    }
    if (_options.showSpo2 && ex.avgSpo2 != null) {
      tiles.add((
        icon: Icons.bloodtype_rounded,
        label: 'BLOOD OXYGEN (SpO2)',
        valueWidget: Text(
          '${ex.avgSpo2!.toStringAsFixed(1)}% avg',
          style: TextStyle(color: palette.textPrimary, fontSize: 27, fontWeight: FontWeight.w900),
        ),
        sub: ex.minSpo2 != null
            ? 'Minimum daily average recorded: ${ex.minSpo2!.toStringAsFixed(1)}%'
            : 'Average blood oxygen saturation',
      ));
    }
    if (_options.showFloors && ex.totalFloors > 0) {
      final burj = (ex.totalFloors / 163.0).toStringAsFixed(1);
      tiles.add((
        icon: Icons.stairs_rounded,
        label: 'FLOORS CLIMBED',
        valueWidget: Text(
          '${formatInt(ex.totalFloors)} floors',
          style: TextStyle(color: palette.textPrimary, fontSize: 27, fontWeight: FontWeight.w900),
        ),
        sub: 'Equivalent to climbing the Burj Khalifa $burj×',
      ));
    }
    if (_options.showHydration && ex.totalWaterLiters > 0) {
      final valStr = _useMiles
          ? '${formatInt(ex.totalWaterLiters * 0.264172)} gal'
          : '${formatInt(ex.totalWaterLiters)} L';
      final avgStr = _useMiles
          ? '${(ex.avgDailyWaterLiters * 33.814).round()} fl oz/day across ${ex.waterDays} days'
          : '${ex.avgDailyWaterLiters.toStringAsFixed(1)} L/day across ${ex.waterDays} days';
      tiles.add((
        icon: Icons.water_drop_rounded,
        label: 'HYDRATION LOGGED',
        valueWidget: Text(
          valStr,
          style: TextStyle(color: palette.textPrimary, fontSize: 27, fontWeight: FontWeight.w900),
        ),
        sub: avgStr,
      ));
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'BONUS METRICS',
                  style: TextStyle(
                    color: palette.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2.6,
                  ),
                ),
                GestureDetector(
                  onTap: _openOptionsSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Text(
                      'OPTIONAL · EDIT',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Deep telemetry & recovery.',
              style: TextStyle(color: palette.textPrimary, fontSize: 25, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 18),
            ...tiles.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _glassCard(
                    palette,
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(t.icon, color: palette.accent2, size: 15),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                t.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.accent2,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        t.valueWidget,
                        const SizedBox(height: 3),
                        Text(t.sub, style: TextStyle(color: palette.textMuted, fontSize: 13)),
                      ],
                    ),
                  ),
                )),
          ],
        ),
      ),
    );
  }

  Widget _slideArchetype(WrappedPalette palette) {
    final a = _report.archetype;
    final emoji = _report.topExercises.isNotEmpty ? _report.topExercises.first.emoji : '⚡';

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'YOUR FITNESS AURA',
          style: TextStyle(
            color: palette.accent,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.8,
          ),
        ),
        const SizedBox(height: 24),
        Container(
          width: 150,
          height: 150,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [a.gradient[0], a.gradient[1], a.gradient[2].withAlpha(26)],
            ),
            boxShadow: [
              BoxShadow(color: a.gradient[0].withAlpha(128), blurRadius: 48, spreadRadius: 8),
            ],
          ),
          alignment: Alignment.center,
          child: Text(emoji, style: const TextStyle(fontSize: 64)),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: palette.accent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            a.badge,
            style: const TextStyle(
              color: Color(0xFF0B061F),
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.8,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          a.title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 34,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          a.tagline,
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textMuted, fontSize: 15.5, height: 1.45),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            ...a.traits.map((t) => _pill(t, Colors.white, filled: false)),
            _pill(_report.peakTimeSlot, palette.accent2, filled: false),
          ],
        ),
      ],
    );
  }

  Widget _slideSummary(WrappedPalette palette) {
    final top5 = _report.topExercises.take(5).toList();
    final maxMin = top5.isNotEmpty
        ? top5.map((e) => e.totalMin).reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity)
        : 1.0;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 1900),
      curve: Curves.linear,
      builder: (_, t, __) {
        double seg(double s, double e, [Curve c = Curves.easeOutCubic]) =>
            c.transform(((t - s) / (e - s)).clamp(0.0, 1.0));

        Widget reveal(double s, double e, Widget child) {
          final v = seg(s, e);
          return Opacity(
            opacity: v,
            child: Transform.translate(
              offset: Offset(0, (1.0 - v) * 18),
              child: child,
            ),
          );
        }

        final stepsShown = (_report.totalSteps * seg(0.04, 0.56)).round();
        final peakShown = _report.peakStepDay != null
            ? (_report.peakStepDay!.steps * seg(0.18, 0.56)).round()
            : 0;
        final streakShown = (_report.streak.length * seg(0.22, 0.56)).round();
        final hotdogsShown = (_report.avgDailyHotdogs * seg(0.30, 0.68)).round();
        final miniDogsT = seg(0.32, 0.74, Curves.linear);

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                reveal(
                  0.0,
                  0.18,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'HEALTH WRAPPED',
                        style: TextStyle(
                          color: palette.accent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.2,
                        ),
                      ),
                      Text(
                        _report.labelYear,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                reveal(
                  0.04,
                  0.26,
                  _glassCard(
                    palette,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('TOTAL STEPS', style: TextStyle(color: palette.accent, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formatInt(stepsShown),
                            style: TextStyle(color: palette.textPrimary, fontSize: 40, fontWeight: FontWeight.w900, height: 1.05),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_fmtDist(_report.totalKm, _report.totalMiles)} · ${formatInt(_report.avgDailySteps)}/day avg',
                          style: TextStyle(color: palette.textMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                reveal(
                  0.16,
                  0.38,
                  Row(
                    children: [
                      Expanded(
                        child: _glassCard(
                          palette,
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('BEST DAY', style: TextStyle(color: palette.accent2, fontSize: 10, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _report.peakStepDay != null ? formatInt(peakShown) : '—',
                                  style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
                                ),
                              ),
                              Text(_report.peakStepDay?.shortDate ?? 'steps', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _glassCard(
                          palette,
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('STREAK', style: TextStyle(color: palette.accent, fontSize: 10, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(
                                '$streakShown days',
                                style: TextStyle(color: palette.textPrimary, fontSize: 23, fontWeight: FontWeight.w900),
                              ),
                              Text('Peak: ${_report.peakMonth.shortLabel}', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_report.avgDailyHotdogs > 0) ...[
                  const SizedBox(height: 10),
                  reveal(
                    0.28,
                    0.50,
                    _glassCard(
                      palette,
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const HotdogVector(width: 20, height: 11),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'HOTDOG INDEX',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: palette.accent,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.3,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${formatInt(hotdogsShown)} / day',
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 22,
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
                                  final filled = idx < (_report.avgDailyHotdogs / 10000).ceil().clamp(1, 5);
                                  final dogStart = idx * 0.14;
                                  final dogRaw = ((miniDogsT - dogStart) / 0.44).clamp(0.0, 1.0);
                                  final dogScale = dogRaw >= 1.0
                                      ? 1.0
                                      : (0.35 + 0.65 * Curves.easeOutBack.transform(dogRaw)).clamp(0.0, 1.25);
                                  return Padding(
                                    padding: const EdgeInsets.only(left: 2),
                                    child: Opacity(
                                      opacity: dogRaw,
                                      child: Transform.scale(
                                        scale: dogScale,
                                        child: HotdogVector(width: 18, height: 11, filled: filled),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${_report.totalYearHotdogs >= 1000000 ? '${(_report.totalYearHotdogs / 1000000).toStringAsFixed(1)}M' : formatInt(_report.totalYearHotdogs)} all year',
                                style: TextStyle(color: palette.textMuted, fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (top5.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  reveal(
                    0.40,
                    0.62,
                    _glassCard(
                      palette,
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('TOP EXERCISES', style: TextStyle(color: palette.accent, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
                          const SizedBox(height: 10),
                          ...List.generate(top5.length, (i) {
                            final ex = top5[i];
                            final pct = (ex.totalMin / maxMin).clamp(0.14, 1.0);
                            final barT = seg(0.48 + i * 0.05, 0.78 + i * 0.04);
                            return Padding(
                              padding: EdgeInsets.only(bottom: i == top5.length - 1 ? 0 : 8),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 22,
                                        child: Text('${i + 1}', style: TextStyle(color: palette.accent, fontWeight: FontWeight.w900, fontSize: 14)),
                                      ),
                                      Expanded(
                                        child: Text(
                                          '${ex.emoji} ${ex.name}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w700, fontSize: 14),
                                        ),
                                      ),
                                      Text(
                                        '${ex.count}× · ${ex.totalHours.toStringAsFixed(1)}h',
                                        style: TextStyle(color: palette.textMuted, fontSize: 12.5),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 22),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: pct * barT,
                                        minHeight: 4.5,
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
                ],
                const SizedBox(height: 10),
                reveal(
                  0.58,
                  0.80,
                  _glassCard(
                    palette,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('FITNESS AURA', style: TextStyle(color: palette.accent2, fontSize: 10, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(
                                _report.archetype.title,
                                style: TextStyle(color: palette.textPrimary, fontSize: 18, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                        ),
                        _pill('${_report.workoutCount} WORKOUTS', palette.accent, filled: true),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _pill(String text, Color color, {required bool filled}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? color.withAlpha(46) : Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: filled ? color.withAlpha(140) : Colors.white24),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: filled ? color : Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 520),
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withAlpha(0)]),
        ),
      ),
    );
  }
}

class _MetricsOptionsSheet extends StatefulWidget {
  const _MetricsOptionsSheet({
    required this.report,
    required this.useMiles,
    required this.initialOptions,
    required this.onChanged,
  });

  final WrappedReport report;
  final bool useMiles;
  final WrappedMetricsOptions initialOptions;
  final ValueChanged<WrappedMetricsOptions> onChanged;

  @override
  State<_MetricsOptionsSheet> createState() => _MetricsOptionsSheetState();
}

class _MetricsOptionsSheetState extends State<_MetricsOptionsSheet> {
  late WrappedMetricsOptions _opts;

  @override
  void initState() {
    super.initState();
    _opts = widget.initialOptions;
  }

  void _update(WrappedMetricsOptions next) {
    setState(() => _opts = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final ex = r.extras;
    final w = r.weight;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF10111A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).padding.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Optional Stat Pages',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                      Text(
                        'Toggle which body & bonus metrics appear in your story & share cards',
                        style: TextStyle(color: Colors.white54, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _update(const WrappedMetricsOptions()),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF00F5D4),
                      side: const BorderSide(color: Color(0x5500F5D4)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    child: const Text('Show All', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _update(const WrappedMetricsOptions(
                      showWeight: false,
                      showBodyFat: false,
                      showBmi: false,
                      showVo2Max: false,
                      showHrv: false,
                      showSpo2: false,
                      showFloors: false,
                      showHydration: false,
                    )),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    child: const Text('Hide All Optional', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
            if (w != null || ex.hasAnyBodyExtra) ...[
              const SizedBox(height: 16),
              const Text(
                'BODY COMPOSITION PAGE',
                style: TextStyle(
                  color: Color(0xFF00F5D4),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              if (w != null)
                _toggleRow(
                  icon: Icons.monitor_weight_rounded,
                  iconColor: const Color(0xFF00F5D4),
                  title: 'Weight (Start to End)',
                  subtitle: widget.useMiles
                      ? '${w.startLbs.toStringAsFixed(1)} to ${w.endLbs.toStringAsFixed(1)} lbs (${w.weighIns} weigh-ins)'
                      : '${w.startKg.toStringAsFixed(1)} to ${w.endKg.toStringAsFixed(1)} kg (${w.weighIns} weigh-ins)',
                  value: _opts.showWeight,
                  onChanged: (v) => _update(_opts.copyWith(showWeight: v)),
                ),
              if (ex.bodyFat != null)
                _toggleRow(
                  icon: Icons.percent_rounded,
                  iconColor: const Color(0xFF00F5D4),
                  title: 'Body Fat %',
                  subtitle: '${ex.bodyFat!.start.toStringAsFixed(1)}% to ${ex.bodyFat!.end.toStringAsFixed(1)}%',
                  value: _opts.showBodyFat,
                  onChanged: (v) => _update(_opts.copyWith(showBodyFat: v)),
                ),
              if (ex.bmi != null)
                _toggleRow(
                  icon: Icons.straighten_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: 'BMI',
                  subtitle: '${ex.bmi!.start.toStringAsFixed(1)} to ${ex.bmi!.end.toStringAsFixed(1)}',
                  value: _opts.showBmi,
                  onChanged: (v) => _update(_opts.copyWith(showBmi: v)),
                ),
            ],
            if (ex.hasAnyBonus) ...[
              const SizedBox(height: 14),
              const Text(
                'BONUS TELEMETRY PAGE',
                style: TextStyle(
                  color: Color(0xFF38BDF8),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              if (ex.vo2Max != null)
                _toggleRow(
                  icon: Icons.air_rounded,
                  iconColor: const Color(0xFF22D3EE),
                  title: 'VO2 Max / Cardio Fitness',
                  subtitle: '${ex.vo2Max!.start.toStringAsFixed(1)} to ${ex.vo2Max!.end.toStringAsFixed(1)}',
                  value: _opts.showVo2Max,
                  onChanged: (v) => _update(_opts.copyWith(showVo2Max: v)),
                ),
              if (ex.avgHrvMs != null)
                _toggleRow(
                  icon: Icons.monitor_heart_rounded,
                  iconColor: const Color(0xFFA78BFA),
                  title: 'HRV (Heart Rate Variability)',
                  subtitle: '${ex.avgHrvMs} ms average',
                  value: _opts.showHrv,
                  onChanged: (v) => _update(_opts.copyWith(showHrv: v)),
                ),
              if (ex.avgSpo2 != null)
                _toggleRow(
                  icon: Icons.bloodtype_rounded,
                  iconColor: const Color(0xFFFF6B6B),
                  title: 'Blood Oxygen (SpO2)',
                  subtitle: '${ex.avgSpo2!.toStringAsFixed(1)}% average',
                  value: _opts.showSpo2,
                  onChanged: (v) => _update(_opts.copyWith(showSpo2: v)),
                ),
              if (ex.totalFloors > 0)
                _toggleRow(
                  icon: Icons.stairs_rounded,
                  iconColor: const Color(0xFFFEE440),
                  title: 'Floors Climbed',
                  subtitle: '${formatInt(ex.totalFloors)} floors',
                  value: _opts.showFloors,
                  onChanged: (v) => _update(_opts.copyWith(showFloors: v)),
                ),
              if (ex.totalWaterLiters > 0)
                _toggleRow(
                  icon: Icons.water_drop_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: 'Hydration Logged',
                  subtitle: widget.useMiles
                      ? '${formatInt(ex.totalWaterLiters * 0.264172)} gal logged'
                      : '${formatInt(ex.totalWaterLiters)} L logged',
                  value: _opts.showHydration,
                  onChanged: (v) => _update(_opts.copyWith(showHydration: v)),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _toggleRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconColor.withAlpha(32),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800)),
                Text(subtitle, style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
              ],
            ),
          ),
          Switch(
            value: value,
            activeTrackColor: const Color(0xFF00F5D4).withAlpha(140),
            activeThumbColor: const Color(0xFF00F5D4),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
