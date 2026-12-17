package com.iebb.cineplay

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt

class CineplayPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val messenger = binding.binaryMessenger
        channel = MethodChannel(
            messenger, "cineplay/thumbnail",
            io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "saveThumbnailToBytes") {
            result.notImplemented()
            return
        }
        val bytes = try {
            extract(call)
        } catch (_: Exception) {
            null // Missing codecs and inaccessible files are ordinary preview misses.
        }
        result.success(bytes)
    }

    private fun extract(call: MethodCall): ByteArray? {
        val path = call.argument<String>("srcFile") ?: return null
        val width = call.argument<Int>("width") ?: return null
        val height = call.argument<Int>("height") ?: return null
        if (width <= 0 || height <= 0) return null
        val at = call.argument<Number>("atUs")?.toLong() ?: 0L
        val quality = call.argument<Int>("quality") ?: 72
        val video = MediaMetadataRetriever()
        val frame = try {
            if (call.argument<Boolean>("srcFileUri") == true) {
                video.setDataSource(path, emptyMap<String, String>())
            } else {
                video.setDataSource(path)
            }
            val sync = MediaMetadataRetriever.OPTION_CLOSEST_SYNC
            if (Build.VERSION.SDK_INT >= 27) {
                video.getScaledFrameAtTime(at, sync, width, height)
            } else {
                video.getFrameAtTime(at, sync)
            }
        } finally {
            video.release()
        } ?: return null
        val scale = minOf(width.toDouble() / frame.width, height.toDouble() / frame.height, 1.0)
        val thumbnail = if (scale == 1.0) frame else Bitmap.createScaledBitmap(
            frame, (frame.width * scale).roundToInt().coerceAtLeast(1),
            (frame.height * scale).roundToInt().coerceAtLeast(1), true
        )
        try {
            val buffer = ByteArrayOutputStream()
            if (!thumbnail.compress(Bitmap.CompressFormat.JPEG, quality, buffer)) return null
            return buffer.toByteArray()
        } finally {
            if (thumbnail !== frame) thumbnail.recycle()
            frame.recycle()
        }
    }
}
