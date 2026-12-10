package io.chaldeaprjkt.boorusphere

import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Controls system bar visibility using WindowInsetsControllerCompat.
 *
 * On Android 15+ (targetSdk 36), SystemChrome.setEnabledSystemUIMode(immersive)
 * falls back to deprecated flags that the system ignores under enforced
 * edge-to-edge mode. Using WindowInsetsControllerCompat directly hides and
 * restores the status and navigation bars reliably.
 */
object SystemBars {
    private const val channel = "io.chaldeaprjkt.boorusphere/system_bars"

    private var channelHandler: MethodChannel? = null

    fun setUp(messenger: BinaryMessenger, activity: FlutterFragmentActivity) {
        val methodChannel = MethodChannel(messenger, channel)
        channelHandler = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
            if (call.method != "setFullscreen") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val enabled = call.argument<Boolean>("enabled") ?: false
            activity.runOnUiThread {
                val window = activity.window
                val controller = WindowCompat.getInsetsController(window, window.decorView)
                controller.systemBarsBehavior =
                    WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                if (enabled) {
                    controller.hide(WindowInsetsCompat.Type.systemBars())
                } else {
                    controller.show(WindowInsetsCompat.Type.systemBars())
                }
            }
            result.success(null)
        }
    }

    fun cleanUp() {
        channelHandler?.setMethodCallHandler(null)
        channelHandler = null
    }
}
