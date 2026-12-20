package com.example.piliplus

import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.WindowManager.LayoutParams
import com.ryanheise.audioservice.AudioServiceActivity

class MainActivity : AudioServiceActivity() {
    private var powerMonitor: PowerMonitor? = null
    private var displayMonitor: DisplayModeMonitor? = null

    override fun onStart() {
        super.onStart()
        displayMonitor?.setForeground(true)
        flutterEngine?.let { engine ->
            powerMonitor = PowerMonitor(this, engine.dartExecutor.binaryMessenger).also { it.start() }
        }
    }

    override fun onStop() {
        displayMonitor?.setForeground(false)
        powerMonitor?.stop()
        powerMonitor = null
        super.onStop()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (AndroidHelper.isFoldable) {
            AndroidHelper.ToDart.onConfigurationChanged?.run()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        intent = StartupIntent.normalize(intent)
        super.onCreate(savedInstanceState)
        flutterEngine?.let { displayMonitor = DisplayModeMonitor(this, it.dartExecutor.binaryMessenger) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    override fun onDestroy() {
        displayMonitor?.dispose()
        displayMonitor = null
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(StartupIntent.normalize(intent))
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        AndroidHelper.ToDart.onUserLeaveHint?.run()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration?) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        AndroidHelper.isPipMode = isInPictureInPictureMode
        displayMonitor?.visibilityChanged()
    }
}
