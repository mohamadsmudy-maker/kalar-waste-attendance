package iq.kalar.waste.kalar_waste_attendance

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    /**
     * «گەڕانەوە» لە پەڕەی یەکەم: ئەپەکە دەچێتە پشتەوە و داناخرێت.
     * بەبێ ئەمە Activity و ئەنجنی Flutter تەواو دەبن، و تۆماری کارێک کە دەستی پێکردووە دەوەستێت.
     */
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }
}
