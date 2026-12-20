package com.example.piliplus

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.PowerManager
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class PowerMonitor(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "piliplus/power")
    private val power = context.getSystemService(PowerManager::class.java)
    private var cancelThermal: (() -> Unit)? = null
    private var active = false
    private var registered = false
    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = publish()
    }

    private fun snapshot(): Map<String, Int?> {
        val thermal = if (Build.VERSION.SDK_INT >= 29) {
            runCatching { power?.currentThermalStatus }.getOrNull()
        } else null
        return mapOf(
            "mode" to AndroidHelper.videoCoverMode(),
            "thermal" to thermal,
        )
    }

    private fun publish() {
        if (active) channel.invokeMethod("changed", snapshot())
    }

    fun start() {
        if (active) return
        active = true
        channel.setMethodCallHandler { call, result ->
            if (call.method == "snapshot") result.success(snapshot()) else result.notImplemented()
        }
        val filter = IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
        registered = runCatching {
            if (Build.VERSION.SDK_INT >= 33) {
                context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                context.registerReceiver(receiver, filter)
            }
        }.isSuccess
        if (Build.VERSION.SDK_INT >= 29) {
            runCatching { listenForThermalChanges() }
        }
        publish()
    }

    @RequiresApi(29)
    private fun listenForThermalChanges() {
        val manager = power ?: return
        val listener = PowerManager.OnThermalStatusChangedListener { publish() }
        manager.addThermalStatusListener(listener)
        cancelThermal = { manager.removeThermalStatusListener(listener) }
    }

    fun stop() {
        active = false
        channel.setMethodCallHandler(null)
        if (registered) context.unregisterReceiver(receiver)
        registered = false
        runCatching { cancelThermal?.invoke() }
        cancelThermal = null
    }
}
