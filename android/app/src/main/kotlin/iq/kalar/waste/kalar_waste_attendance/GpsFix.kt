package iq.kalar.waste.kalar_waste_attendance

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 🛰 شوێن لە خودی GPS ـەوە، نەک لە تاوەری مۆبایل.
 *
 * geolocator بۆ «شوێنی ئێستا» یەکەم وەڵام وەردەگرێت و یەکسەر GPS دەکوژێنێتەوە. ئەو وەڵامە زۆرجار هی
 * تاوەرە (±١٠٠ مەتر)، و GPS کاتی دۆزینەوەی ساتەلایتەکانی پێ نادرێت. لێرە GPS بەردەوام کار دەکات تا
 * شوێنێکی ورد دێت یان کاتەکە تەواو دەبێت، ئینجا دەکوژێتەوە. (لای Dart: best_fix.dart)
 */
class GpsFix(private val context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "kalar/gps")
    private val readings = mutableSetOf<Reading>()

    init {
        channel.setMethodCallHandler(this)
    }

    /** ئەپەکە دادەخرێت: با GPS بە هەڵکراوی نەمێنێتەوە */
    fun dispose() {
        channel.setMethodCallHandler(null)
        readings.toList().forEach { it.finish() }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "read") {
            result.notImplemented()
            return
        }
        val ms = call.argument<Number>("ms")!!.toLong().coerceIn(1_000L, 60_000L)
        Reading(result, call.argument<Number>("enough")!!.toFloat()).start(ms)
    }

    /** خوێندنەوەیەک: وردترین شوێن لە ماوەکەیدا؛ null = GPS هیچی نەدۆزیەوە */
    private inner class Reading(private val result: MethodChannel.Result, private val enough: Float) :
        LocationListener, Runnable {
        private val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        private val main = Handler(Looper.getMainLooper())
        private var best: Location? = null
        private var done = false

        fun start(ms: Long) {
            readings += this
            main.postDelayed(this, ms)
            try {
                // تەنها مۆڵەتی «نزیکەیی» یان لۆکەیشنی کوژاوە: چاوەڕوانی سوودی نییە
                val exact = context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                if (exact == PackageManager.PERMISSION_GRANTED && manager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                    manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1_000L, 0f, this, Looper.getMainLooper())
                } else {
                    finish()
                }
            } catch (e: Exception) { // مۆبایلێکی بێ GPS، یان مۆڵەتەکە لەم ساتەدا لابرا
                finish()
            }
        }

        override fun onLocationChanged(location: Location) {
            val age = SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos
            if (done || !location.hasAccuracy() || age > 10_000_000_000L) return
            if (best?.let { location.accuracy < it.accuracy } != false) best = location
            if (location.accuracy <= enough) finish()
        }

        /** کاتەکە تەواو بوو */
        override fun run() = finish()

        override fun onProviderDisabled(provider: String) = finish()

        // ئەندرۆید ١٠ و کۆنتر ئەم دووانە خۆیان بانگ دەکەن؛ بێ ئەمانە ئەپەکە دەکەوێت (AbstractMethodError)
        override fun onProviderEnabled(provider: String) {}

        @Deprecated("Android 9 and older")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

        fun finish() {
            if (done) return
            done = true
            main.removeCallbacks(this)
            manager.removeUpdates(this)
            readings -= this
            result.success(best?.let { toMap(it) })
        }
    }

    /** هەمان ناوەکانی geolocator، تا Position.fromMap بیخوێنێتەوە */
    private fun toMap(at: Location): Map<String, Any> = buildMap {
        put("latitude", at.latitude)
        put("longitude", at.longitude)
        put("timestamp", at.time)
        put("accuracy", at.accuracy.toDouble())
        if (at.hasAltitude()) put("altitude", at.altitude)
        if (at.hasBearing()) put("heading", at.bearing.toDouble())
        if (at.hasSpeed()) put("speed", at.speed.toDouble())
        @Suppress("DEPRECATION")
        put("is_mocked", if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) at.isMock else at.isFromMockProvider)
    }
}
