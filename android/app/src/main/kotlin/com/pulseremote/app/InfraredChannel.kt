package com.pulseremote.app

import android.content.Context
import android.hardware.ConsumerIrManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

private const val LG_IR_FREQUENCY = 38_000
private const val NEC_BIT_MARK = 560

internal fun registerInfraredChannel(context: Context, messenger: BinaryMessenger): MethodChannel {
    return MethodChannel(
        messenger,
        "com.pulseremote.app/infrared",
        StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    ).also { channel ->
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasEmitter" -> {
                    val supported = try {
                        findLgEmitter(context) != null
                    } catch (_: RuntimeException) {
                        result.error("check_failed", "Could not check the infrared transmitter.", null)
                        return@setMethodCallHandler
                    }
                    result.success(supported)
                }
                "transmit" -> transmitLgCommand(context, call.arguments, result)
                else -> result.notImplemented()
            }
        }
    }
}

private fun findLgEmitter(context: Context): ConsumerIrManager? {
    val manager = context.getSystemService(ConsumerIrManager::class.java) ?: return null
    if (!manager.hasIrEmitter()) return null
    val frequencies = checkNotNull(manager.carrierFrequencies)
    return manager.takeIf {
        frequencies.any { range -> LG_IR_FREQUENCY in range.minFrequency..range.maxFrequency }
    }
}

private fun transmitLgCommand(context: Context, arguments: Any?, result: MethodChannel.Result) {
    val command = when (arguments) {
        is Int -> arguments.toLong()
        is Long -> arguments
        else -> -1L
    }
    if (command !in 0L..255L) {
        result.error("invalid_args", "Expected an integer command from 0 to 255.", null)
        return
    }

    val transmitted = try {
        val manager = findLgEmitter(context)
        manager?.transmit(LG_IR_FREQUENCY, lgNecPattern(command.toInt()))
        manager != null
    } catch (_: RuntimeException) {
        result.error("transmit_failed", "Could not transmit the infrared command.", null)
        return
    }
    if (transmitted) {
        result.success(null)
    } else {
        result.error("unsupported", "A 38 kHz infrared emitter is unavailable.", null)
    }
}

internal fun lgNecPattern(command: Int): IntArray {
    val bytes = intArrayOf(0x04, 0xFB, command, command xor 0xFF)
    val pattern = IntArray(2 + bytes.size * 8 * 2 + 1)
    pattern[0] = 9000
    pattern[1] = 4500
    var index = 2
    for (byte in bytes) {
        for (bit in 0 until 8) {
            pattern[index++] = NEC_BIT_MARK
            pattern[index++] = if (((byte shr bit) and 1) == 1) 1690 else 560
        }
    }
    pattern[index] = NEC_BIT_MARK
    return pattern
}
