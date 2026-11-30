package cn.sakuralovesmile.mediaplayer

import android.app.PictureInPictureParams
import android.os.Build
import android.util.Rational
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var watchStreams: WatchMediaStreams? = null
    private var systemUiChannel: MethodChannel? = null

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        systemUiChannel?.setMethodCallHandler(null)
        systemUiChannel = null
        watchStreams?.close()
        watchStreams = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        watchStreams = WatchMediaStreams(flutterEngine.dartExecutor.binaryMessenger)
        // S18: Android picture-in-picture. The Dart side lives in
        // core/device/pip.dart (MethodChannelPipController); the manifest
        // declares supportsPictureInPicture and the configChanges keep the
        // activity (and playback) alive across the PIP transition.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enterPip" -> result.success(enterPip())
                    else -> result.notImplemented()
                }
            }
        systemUiChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SYSTEM_UI_CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "setImmersive" -> {
                        applyPlayerImmersive(call.arguments as? Boolean ?: false)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /// Flutter ignores SystemUiMode on targetSdk 36; apply the same immersive
    /// request directly so landscape playback still hides both system bars.
    private fun applyPlayerImmersive(immersive: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val controller = window.insetsController
            if (controller != null) {
                val types = WindowInsets.Type.statusBars() or
                    WindowInsets.Type.navigationBars()
                if (immersive) {
                    controller.hide(types)
                    controller.systemBarsBehavior =
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                } else {
                    controller.show(types)
                    controller.systemBarsBehavior =
                        WindowInsetsController.BEHAVIOR_DEFAULT
                }
                return
            }
        }
        @Suppress("DEPRECATION")
        val flags = if (immersive) {
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
        } else {
            0
        }
        window.decorView.systemUiVisibility = flags
    }

    /// Enters PIP with a 16:9 window. Returns false below API 26 or when the
    /// system refuses the request; playback is never paused here.
    private fun enterPip(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(16, 9))
                .build()
            enterPictureInPictureMode(params)
        } catch (_: IllegalStateException) {
            // e.g. PIP disabled for this activity or the device is in a state
            // that forbids it; the player keeps running full-screen.
            false
        }
    }

    companion object {
        private const val PIP_CHANNEL = "media_player/pip"
        private const val SYSTEM_UI_CHANNEL = "media_player/system_ui"
    }
}