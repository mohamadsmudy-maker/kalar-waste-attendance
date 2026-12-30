package iq.kalar.waste.kalar_waste_attendance

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var gps: GpsFix? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        gps = GpsFix(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        gps?.dispose()
        gps = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /**
     * «گەڕانەوە» لە پەڕەی یەکەم: ئەپەکە دەچێتە پشتەوە و داناخرێت.
     * بەبێ ئەمە Activity و ئەنجنی Flutter تەواو دەبن، و تۆماری کارێک کە دەستی پێکردووە دەوەستێت.
     */
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }
}
