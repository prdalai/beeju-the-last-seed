package com.beejugame.beeju_controller

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the `beeju/haptics` channel. Events from Dart ({t, i, s, d}) are
 * flattened into a vibration waveform: transient events become short
 * pulses, continuous events become segments; intensity maps to amplitude
 * when the motor supports amplitude control.
 */
class MainActivity : FlutterActivity() {
    private var vibrator: Vibrator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        vibrator = obtainVibrator()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "beeju/haptics")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "capabilities" -> {
                        val v = vibrator
                        val has = v != null && v.hasVibrator()
                        result.success(
                            mapOf(
                                "support" to if (has) "android" else "none",
                                "amplitude" to (has && Build.VERSION.SDK_INT >= 26 && v!!.hasAmplitudeControl()),
                                "basic" to has,
                            )
                        )
                    }
                    "play" -> {
                        @Suppress("UNCHECKED_CAST")
                        val events = call.argument<List<Map<String, Any>>>("events") ?: emptyList()
                        play(events)
                        result.success(null)
                    }
                    "stop" -> {
                        vibrator?.cancel()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onPause() {
        vibrator?.cancel()
        super.onPause()
    }

    private fun obtainVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= 31) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun num(m: Map<String, Any>, k: String): Double = (m[k] as? Number)?.toDouble() ?: 0.0

    private fun play(events: List<Map<String, Any>>) {
        val v = vibrator ?: return
        if (!v.hasVibrator() || events.isEmpty()) return

        // Build (startMs, durMs, amp) segments, then flatten to a waveform.
        data class Seg(val start: Long, val dur: Long, val amp: Int)
        val segs = events.map { e ->
            val start = (num(e, "t") * 1000).toLong()
            val d = num(e, "d")
            val i = num(e, "i").coerceIn(0.0, 1.0)
            val s = num(e, "s").coerceIn(0.0, 1.0)
            // Sharper transients are shorter; softer ones a little longer.
            val dur = if (d > 0) (d * 1000).toLong() else (14 + (1 - s) * 22).toLong()
            Seg(start, dur.coerceAtLeast(8), (i * 255).toInt().coerceIn(1, 255))
        }.sortedBy { it.start }

        val timings = ArrayList<Long>()
        val amps = ArrayList<Int>()
        var cursor = 0L
        for (seg in segs) {
            val start = maxOf(seg.start, cursor)
            if (start > cursor) {
                timings.add(start - cursor); amps.add(0)
            }
            timings.add(seg.dur); amps.add(seg.amp)
            cursor = start + seg.dur
        }

        v.cancel()
        if (Build.VERSION.SDK_INT >= 26 && v.hasAmplitudeControl()) {
            v.vibrate(VibrationEffect.createWaveform(timings.toLongArray(), amps.toIntArray(), -1))
            return
        }
        // On/off motors: alternate off/on durations (starting with off),
        // merging neighbours; very weak pulses become silence.
        val onOff = ArrayList<Long>()
        onOff.add(0L)
        var on = false
        for (k in timings.indices) {
            val wantOn = amps[k] > 40
            if (wantOn == on) {
                onOff[onOff.size - 1] = onOff[onOff.size - 1] + timings[k]
            } else {
                onOff.add(timings[k]); on = wantOn
            }
        }
        if (onOff.size < 2) return
        if (Build.VERSION.SDK_INT >= 26) {
            v.vibrate(VibrationEffect.createWaveform(onOff.toLongArray(), -1))
        } else {
            @Suppress("DEPRECATION")
            v.vibrate(onOff.toLongArray(), -1)
        }
    }
}
