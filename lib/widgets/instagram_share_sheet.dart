import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/video_exporter.dart';
import '../services/wrapped_analytics.dart';
import '../theme/wrapped_palettes.dart';
import 'shareable_story_card.dart';

class _CardChoice {
  const _CardChoice(this.id, this.label);
  final String id;
  final String label;
}

class InstagramShareSheet extends StatefulWidget {
  const InstagramShareSheet({
    super.key,
    required this.report,
    required this.initialSlideId,
    required this.useMiles,
    this.options = const WrappedMetricsOptions(),
  });

  final WrappedReport report;
  final String initialSlideId;
  final bool useMiles;
  final WrappedMetricsOptions options;

  @override
  State<InstagramShareSheet> createState() => _InstagramShareSheetState();
}

class _InstagramShareSheetState extends State<InstagramShareSheet>
    with SingleTickerProviderStateMixin {
  static const MethodChannel _galleryChannel = MethodChannel('com.healthwrapped.app/gallery');
  static const Duration _videoDuration = Duration(milliseconds: 4000);

  final GlobalKey _repaintKey = GlobalKey();
  late String _selectedCardId;
  int _paletteIndex = 0;
  bool _exportAsVideo = false;
  bool _busy = false;
  String? _statusMessage;

  late final List<_CardChoice> _choices;
  late final AnimationController _previewAnim;
  final ValueNotifier<double> _cardProgressNotifier = ValueNotifier<double>(1.0);
  final ValueNotifier<double> _encodeProgressNotifier = ValueNotifier<double>(0.0);

  bool _isChoreographedCard(String id) => id == 'summary' || id == 'hotdogs' || id == 'weight';

  @override
  void initState() {
    super.initState();
    _choices = [
      const _CardChoice('summary', 'Wrapped Summary'),
      if (widget.report.totalSteps > 0) const _CardChoice('steps', 'Step Empire'),
      if (widget.report.totalKm > 0) const _CardChoice('pizza-orbit', 'Pizza Orbit'),
      if (widget.report.avgDailyHotdogs > 0) const _CardChoice('hotdogs', 'Hotdog Index'),
      if (widget.report.peakStepDay != null) const _CardChoice('peak-day', 'Peak Day'),
      if (widget.report.topExercises.isNotEmpty) const _CardChoice('top-exercises', 'Top Exercises'),
      const _CardChoice('rhythm', 'Rhythm & Streak'),
      if (widget.report.hasVitals) const _CardChoice('vitals', 'Vitals & Burn'),
      if (widget.options.hasVisibleBodyStats(widget.report)) const _CardChoice('weight', 'Body Stats'),
      if (widget.options.hasVisibleBonusStats(widget.report)) const _CardChoice('extras', 'Bonus Metrics'),
      const _CardChoice('archetype', 'Fitness Aura'),
    ];
    final matchesInitial = _choices.any((c) => c.id == widget.initialSlideId);
    _selectedCardId = matchesInitial ? widget.initialSlideId : 'summary';

    _previewAnim = AnimationController(vsync: this, duration: _videoDuration)
      ..addListener(() {
        if (!_busy && _exportAsVideo) {
          _cardProgressNotifier.value = _previewAnim.value;
        }
      });

    // Default to Video (MP4) preview on the animated Hotdog Index & Wrapped Summary cards
    if (_isChoreographedCard(_selectedCardId)) {
      _exportAsVideo = true;
      _previewAnim.repeat();
    } else {
      _cardProgressNotifier.value = 1.0;
    }
  }

  @override
  void dispose() {
    _previewAnim.dispose();
    _cardProgressNotifier.dispose();
    _encodeProgressNotifier.dispose();
    super.dispose();
  }

  void _setVideoMode(bool video) {
    if (_busy || _exportAsVideo == video) return;
    setState(() {
      _exportAsVideo = video;
      _statusMessage = null;
    });
    if (video) {
      _previewAnim.forward(from: 0.0).then((_) {
        if (mounted && _exportAsVideo && !_busy) {
          _previewAnim.repeat();
        }
      });
    } else {
      _previewAnim.stop();
      _cardProgressNotifier.value = 1.0;
    }
  }

  void _restartPreview() {
    if (_busy || !_exportAsVideo) return;
    _previewAnim.repeat();
  }

  Future<File> _renderHighResPng() async {
    _previewAnim.stop();
    _cardProgressNotifier.value = 1.0;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final boundary = _repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      throw Exception('Card preview is not ready yet.');
    }

    // 360 x 640 logical px * 3.0 = exact 1080 x 1920 Instagram Story PNG!
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) {
      throw Exception('Failed to encode story card PNG.');
    }

    final tempDir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final file = File(
      '${tempDir.path}/health_wrapped_${widget.report.year}_${_selectedCardId}_$ts.png',
    );
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    return file;
  }

  Future<File> _renderAnimatedMp4() async {
    _previewAnim.stop();
    _encodeProgressNotifier.value = 0.0;
    return OnDeviceVideoExporter.exportStoryCardMp4(
      repaintKey: _repaintKey,
      progressNotifier: _cardProgressNotifier,
      fileTag: '${widget.report.year}_$_selectedCardId',
      fps: 24,
      totalFrames: 96,
      capturePixelRatio: 2.0,
      onProgress: (done, total) {
        if (mounted) _encodeProgressNotifier.value = done / total;
      },
    );
  }

  Future<void> _shareViaAndroidSheet() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      if (_exportAsVideo) {
        final mp4File = await _renderAnimatedMp4();
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(mp4File.path, mimeType: 'video/mp4')],
            text: 'My ${widget.report.labelYear} Health Wrapped #HealthWrapped',
          ),
        );
      } else {
        final pngFile = await _renderHighResPng();
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(pngFile.path, mimeType: 'image/png')],
            text: 'My ${widget.report.labelYear} Health Wrapped #HealthWrapped',
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not open Share Sheet: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_exportAsVideo) {
          _previewAnim.repeat();
        } else {
          _cardProgressNotifier.value = 1.0;
        }
      }
    }
  }

  Future<void> _saveToGallery() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      if (_exportAsVideo) {
        final mp4File = await _renderAnimatedMp4();
        await _galleryChannel.invokeMethod<bool>('saveVideo', {
          'path': mp4File.path,
          'album': 'Health Wrapped',
        });
        if (mounted) {
          setState(() => _statusMessage = 'Saved 1080×1920 MP4 video to Movies → Health Wrapped!');
        }
      } else {
        final pngFile = await _renderHighResPng();
        await _galleryChannel.invokeMethod<bool>('saveImage', {
          'path': pngFile.path,
          'album': 'Health Wrapped',
        });
        if (mounted) {
          setState(() => _statusMessage = 'Saved 1080×1920 Story card to Photos → Health Wrapped!');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not save to gallery: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_exportAsVideo) {
          _previewAnim.repeat();
        } else {
          _cardProgressNotifier.value = 1.0;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = kSharePalettes[_paletteIndex];

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF10111A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).padding.bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Share Story Card',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    _exportAsVideo
                        ? '1080×1920 MP4 Video (4s) · Animated for Stories'
                        : '1080×1920 (9:16) · Ready for Instagram Stories',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
              IconButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Card type selector chips
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _choices.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final c = _choices[index];
                final active = c.id == _selectedCardId;
                return ChoiceChip(
                  label: Text(c.label),
                  selected: active,
                  showCheckmark: false,
                  onSelected: _busy
                      ? null
                      : (_) {
                          setState(() {
                            _selectedCardId = c.id;
                            _statusMessage = null;
                          });
                          if (_exportAsVideo) _restartPreview();
                        },
                  backgroundColor: Colors.white10,
                  selectedColor: palette.accent,
                  labelStyle: TextStyle(
                    color: active ? const Color(0xFF0B061F) : Colors.white70,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                );
              },
            ),
          ),
          const SizedBox(height: 10),

          // Photo (PNG) vs Animated Video (MP4) mode toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(16),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ModePill(
                      icon: Icons.image_rounded,
                      label: 'Photo (PNG)',
                      selected: !_exportAsVideo,
                      accent: palette.accent,
                      onTap: () => _setVideoMode(false),
                    ),
                    const SizedBox(width: 4),
                    _ModePill(
                      icon: Icons.movie_creation_rounded,
                      label: 'Animated (MP4)',
                      selected: _exportAsVideo,
                      accent: palette.accent,
                      onTap: () => _setVideoMode(true),
                    ),
                  ],
                ),
              ),
              if (_exportAsVideo && !_busy) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _restartPreview,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(18),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white12),
                    ),
                    child: const Icon(Icons.replay_rounded, color: Colors.white70, size: 17),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // Live scaled 9:16 preview (wrapping exact 360x640 RepaintBoundary!)
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.40,
            child: Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: palette.accent.withAlpha(56),
                        blurRadius: 28,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: RepaintBoundary(
                      key: _repaintKey,
                      child: ValueListenableBuilder<double>(
                        valueListenable: _cardProgressNotifier,
                        builder: (_, animT, __) => ShareableStoryCard(
                          report: widget.report,
                          slideId: _selectedCardId,
                          palette: palette,
                          useMiles: widget.useMiles,
                          animProgress: animT,
                          options: widget.options,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4 Spotify-Wrapped-style colorway swatches
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: List.generate(kSharePalettes.length, (i) {
              final p = kSharePalettes[i];
              final selected = i == _paletteIndex;
              return GestureDetector(
                onTap: _busy ? null : () => setState(() => _paletteIndex = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white12 : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected ? p.accent : Colors.white12,
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [p.accent, p.orb2]),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        p.name.split(' ').first,
                        style: TextStyle(
                          color: selected ? Colors.white : Colors.white60,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),

          if (_busy && _exportAsVideo)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ValueListenableBuilder<double>(
                valueListenable: _encodeProgressNotifier,
                builder: (_, p, __) => Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Encoding 1080×1920 MP4 on-device…',
                          style: TextStyle(color: Color(0xFF00F5D4), fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${(p * 100).round()}%',
                          style: TextStyle(color: palette.accent, fontSize: 12, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: p > 0 ? p : null,
                        minHeight: 6,
                        backgroundColor: Colors.white12,
                        valueColor: AlwaysStoppedAnimation(palette.accent),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_statusMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                _statusMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF00F5D4), fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),

          // Action buttons
          Row(
            children: [
              Expanded(
                flex: 3,
                child: GestureDetector(
                  onTap: _busy ? null : _shareViaAndroidSheet,
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: kInstagramGradient,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    alignment: Alignment.center,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                _exportAsVideo ? Icons.movie_creation_rounded : Icons.ios_share_rounded,
                                color: Colors.white,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _exportAsVideo ? 'Share Video' : 'Share to Instagram',
                                style: const TextStyle(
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
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _saveToGallery,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                  ),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(
                    _exportAsVideo ? 'Save MP4' : 'Save',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _exportAsVideo
                ? 'Encoded 100% locally via Android hardware H.264 — pick “Instagram Stories” to post.'
                : 'Tip: Pick “Instagram Stories” in the Android share sheet for a full-screen 9:16 post.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? const Color(0xFF0B061F) : Colors.white70),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? const Color(0xFF0B061F) : Colors.white70,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
