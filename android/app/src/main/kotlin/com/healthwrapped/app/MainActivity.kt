package com.healthwrapped.app

import android.content.ContentValues
import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.Rect
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.Surface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val galleryChannel = "com.healthwrapped.app/gallery"
    private val appInfoChannel = "com.healthwrapped.app/app_info"
    private val videoEncoderChannel = "com.healthwrapped.app/video_encoder"

    private val encoderExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeEncoder: Mp4SurfaceEncoder? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, appInfoChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "getAppVersion") {
                    try {
                        val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(
                                packageName,
                                android.content.pm.PackageManager.PackageInfoFlags.of(0)
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        val versionName = pkgInfo.versionName ?: "1.0.0"
                        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            pkgInfo.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            pkgInfo.versionCode.toLong()
                        }
                        result.success("v$versionName (rev $versionCode)")
                    } catch (e: Exception) {
                        result.success(null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, galleryChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImage" -> {
                        val path = call.argument<String>("path")
                        val album = call.argument<String>("album") ?: "Health Wrapped"
                        if (path == null) {
                            result.error("INVALID_ARGS", "Missing image path", null)
                            return@setMethodCallHandler
                        }
                        try {
                            saveMediaToGallery(File(path), album, isVideo = false)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SAVE_FAILED", e.message ?: "Failed to save image", null)
                        }
                    }
                    "saveVideo" -> {
                        val path = call.argument<String>("path")
                        val album = call.argument<String>("album") ?: "Health Wrapped"
                        if (path == null) {
                            result.error("INVALID_ARGS", "Missing video path", null)
                            return@setMethodCallHandler
                        }
                        encoderExecutor.execute {
                            try {
                                saveMediaToGallery(File(path), album, isVideo = true)
                                mainHandler.post { result.success(true) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("SAVE_FAILED", e.message ?: "Failed to save video", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, videoEncoderChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val path = call.argument<String>("path")
                        val width = call.argument<Int>("width") ?: 1080
                        val height = call.argument<Int>("height") ?: 1920
                        val fps = call.argument<Int>("fps") ?: 24
                        val bitrate = call.argument<Int>("bitrate") ?: 6_000_000
                        if (path == null) {
                            result.error("INVALID_ARGS", "Missing output path", null)
                            return@setMethodCallHandler
                        }
                        encoderExecutor.execute {
                            try {
                                activeEncoder?.abort()
                                val enc = Mp4SurfaceEncoder(path, width, height, fps, bitrate)
                                enc.start()
                                activeEncoder = enc
                                mainHandler.post { result.success(true) }
                            } catch (e: Exception) {
                                activeEncoder?.abort()
                                activeEncoder = null
                                mainHandler.post {
                                    result.error("ENCODER_START_FAILED", e.message ?: "Failed to start MP4 encoder", null)
                                }
                            }
                        }
                    }
                    "addFrame" -> {
                        val rgba = call.argument<ByteArray>("rgba")
                        val srcWidth = call.argument<Int>("srcWidth") ?: 0
                        val srcHeight = call.argument<Int>("srcHeight") ?: 0
                        if (rgba == null || srcWidth <= 0 || srcHeight <= 0) {
                            result.error("INVALID_ARGS", "Invalid RGBA frame data", null)
                            return@setMethodCallHandler
                        }
                        encoderExecutor.execute {
                            try {
                                val enc = activeEncoder
                                    ?: throw IllegalStateException("Video encoder not started")
                                enc.encodeRgbaFrame(rgba, srcWidth, srcHeight)
                                mainHandler.post { result.success(true) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("ENCODE_FRAME_FAILED", e.message ?: "Failed to encode frame", null)
                                }
                            }
                        }
                    }
                    "finish" -> {
                        encoderExecutor.execute {
                            try {
                                val enc = activeEncoder
                                    ?: throw IllegalStateException("Video encoder not started")
                                enc.finish()
                                activeEncoder = null
                                mainHandler.post { result.success(true) }
                            } catch (e: Exception) {
                                activeEncoder?.abort()
                                activeEncoder = null
                                mainHandler.post {
                                    result.error("ENCODER_FINISH_FAILED", e.message ?: "Failed to finalize MP4", null)
                                }
                            }
                        }
                    }
                    "abort" -> {
                        encoderExecutor.execute {
                            activeEncoder?.abort()
                            activeEncoder = null
                            mainHandler.post { result.success(true) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        encoderExecutor.execute {
            activeEncoder?.abort()
            activeEncoder = null
        }
        encoderExecutor.shutdown()
        super.onDestroy()
    }

    private fun saveMediaToGallery(sourceFile: File, album: String, isVideo: Boolean) {
        val displayName = sourceFile.name
        val mimeType = if (isVideo) "video/mp4" else "image/png"
        val baseDir = if (isVideo) Environment.DIRECTORY_MOVIES else Environment.DIRECTORY_PICTURES

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val collection = if (isVideo) {
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            } else {
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "$baseDir/$album")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(collection, values)
                ?: throw IllegalStateException("Could not create MediaStore entry")
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    sourceFile.inputStream().use { input ->
                        input.copyTo(out)
                    }
                } ?: throw IllegalStateException("Could not open MediaStore output stream")
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
        } else {
            @Suppress("DEPRECATION")
            val mediaDir = Environment.getExternalStoragePublicDirectory(baseDir)
            val albumDir = File(mediaDir, album).apply { mkdirs() }
            val destFile = File(albumDir, displayName)
            sourceFile.copyTo(destFile, overwrite = true)
            MediaScannerConnection.scanFile(
                applicationContext,
                arrayOf(destFile.absolutePath),
                arrayOf(mimeType),
                null
            )
        }
    }
}

/**
 * Hardware-accelerated on-device H.264 MP4 encoder using Android's MediaCodec Surface input
 * + MediaMuxer. Uses Surface Canvas drawBitmap so Android handles RGBA->YUV conversion
 * consistently across all chipsets with zero external dependencies and ~0 MB APK overhead.
 */
private class Mp4SurfaceEncoder(
    private val outputPath: String,
    requestedWidth: Int,
    requestedHeight: Int,
    private val fps: Int,
    requestedBitrate: Int,
) {
    private var width: Int = requestedWidth
    private var height: Int = requestedHeight
    private var bitrate: Int = requestedBitrate
    private val frameDurationUs: Long = 1_000_000L / fps.coerceAtLeast(1)

    private var codec: MediaCodec? = null
    private var inputSurface: Surface? = null
    private var muxer: MediaMuxer? = null
    private var trackIndex: Int = -1
    private var muxerStarted: Boolean = false
    private var encodedFrameCount: Long = 0L

    private var reusableBitmap: Bitmap? = null
    private val bufferInfo = MediaCodec.BufferInfo()
    private val filterPaint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.DITHER_FLAG)

    fun start() {
        val outFile = File(outputPath)
        if (outFile.exists()) outFile.delete()

        val encoder = try {
            configureEncoder(width, height, bitrate)
        } catch (_: Exception) {
            // Graceful fallback to 720x1280 if a budget encoder rejects 1080x1920
            width = 720
            height = 1280
            bitrate = 3_500_000
            configureEncoder(width, height, bitrate)
        }
        codec = encoder
        inputSurface = encoder.createInputSurface()
        encoder.start()
        muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    }

    private fun configureEncoder(w: Int, h: Int, br: Int): MediaCodec {
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h).apply {
            setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface
            )
            setInteger(MediaFormat.KEY_BIT_RATE, br)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                setInteger(MediaFormat.KEY_MAX_B_FRAMES, 0)
            }
        }
        val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        try {
            encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            return encoder
        } catch (e: Exception) {
            encoder.release()
            throw e
        }
    }

    fun encodeRgbaFrame(rgba: ByteArray, srcWidth: Int, srcHeight: Int) {
        val surface = inputSurface ?: throw IllegalStateException("Input surface missing")
        var bmp = reusableBitmap
        if (bmp == null || bmp.width != srcWidth || bmp.height != srcHeight) {
            bmp?.recycle()
            bmp = Bitmap.createBitmap(srcWidth, srcHeight, Bitmap.Config.ARGB_8888)
            reusableBitmap = bmp
        }
        bmp.copyPixelsFromBuffer(ByteBuffer.wrap(rgba))

        val canvas = surface.lockCanvas(null)
        try {
            canvas.drawBitmap(bmp, null, Rect(0, 0, width, height), filterPaint)
        } finally {
            surface.unlockCanvasAndPost(canvas)
        }
        drainEncoder(endOfStream = false)
    }

    fun finish() {
        val encoder = codec ?: return
        encoder.signalEndOfInputStream()
        drainEncoder(endOfStream = true)
        release(deleteOutput = false)
    }

    fun abort() {
        release(deleteOutput = true)
    }

    private fun drainEncoder(endOfStream: Boolean) {
        val encoder = codec ?: return
        val m = muxer ?: return
        val timeoutUs = if (endOfStream) 10_000L else 0L

        while (true) {
            val outIndex = encoder.dequeueOutputBuffer(bufferInfo, timeoutUs)
            when {
                outIndex == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream) break
                }
                outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    if (muxerStarted) throw IllegalStateException("Muxer format changed twice")
                    trackIndex = m.addTrack(encoder.outputFormat)
                    m.start()
                    muxerStarted = true
                }
                outIndex >= 0 -> {
                    val encodedData = encoder.getOutputBuffer(outIndex)
                        ?: throw IllegalStateException("Encoder output buffer $outIndex was null")

                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                        bufferInfo.size = 0
                    }

                    if (bufferInfo.size > 0 && muxerStarted) {
                        encodedData.position(bufferInfo.offset)
                        encodedData.limit(bufferInfo.offset + bufferInfo.size)
                        // Stamp deterministic monotonic PTS so playback matches exact target FPS
                        bufferInfo.presentationTimeUs = encodedFrameCount * frameDurationUs
                        m.writeSampleData(trackIndex, encodedData, bufferInfo)
                        encodedFrameCount++
                    }

                    encoder.releaseOutputBuffer(outIndex, false)

                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        break
                    }
                }
            }
        }
    }

    private fun release(deleteOutput: Boolean) {
        try {
            codec?.stop()
        } catch (_: Exception) {
        }
        try {
            codec?.release()
        } catch (_: Exception) {
        }
        codec = null

        try {
            inputSurface?.release()
        } catch (_: Exception) {
        }
        inputSurface = null

        try {
            if (muxerStarted) muxer?.stop()
        } catch (_: Exception) {
        }
        try {
            muxer?.release()
        } catch (_: Exception) {
        }
        muxer = null
        muxerStarted = false

        try {
            reusableBitmap?.recycle()
        } catch (_: Exception) {
        }
        reusableBitmap = null

        if (deleteOutput) {
            try {
                File(outputPath).delete()
            } catch (_: Exception) {
            }
        }
    }
}
