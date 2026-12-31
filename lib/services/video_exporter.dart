import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// Encodes a deterministic animated Flutter widget inside a [RepaintBoundary]
/// into a crisp 1080×1920 H.264 MP4 video completely on-device using Android's
/// hardware `MediaCodec` + `MediaMuxer` via platform channel.
class OnDeviceVideoExporter {
  static const MethodChannel _channel = MethodChannel('com.healthwrapped.app/video_encoder');

  /// Renders [totalFrames] frames of [repaintKey] while stepping [progressNotifier]
  /// from `0.0` to `1.0`, encoding each raw RGBA frame straight into [outputPath].
  static Future<File> exportStoryCardMp4({
    required GlobalKey repaintKey,
    required ValueNotifier<double> progressNotifier,
    required String fileTag,
    int fps = 24,
    int totalFrames = 96, // 4.0 seconds @ 24 fps
    double capturePixelRatio = 2.0, // 720×1280 RGBA capture -> crisp 1080×1920 H.264 output
    void Function(int frameDone, int totalFrames)? onProgress,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final outPath = '${tempDir.path}/health_wrapped_${fileTag}_$ts.mp4';

    await _channel.invokeMethod<bool>('start', {
      'path': outPath,
      'width': 1080,
      'height': 1920,
      'fps': fps,
      'bitrate': 6000000,
    });

    try {
      for (var i = 0; i < totalFrames; i++) {
        // Hold the final completed state cleanly for the last ~0.4s
        final t = (i / (totalFrames - 1)).clamp(0.0, 1.0);
        progressNotifier.value = t;

        // Wait for Flutter to paint the updated frame
        await _waitForNextFrame();

        final boundary = repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary == null) {
          throw Exception('Story card preview closed during video export.');
        }

        final ui.Image image = await boundary.toImage(pixelRatio: capturePixelRatio);
        final srcWidth = image.width;
        final srcHeight = image.height;
        final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        if (byteData == null) {
          throw Exception('Failed to capture RGBA frame $i.');
        }

        final rgbaBytes = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );

        await _channel.invokeMethod<bool>('addFrame', {
          'rgba': rgbaBytes,
          'srcWidth': srcWidth,
          'srcHeight': srcHeight,
        });

        onProgress?.call(i + 1, totalFrames);
      }

      await _channel.invokeMethod<bool>('finish');
      return File(outPath);
    } catch (_) {
      try {
        await _channel.invokeMethod<bool>('abort');
      } catch (_) {}
      rethrow;
    }
  }

  static Future<void> _waitForNextFrame() {
    final binding = SchedulerBinding.instance;
    binding.scheduleFrame();
    return binding.endOfFrame;
  }
}
