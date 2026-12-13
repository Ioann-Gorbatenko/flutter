package com.example.flutter_application_1

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.os.Build
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.min
import kotlin.math.roundToInt

internal class PdfPageChannel(private val activity: MainActivity, messenger: BinaryMessenger) {
    private val worker = Executors.newSingleThreadExecutor()
    private val channel = MethodChannel(messenger, "accord/pdf_pages")
    private var fullscreen = false
    private var previousVisibility = 0
    private var previousBarsBehavior = 0

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "awake" -> {
                    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments == true) activity.window.addFlags(flag) else activity.window.clearFlags(flag)
                    result.success(null)
                }
                "fullscreen" -> {
                    setFullscreen(call.arguments == true)
                    result.success(null)
                }
                "pages", "render" -> {
                    val path = call.argument<String>("path")
                    val page = call.argument<Int>("page")
                    if (path == null) {
                        result.error("pdf_path", "Не указан файл PDF", null)
                    } else {
                        worker.execute {
                            try {
                                val value: Any = if (call.method == "pages") {
                                    pageRatios(path)
                                } else {
                                    render(path, requireNotNull(page))
                                }
                                activity.runOnUiThread { result.success(value) }
                            } catch (error: Exception) {
                                activity.runOnUiThread { result.error("pdf_page", error.message, null) }
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun setFullscreen(enabled: Boolean) {
        if (fullscreen == enabled) return
        fullscreen = enabled
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.window.insetsController?.let { controller ->
                if (enabled) {
                    previousBarsBehavior = controller.systemBarsBehavior
                    controller.systemBarsBehavior =
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    controller.hide(WindowInsets.Type.systemBars())
                } else {
                    controller.systemBarsBehavior = previousBarsBehavior
                    controller.show(WindowInsets.Type.systemBars())
                }
            }
        } else {
            val view = activity.window.decorView
            if (enabled) {
                previousVisibility = view.systemUiVisibility
                view.systemUiVisibility = previousVisibility or View.SYSTEM_UI_FLAG_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            } else {
                view.systemUiVisibility = previousVisibility
            }
        }
    }

    private fun <T> read(path: String, action: (PdfRenderer) -> T): T {
        val descriptor = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
        val renderer = try {
            PdfRenderer(descriptor)
        } catch (error: Exception) {
            descriptor.close()
            throw error
        }
        return renderer.use(action)
    }

    private fun pageRatios(path: String) = read(path) { renderer ->
        (0 until renderer.pageCount).map { index ->
            renderer.openPage(index).use { it.height.toDouble() / it.width }
        }
    }

    private fun render(path: String, index: Int) = read(path) { renderer ->
        renderer.openPage(index).use { page ->
            val scale = min(1700f / page.width, 2400f / page.height)
            val bitmap = Bitmap.createBitmap(
                (page.width * scale).roundToInt().coerceAtLeast(1),
                (page.height * scale).roundToInt().coerceAtLeast(1),
                Bitmap.Config.ARGB_8888
            )
            try {
                bitmap.eraseColor(Color.WHITE)
                val matrix = Matrix().apply { setScale(scale, scale) }
                page.render(bitmap, null, matrix, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                ByteArrayOutputStream().use { output ->
                    check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, output))
                    output.toByteArray()
                }
            } finally {
                bitmap.recycle()
            }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        worker.shutdownNow()
        setFullscreen(false)
        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}
