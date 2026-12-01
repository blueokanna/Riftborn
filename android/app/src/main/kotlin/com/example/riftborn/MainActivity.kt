package com.example.riftborn

import android.os.Build
import android.view.Display
import android.view.Surface
import android.view.SurfaceHolder
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterSurfaceView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var displayChannel: MethodChannel? = null
    private var requestedHz: Float? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        displayChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "riftborn/display")
        displayChannel?.setMethodCallHandler { call, result ->
            if (call.method == "read") {
                val display = currentDisplay()
                result.success(
                    mapOf(
                        "displayHz" to display?.mode?.refreshRate?.toDouble(),
                        "applicationHz" to display?.refreshRate?.toDouble(),
                        "requestedHz" to requestedHz?.toDouble(),
                    ),
                )
            } else {
                result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        displayChannel?.setMethodCallHandler(null)
        displayChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        val mode = currentDisplay()?.let(::fastestAtCurrentResolution) ?: return
        requestWindowRate(mode)
    }

    override fun onFlutterSurfaceViewCreated(flutterSurfaceView: FlutterSurfaceView) {
        super.onFlutterSurfaceViewCreated(flutterSurfaceView)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return

        flutterSurfaceView.holder.addCallback(object : SurfaceHolder.Callback {
            override fun surfaceCreated(holder: SurfaceHolder) = requestRate(holder)

            override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) =
                requestRate(holder)

            override fun surfaceDestroyed(holder: SurfaceHolder) {
                requestedHz = null
            }

            private fun requestRate(holder: SurfaceHolder) {
                val display = flutterSurfaceView.display ?: return
                val surface = holder.surface
                if (!surface.isValid) return
                val mode = fastestAtCurrentResolution(display)
                val hz = mode.refreshRate
                requestWindowRate(mode)

                // Let Android arbitrate this request with the user's display and power settings.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    surface.setFrameRate(
                        hz,
                        Surface.FRAME_RATE_COMPATIBILITY_DEFAULT,
                        Surface.CHANGE_FRAME_RATE_ONLY_IF_SEAMLESS,
                    )
                } else {
                    surface.setFrameRate(hz, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
                    flutterSurfaceView.requestedFrameRate = hz
                }
            }
        })
    }

    private fun requestWindowRate(mode: Display.Mode) {
        val attributes = window.attributes
        // The mode preserves resolution and expresses the refresh-rate vote for the window.
        if (attributes.preferredDisplayModeId != mode.modeId) {
            attributes.preferredDisplayModeId = mode.modeId
            window.attributes = attributes
        }
        requestedHz = mode.refreshRate
    }

    @Suppress("DEPRECATION")
    private fun currentDisplay(): Display? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else windowManager.defaultDisplay

    private fun fastestAtCurrentResolution(display: Display): Display.Mode {
        val current = display.mode
        return display.supportedModes
            .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
            .maxByOrNull { it.refreshRate } ?: current
    }
}
