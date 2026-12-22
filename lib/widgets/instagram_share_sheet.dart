import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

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
  });

  final WrappedReport report;
  final String initialSlideId;
  final bool useMiles;

  @override
  State<InstagramShareSheet> createState() => _InstagramShareSheetState();
}

class _InstagramShareSheetState extends State<InstagramShareSheet> {
  final GlobalKey _repaintKey = GlobalKey();
  late String _selectedCardId;
  int _paletteIndex = 0;
  bool _busy = false;
  String? _statusMessage;

  late final List<_CardChoice> _choices;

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
      const _CardChoice('archetype', 'Fitness Aura'),
    ];
    final matchesInitial = _choices.any((c) => c.id == widget.initialSlideId);
    _selectedCardId = matchesInitial ? widget.initialSlideId : 'summary';
  }

  Future<File> _renderHighResPng() async {
    // Allow any pending frame to settle before capture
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

  Future<void> _shareViaAndroidSheet() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final pngFile = await _renderHighResPng();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(pngFile.path, mimeType: 'image/png')],
          text: 'My ${widget.report.labelYear} Health Wrapped #HealthWrapped',
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not open Share Sheet: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const MethodChannel _galleryChannel = MethodChannel('com.healthwrapped.app/gallery');

  Future<void> _saveToGallery() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final pngFile = await _renderHighResPng();
      await _galleryChannel.invokeMethod<bool>('saveImage', {
        'path': pngFile.path,
        'album': 'Health Wrapped',
      });
      if (mounted) {
        setState(() => _statusMessage = 'Saved 1080×1920 Story card to Photos → Health Wrapped!');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not save to gallery: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Share Story Card',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '1080×1920 (9:16) · Ready for Instagram Stories',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 12),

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
                  onSelected: (_) => setState(() {
                    _selectedCardId = c.id;
                    _statusMessage = null;
                  }),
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
          const SizedBox(height: 14),

          // Live scaled 9:16 preview (wrapping exact 360x640 RepaintBoundary!)
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.42,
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
                      child: ShareableStoryCard(
                        report: widget.report,
                        slideId: _selectedCardId,
                        palette: palette,
                        useMiles: widget.useMiles,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 4 Spotify-Wrapped-style colorway swatches
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: List.generate(kSharePalettes.length, (i) {
              final p = kSharePalettes[i];
              final selected = i == _paletteIndex;
              return GestureDetector(
                onTap: () => setState(() => _paletteIndex = i),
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
          const SizedBox(height: 16),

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
                        : const Row(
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
                  label: const Text(
                    'Save',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Tip: Pick “Instagram Stories” in the Android share sheet for a full-screen 9:16 post.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
