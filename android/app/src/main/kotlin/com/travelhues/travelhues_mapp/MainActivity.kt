package com.travelhues.travelhues_mapp

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.Toast
import com.google.android.gms.maps.MapView
import com.google.android.gms.maps.model.MapColorScheme
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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
