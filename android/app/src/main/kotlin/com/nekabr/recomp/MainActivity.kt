package com.nekabr.recomp

import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Health Connect запрашивает разрешения через registerForActivityResult,
 * которому нужен ComponentActivity. FlutterFragmentActivity даёт это из коробки.
 *
 * Дополнительно отдаём во Flutter системные accent-цвета Android 12+, чтобы
 * тема следовала Material You (палитра обоев) без сторонних плагинов.
 */
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nefitness/theme")
            .setMethodCallHandler { call, result ->
                if (call.method != "wallpaperColors") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val colors = listOf(
                        getColor(android.R.color.system_accent1_500),
                        getColor(android.R.color.system_accent2_500),
                        getColor(android.R.color.system_accent3_500),
                    )
                    result.success(colors)
                } else {
                    result.success(null)
                }
            }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "nefitness/calendar",
        ).setMethodCallHandler(CalendarBridge(this)::handle)
    }
}
