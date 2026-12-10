package io.chaldeaprjkt.boorusphere

import NativeDownloader
import NativeDownloaderCallback
import android.view.KeyEvent
import io.chaldeaprjkt.boorusphere.downloader.NativeDownloaderBridge
import io.chaldeaprjkt.boorusphere.downloader.NativeDownloaderImpl
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// FlutterFragmentActivity, not FlutterActivity: the biometric prompt is a
// fragment, and it cannot be shown from a plain activity.
class MainActivity : FlutterFragmentActivity() {
    private var downloaderCallback: NativeDownloaderCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val messenger = flutterEngine.dartExecutor.binaryMessenger
        AppEnv.setUp(messenger, AndroidAppEnv(this))
        StorageUtil.setUp(messenger, AndroidStorageUtil(this))
        SecureScreen.setUp(messenger, this)
        SystemBars.setUp(messenger, this)
        VolumeKeys.setUp(messenger)
        PinKdf.setUp(messenger)
        NativeDownloader.setUp(messenger, NativeDownloaderImpl(this))
        val callback = NativeDownloaderCallback(messenger)
        downloaderCallback = callback
        NativeDownloaderBridge.setCallback(callback)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        VolumeKeys.cleanUp()
        SecureScreen.cleanUp()
        SystemBars.cleanUp()
        NativeDownloaderBridge.clearCallback(downloaderCallback)
        downloaderCallback = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (VolumeKeys.handleKeyDown(keyCode)) return true
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
        if (VolumeKeys.handleKeyUp(keyCode)) return true
        return super.onKeyUp(keyCode, event)
    }
}
