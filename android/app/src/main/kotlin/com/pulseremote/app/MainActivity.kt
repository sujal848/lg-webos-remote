package com.pulseremote.app

import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter app and bridges hardware volume rocker keys to Dart when enabled.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val VOLUME_CHANNEL = "com.pulseremote.app/hardware_volume"
        private const val METHOD_SET_ENABLED = "setEnabled"
        private const val EVENT_VOLUME_UP = "volumeUp"
        private const val EVENT_VOLUME_DOWN = "volumeDown"
    }

    private var volumeChannel: MethodChannel? = null
    private var hardwareVolumeEnabled: Boolean = false
    private var infraredChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        infraredChannel = registerInfraredChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        volumeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VOLUME_CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    METHOD_SET_ENABLED -> {
                        val enabled = parseEnabledArgument(call.arguments)
                        if (enabled == null) {
                            result.error(
                                "INVALID_ARGS",
                                "Expected Boolean or Map containing 'enabled' Boolean.",
                                null,
                            )
                        } else {
                            hardwareVolumeEnabled = enabled
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        infraredChannel?.setMethodCallHandler(null)
        infraredChannel = null
        volumeChannel?.setMethodCallHandler(null)
        volumeChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (hardwareVolumeEnabled) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> {
                    if (event.action == KeyEvent.ACTION_DOWN) {
                        volumeChannel?.invokeMethod(EVENT_VOLUME_UP, null)
                    }
                    return true
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    if (event.action == KeyEvent.ACTION_DOWN) {
                        volumeChannel?.invokeMethod(EVENT_VOLUME_DOWN, null)
                    }
                    return true
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    private fun parseEnabledArgument(arguments: Any?): Boolean? {
        return when (arguments) {
            is Boolean -> arguments
            is Map<*, *> -> arguments["enabled"] as? Boolean
            else -> null
        }
    }
}
