import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/health_dataset.dart';
import '../parsers/takeout_importer.dart';
import '../services/demo_dataset.dart';
import '../theme/wrapped_palettes.dart';
import 'wrapped_story_screen.dart';

const List<String> _kPizzaJokes = [
  'Why did the runner open a pizzeria? Best dough-to-distance ratio in town.',
  'Converting your steps into pepperoni slices… in crust we trust.',
  'What’s a marathoner’s favorite pizza? Extra pace, hold the cramps.',
  'Slicing through your Takeout faster than a pizza cutter on Friday night…',
  'Why did the cheese go to the gym? To get shredded.',
  'Two things that never let you down: a long step streak and a hot margherita.',
  'Why don’t pizzas ever skip leg day? They’re already well-rounded.',
  'Running late counts as cardio — especially if the pizza just arrived.',
  'Crunching steps, reps, and stuffed crusts (mostly steps).',
  'Measuring your year in marathons… and slices officially earned.',
  'My fitness plan? Turn cardio directly into calzones.',
  'Preheating the oven for your 1080×1920 Story cards…',
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const MethodChannel _appInfoChannel = MethodChannel('com.healthwrapped.app/app_info');
  static const String _fallbackRev = 'v1.0.10 (rev 11)';

  bool _isParsing = false;
  ImportCancelToken? _cancelToken;
  final ValueNotifier<ParseProgress> _progressNotifier = ValueNotifier(
    const ParseProgress(stage: '', progress: 0),
  );
  final ValueNotifier<int> _jokeIndexNotifier = ValueNotifier(0);
  String? _error;
  String _revLabel = _fallbackRev;

  Timer? _jokeTimer;

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final v = await _appInfoChannel.invokeMethod<String>('getAppVersion');
      if (mounted && v != null && v.isNotEmpty) {
        setState(() => _revLabel = v);
      }
    } catch (_) {
      // Uses _fallbackRev in unit tests or non-Android environments
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _jokeTimer?.cancel();
    _progressNotifier.dispose();
    _jokeIndexNotifier.dispose();
    super.dispose();
  }

  void _startPizzaJokes() {
    _jokeTimer?.cancel();
    _jokeIndexNotifier.value = Random().nextInt(_kPizzaJokes.length);
    _jokeTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (!mounted || !_isParsing) return;
      _jokeIndexNotifier.value = (_jokeIndexNotifier.value + 1) % _kPizzaJokes.length;
    });
  }

  void _stopPizzaJokes() {
    _jokeTimer?.cancel();
    _jokeTimer = null;
  }

  void _cancelImport() {
    _cancelToken?.cancel();
    _stopPizzaJokes();
    if (mounted) {
      setState(() => _isParsing = false);
    }
  }

  Future<void> _pickAndImportFiles() async {
    setState(() => _error = null);
    var pickedFromStorage = false;

    try {
      // FilePicker.pickFiles (plural) natively enables Android multi-select in file_picker 13+.
      // Wire onFileLoading so multi-GB multi-part ZIP copies immediately show live progress!
      final pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip', 'csv', 'json', 'tcx', 'db'],
        onFileLoading: (status) {
          if (!mounted) return;
          if (status == FilePickerStatus.picking) {
            _startPizzaJokes();
            _progressNotifier.value = const ParseProgress(
              stage: 'Preparing selected file(s)…',
              detail: 'Copying Takeout ZIP(s) on-device · large multi-part archives can take 15–30s',
              progress: 0.0,
            );
            if (!_isParsing) setState(() => _isParsing = true);
          }
        },
      );
      if (pickedFiles.isEmpty) {
        _stopPizzaJokes();
        if (mounted && _isParsing) setState(() => _isParsing = false);
        return;
      }
      pickedFromStorage = true;

      final paths = pickedFiles
          .map((f) => f.path)
          .whereType<String>()
          .toList();
      if (paths.isEmpty) {
        _stopPizzaJokes();
        setState(() {
          _isParsing = false;
          _error = 'Could not read the selected file path.';
        });
        return;
      }

      final token = ImportCancelToken();
      _cancelToken = token;
      if (!_isParsing) _startPizzaJokes();
      _progressNotifier.value = ParseProgress(
        stage: paths.length > 1
            ? 'Scanning ${paths.length} Takeout parts…'
            : 'Opening Takeout archive…',
        detail: 'All processing runs locally on your phone',
        progress: 0.05,
      );
      if (!_isParsing) setState(() => _isParsing = true);

      final dataset = await importTakeoutFiles(
        paths,
        cancelToken: token,
        onProgress: (p) {
          if (mounted) _progressNotifier.value = p;
        },
      );

      // Free multi-GB cached picker copies immediately now that dataset is in RAM
      pickedFromStorage = false;
      FilePicker.clearTemporaryFiles().catchError((_) {});

      _cancelToken = null;
      _stopPizzaJokes();
      if (!mounted) return;
      setState(() => _isParsing = false);

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WrappedStoryScreen(dataset: dataset),
        ),
      );
    } on ImportCancelledException {
      _cancelToken = null;
      _stopPizzaJokes();
      if (mounted) setState(() => _isParsing = false);
    } catch (e) {
      _cancelToken = null;
      _stopPizzaJokes();
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      // Free multi-GB cached picker copies after import so phone storage stays clean
      if (pickedFromStorage) {
        FilePicker.clearTemporaryFiles().catchError((_) {});
      }
    }
  }

  Future<void> _openDemo() async {
    final demo = generateDemoDataset();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WrappedStoryScreen(dataset: demo, isDemo: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = kSharePalettes.first;

    return Scaffold(
      backgroundColor: const Color(0xFF090910),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Rich background
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: palette.bgColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Positioned(
            top: -110,
            right: -90,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [palette.orb2, Colors.transparent]),
              ),
            ),
          ),
          Positioned(
            bottom: -120,
            left: -90,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [palette.orb1, Colors.transparent]),
              ),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Privacy Shield Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00F5D4).withAlpha(36),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFF00F5D4).withAlpha(115)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_user_rounded, color: Color(0xFF00F5D4), size: 15),
                        SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            '100% ON-DEVICE · ZERO INTERNET PERMISSION',
                            style: TextStyle(
                              color: Color(0xFF00F5D4),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.asset(
                          'assets/icon_runner.png',
                          width: 68,
                          height: 68,
                          cacheWidth: 204,
                          cacheHeight: 204,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Text(
                          'Health\nWrapped.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 44,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -1.8,
                            height: 0.98,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Turn your Google Health Takeout into a bold, Spotify Wrapped-style year in review — ready to share to Instagram Stories.',
                    style: TextStyle(
                      color: palette.textMuted,
                      fontSize: 16,
                      height: 1.48,
                    ),
                  ),
                  const SizedBox(height: 26),

                  // Primary Import Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(18),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white.withAlpha(41)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.folder_zip_rounded, color: Color(0xFFC8FF00), size: 28),
                            SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Import Takeout Archive',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    'Select 1 or more .zip parts, .csv, .json, .tcx, or .db',
                                    style: TextStyle(color: Colors.white60, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _FormatChip('Google Health Takeout'),
                            _FormatChip('Google Fit Takeout'),
                            _FormatChip('Fitbit Takeout'),
                            _FormatChip('Health Connect .zip'),
                          ],
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: _isParsing ? null : _pickAndImportFiles,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFC8FF00),
                            foregroundColor: const Color(0xFF0B061F),
                            minimumSize: const Size.fromHeight(54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                          icon: const Icon(Icons.upload_file_rounded, size: 20),
                          label: const Text(
                            'Choose Takeout File',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _isParsing ? null : _openDemo,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                          label: const Text(
                            'Preview with Demo Data',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF4D6D).withAlpha(41),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFFF4D6D).withAlpha(128)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Color(0xFFFF4D6D)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(color: Colors.white, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 22),

                  // Expandable How-To Guide
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: Material(
                      color: Colors.white.withAlpha(13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: const BorderSide(color: Colors.white12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: const ExpansionTile(
                        iconColor: Colors.white70,
                        collapsedIconColor: Colors.white70,
                        title: Text(
                          'How to get your Google Health Takeout',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          _HowToStep(
                            num: '1',
                            title: 'Google Health, Fit, or Fitbit Takeout',
                            body:
                                'Visit takeout.google.com, click "Deselect all", check Google Health, Fit, and/or Fitbit, and export as a .zip file to your phone.',
                          ),
                          SizedBox(height: 10),
                          _HowToStep(
                            num: '2',
                            title: 'Or Android Health Connect Backup',
                            body:
                                'Open Android Settings → Health Connect → Manage data → Backup & restore → Export data (.zip).',
                          ),
                          SizedBox(height: 10),
                          _HowToStep(
                            num: '3',
                            title: 'Open right here — 100% offline',
                            body:
                                'Pick your .zip above (long-press to select multiple Takeout parts at once). Your data never leaves your phone until you tap Share.',
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      'Health Wrapped · $_revLabel',
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Live multi-core parsing overlay (isolated ValueListenableBuilders avoid rebuilding HomeScreen)
          if (_isParsing)
            Container(
              color: Colors.black.withAlpha(218),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(28),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF131424),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🍕', style: TextStyle(fontSize: 40)),
                    const SizedBox(height: 14),
                    ValueListenableBuilder<ParseProgress>(
                      valueListenable: _progressNotifier,
                      builder: (_, progress, __) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            progress.stage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (progress.detail.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              progress.detail,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFF00F5D4),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: progress.progress > 0 ? progress.progress : null,
                              minHeight: 8,
                              backgroundColor: Colors.white12,
                              valueColor: const AlwaysStoppedAnimation(Color(0xFFC8FF00)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _jokeIndexNotifier,
                        builder: (_, jokeIdx, __) => AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: Text(
                            _kPizzaJokes[jokeIdx],
                            key: ValueKey(jokeIdx),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              height: 1.38,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextButton.icon(
                      onPressed: _cancelImport,
                      style: TextButton.styleFrom(foregroundColor: Colors.white54),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Cancel', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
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

class _FormatChip extends StatelessWidget {
  const _FormatChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _HowToStep extends StatelessWidget {
  const _HowToStep({required this.num, required this.title, required this.body});
  final String num;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: Color(0xFFC8FF00),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            num,
            style: const TextStyle(
              color: Color(0xFF0B061F),
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: const TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
