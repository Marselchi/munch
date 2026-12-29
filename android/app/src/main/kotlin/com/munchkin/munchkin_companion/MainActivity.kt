package com.munchkin.munchkin_companion

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val networkChannelName = "com.munchkin.munchkin_companion/network"
    private val ocrChannelName = "com.munchkin.munchkin_companion/ocr_preprocess"
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, networkChannelName).setMethodCallHandler { call, result ->
            val connectivityManager = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            if (connectivityManager == null) {
                result.error("UNAVAILABLE", "ConnectivityManager not available", null)
                return@setMethodCallHandler
            }

            when (call.method) {
                "bindToPhysicalWifi" -> {
                    try {
                        unbindCurrentNetwork(connectivityManager)

                        val request = NetworkRequest.Builder()
                            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                            .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                            .build()

                        val callback = object : ConnectivityManager.NetworkCallback() {
                            override fun onAvailable(network: Network) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                    connectivityManager.bindProcessToNetwork(network)
                                } else {
                                    @Suppress("DEPRECATION")
                                    ConnectivityManager.setProcessDefaultNetwork(network)
                                }
                            }

                            override fun onLost(network: Network) {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                    connectivityManager.bindProcessToNetwork(null)
                                } else {
                                    @Suppress("DEPRECATION")
                                    ConnectivityManager.setProcessDefaultNetwork(null)
                                }
                            }
                        }

                        networkCallback = callback
                        connectivityManager.requestNetwork(request, callback)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }

                "unbindFromNetwork" -> {
                    try {
                        unbindCurrentNetwork(connectivityManager)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }

                "isVpnActive" -> {
                    try {
                        var isVpn = false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val activeNetwork = connectivityManager.activeNetwork
                            val caps = connectivityManager.getNetworkCapabilities(activeNetwork)
                            isVpn = caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true
                        }
                        result.success(isVpn)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ocrChannelName).setMethodCallHandler { call, result ->
            if (call.method != "prepareCardImage") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val path = call.argument<String>("path")
            if (path.isNullOrBlank()) {
                result.error("INVALID_ARGUMENT", "Image path is empty", null)
                return@setMethodCallHandler
            }

            val extraQuarterTurns = call.argument<Int>("quarterTurns") ?: 0
            val cropTop = (call.argument<Double>("cropTop") ?: 0.0).coerceIn(0.0, 0.9)
            val cropBottom = (call.argument<Double>("cropBottom") ?: 1.0).coerceIn(cropTop + 0.05, 1.0)
            val cropLeft = (call.argument<Double>("cropLeft") ?: 0.0).coerceIn(0.0, 0.9)
            val cropRight = (call.argument<Double>("cropRight") ?: 1.0).coerceIn(cropLeft + 0.05, 1.0)
            val enhance = call.argument<Boolean>("enhance") ?: true

            Thread {
                try {
                    val outPath = prepareCardImage(
                        sourcePath = path,
                        extraQuarterTurns = extraQuarterTurns,
                        cropLeft = cropLeft,
                        cropTop = cropTop,
                        cropRight = cropRight,
                        cropBottom = cropBottom,
                        enhance = enhance
                    )
                    runOnUiThread { result.success(outPath) }
                } catch (e: Exception) {
                    runOnUiThread {
                        result.error("PREPROCESS_ERROR", e.message ?: "Preprocess failed", null)
                    }
                }
            }.start()
        }
    }

    /**
     * Fixes Android camera EXIF rotation (Tesseract's setImage(File) ignores EXIF!),
     * applies optional manual rotation & crop, scales to a crisp Tesseract-friendly
     * resolution, converts to grayscale with illumination-safe percentile contrast
     * normalization, and writes a lossless PNG.
     */
    private fun prepareCardImage(
        sourcePath: String,
        extraQuarterTurns: Int,
        cropLeft: Double,
        cropTop: Double,
        cropRight: Double,
        cropBottom: Double,
        enhance: Boolean
    ): String {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(sourcePath, bounds)
        var sampleSize = 1
        val maxRaw = max(bounds.outWidth, bounds.outHeight)
        while (maxRaw / sampleSize > 2600) {
            sampleSize *= 2
        }

        val opts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        var bitmap = BitmapFactory.decodeFile(sourcePath, opts)
            ?: throw IllegalStateException("Cannot decode image: $sourcePath")

        // Bake EXIF orientation + optional user rotation into upright pixels.
        val matrix = Matrix()
        try {
            val exif = ExifInterface(sourcePath)
            when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.preScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.preScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.preScale(-1f, 1f)
                    matrix.postRotate(90f)
                }
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.preScale(-1f, 1f)
                    matrix.postRotate(270f)
                }
            }
        } catch (_: Exception) {}

        val turns = ((extraQuarterTurns % 4) + 4) % 4
        if (turns != 0) {
            matrix.postRotate((turns * 90).toFloat())
        }

        if (!matrix.isIdentity) {
            val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            if (rotated !== bitmap) {
                bitmap.recycle()
                bitmap = rotated
            }
        }

        // Crop selected region (strips card border / cartoon art).
        val x0 = (bitmap.width * cropLeft).roundToInt().coerceIn(0, bitmap.width - 1)
        val y0 = (bitmap.height * cropTop).roundToInt().coerceIn(0, bitmap.height - 1)
        val cw = (bitmap.width * (cropRight - cropLeft)).roundToInt().coerceIn(1, bitmap.width - x0)
        val ch = (bitmap.height * (cropBottom - cropTop)).roundToInt().coerceIn(1, bitmap.height - y0)
        if (x0 != 0 || y0 != 0 || cw != bitmap.width || ch != bitmap.height) {
            val cropped = Bitmap.createBitmap(bitmap, x0, y0, cw, ch)
            if (cropped !== bitmap) {
                bitmap.recycle()
                bitmap = cropped
            }
        }

        // Resize longest edge into [1200, 1800] range for clean glyph size without bloat.
        val maxSide = max(bitmap.width, bitmap.height)
        if (maxSide > 1800 || maxSide < 900) {
            val targetMax = if (maxSide > 1800) 1800f else 1200f
            val scale = targetMax / maxSide.toFloat()
            val tw = max(1, (bitmap.width * scale).roundToInt())
            val th = max(1, (bitmap.height * scale).roundToInt())
            val scaled = Bitmap.createScaledBitmap(bitmap, tw, th, true)
            if (scaled !== bitmap) {
                bitmap.recycle()
                bitmap = scaled
            }
        }

        if (enhance) {
            val enhanced = normalizeGrayscaleContrast(bitmap)
            if (enhanced !== bitmap) {
                bitmap.recycle()
                bitmap = enhanced
            }
        }

        val outFile = File(cacheDir, if (enhance) "ocr_prepared.png" else "ocr_preview.jpg")
        FileOutputStream(outFile).use { fos ->
            if (enhance) {
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, fos)
            } else {
                bitmap.compress(Bitmap.CompressFormat.JPEG, 90, fos)
            }
        }
        bitmap.recycle()
        return outFile.absolutePath
    }

    /**
     * Converts a warm/dim card photo to high-contrast grayscale using a local
     * coarse background estimate (handles uneven shadows and yellow card tint)
     * plus percentile contrast stretch.
     */
    private fun normalizeGrayscaleContrast(src: Bitmap): Bitmap {
        val w = src.width
        val h = src.height
        val pixels = IntArray(w * h)
        src.getPixels(pixels, 0, w, 0, 0, w, h)

        val gray = IntArray(w * h)
        for (i in pixels.indices) {
            val p = pixels[i]
            val r = (p shr 16) and 0xFF
            val g = (p shr 8) and 0xFF
            val b = p and 0xFF
            // Slightly weight green/red so blue display headers (e.g. ЭКЗОТ) stay dark!
            gray[i] = ((r * 35 + g * 45 + b * 20) / 100).coerceIn(0, 255)
        }

        // Coarse illumination grid (cells wider than thick display strokes so bold
        // headers like ЭКЗОТ don't get hollowed out), interpolated bilinearly below.
        val gridW = min(w, 16)
        val gridH = max(1, (gridW * h) / max(1, w))
        val bg = IntArray(gridW * gridH)
        for (gy in 0 until gridH) {
            val yStart = (gy * h) / gridH
            val yEnd = max(yStart + 1, ((gy + 1) * h) / gridH)
            for (gx in 0 until gridW) {
                val xStart = (gx * w) / gridW
                val xEnd = max(xStart + 1, ((gx + 1) * w) / gridW)
                // Track bright paper pixels (85th-percentile proxy) rather than dark ink.
                var peak = 0
                var sum = 0
                var count = 0
                val sy = max(1, (yEnd - yStart) / 6)
                val sx = max(1, (xEnd - xStart) / 6)
                var y = yStart
                while (y < yEnd) {
                    var x = xStart
                    while (x < xEnd) {
                        val v = gray[y * w + x]
                        if (v > peak) peak = v
                        sum += v
                        count++
                        x += sx
                    }
                    y += sy
                }
                val mean = if (count > 0) sum / count else 200
                bg[gy * gridW + gx] = max(mean, (peak * 3 + mean) / 4)
            }
        }

        // Bilinearly normalize against local paper brightness (zero blocky seams).
        val norm = IntArray(w * h)
        val hist = IntArray(256)
        val scaleX = (gridW - 1).toFloat() / max(1, w - 1).toFloat()
        val scaleY = (gridH - 1).toFloat() / max(1, h - 1).toFloat()
        for (y in 0 until h) {
            val fy = y * scaleY
            val y0 = fy.toInt().coerceIn(0, gridH - 1)
            val y1 = min(gridH - 1, y0 + 1)
            val wy = fy - y0
            val row = y * w
            val bgRow0 = y0 * gridW
            val bgRow1 = y1 * gridW
            for (x in 0 until w) {
                val fx = x * scaleX
                val x0 = fx.toInt().coerceIn(0, gridW - 1)
                val x1 = min(gridW - 1, x0 + 1)
                val wx = fx - x0
                val top = bg[bgRow0 + x0] * (1f - wx) + bg[bgRow0 + x1] * wx
                val bot = bg[bgRow1 + x0] * (1f - wx) + bg[bgRow1 + x1] * wx
                val bVal = max(40f, top * (1f - wy) + bot * wy)
                val v = ((gray[row + x] * 245f) / bVal).roundToInt().coerceIn(0, 255)
                norm[row + x] = v
                hist[v]++
            }
        }

        // Stretch dynamic range from 2nd..92nd percentile so ink is crisp black and background is white.
        val total = w * h
        var cum = 0
        var low = 0
        var high = 255
        var foundLow = false
        for (i in 0..255) {
            cum += hist[i]
            if (!foundLow && cum >= total * 2 / 100) {
                low = i
                foundLow = true
            }
            if (cum >= total * 88 / 100) {
                high = i
                break
            }
        }
        val safeLow = min(low, 140)
        val safeHigh = max(high, 190)
        val span = max(25, safeHigh - safeLow)

        val outPixels = IntArray(w * h)
        for (i in norm.indices) {
            val stretched = (((norm[i] - safeLow) * 255) / span).coerceIn(0, 255)
            // Soft S-curve around midtone pushes faint paper noise to 255 and sharpens ink edges.
            val v = if (stretched > 205) 255 else if (stretched < 65) 0 else ((stretched - 65) * 255) / 140
            outPixels[i] = (0xFF shl 24) or (v shl 16) or (v shl 8) or v
        }

        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        out.setPixels(outPixels, 0, w, 0, 0, w, h)
        return out
    }

    private fun unbindCurrentNetwork(connectivityManager: ConnectivityManager) {
        try {
            networkCallback?.let {
                connectivityManager.unregisterNetworkCallback(it)
            }
        } catch (_: Exception) {}
        networkCallback = null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            connectivityManager.bindProcessToNetwork(null)
        } else {
            @Suppress("DEPRECATION")
            ConnectivityManager.setProcessDefaultNetwork(null)
        }
    }

    override fun onDestroy() {
        val connectivityManager = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        connectivityManager?.let { unbindCurrentNetwork(it) }
        super.onDestroy()
    }
}
