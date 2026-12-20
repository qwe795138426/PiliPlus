package com.example.piliplus

import android.content.Intent

/** Some launchers restore the previous task's download URI after an update. */
internal object StartupIntent {
    private const val REBUILD_TASK = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK

    fun normalize(intent: Intent): Intent {
        // Keep the explicit SHORTCUT action and ordinary VIEW deep links intact.
        if (intent.action != Intent.ACTION_VIEW ||
            (intent.flags and REBUILD_TASK) != REBUILD_TASK ||
            intent.dataString != "bilibili://download"
        ) return intent

        return Intent(intent).apply {
            action = Intent.ACTION_MAIN
            data = null
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
    }
}
