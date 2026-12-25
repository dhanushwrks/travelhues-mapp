package com.travelhues.travelhues_mapp

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.view.View
import android.view.ViewGroup
import android.widget.Toast
import com.google.android.gms.maps.MapView
import com.google.android.gms.maps.model.MapColorScheme
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Reopened from Recents, Android hands over the old share again,
        // often without the right to read its file any more.
        val old = savedInstanceState != null ||
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (isShare(intent)) intent = if (old) plainStart() else readable(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(if (isShare(intent)) readable(intent) else intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travelhues/maps")
            .setMethodCallHandler { call, result ->
                if (call.method == "looks") {
                    paintMaps(window.decorView, call.arguments == true)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travelhues/pdf")
            .setMethodCallHandler { call, result ->
                val pdf = call.arguments as? ByteArray
                if (call.method == "pages" && pdf != null) {
                    thread {
                        val drawn = runCatching { drawPages(pdf) }
                        runOnUiThread {
                            drawn.fold({ result.success(it) }, { result.error("pdf", "Could not be drawn", null) })
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    /** The first pages of a saved ticket as pictures. The open file is only there while it is drawn. */
    private fun drawPages(pdf: ByteArray): Map<String, Any> {
        val file = File.createTempFile("ticket", ".pdf", cacheDir)
        try {
            file.writeBytes(pdf)
            ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { open ->
                PdfRenderer(open).use { doc ->
                    val pages = (0 until minOf(doc.pageCount, 15)).map { n ->
                        doc.openPage(n).use { page ->
                            val width = 1240
                            val height = (width.toLong() * page.height / page.width).coerceIn(1, 3600).toInt()
                            val picture = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                            picture.eraseColor(Color.WHITE)
                            page.render(picture, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            val out = ByteArrayOutputStream()
                            picture.compress(Bitmap.CompressFormat.PNG, 100, out)
                            picture.recycle()
                            out.toByteArray()
                        }
                    }
                    return mapOf("pages" to pages, "total" to doc.pageCount)
                }
            }
        } finally {
            file.delete()
        }
    }

    /** Google draws tiles that are still loading in white unless the map itself is dark. The maps plugin cannot say so. */
    private fun paintMaps(view: View, dark: Boolean) {
        if (view is MapView) {
            view.getMapAsync {
                it.mapColorScheme = if (dark) MapColorScheme.DARK else MapColorScheme.LIGHT
            }
        } else if (view is ViewGroup) {
            for (i in 0 until view.childCount) paintMaps(view.getChildAt(i), dark)
        }
    }

    private fun isShare(intent: Intent) = intent.action == Intent.ACTION_SEND

    /** The share plugin crashes the app on a file it cannot open, so that is checked first. */
    private fun readable(intent: Intent): Intent = try {
        @Suppress("DEPRECATION")
        val file = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        if (file != null) contentResolver.openInputStream(file)!!.close()
        intent
    } catch (_: Exception) {
        Toast.makeText(this, "That file could not be opened. Try saving it first.", Toast.LENGTH_LONG).show()
        plainStart()
    }

    private fun plainStart() = Intent(this, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
}
