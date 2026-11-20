package com.nekabr.recomp

import android.content.Intent
import android.os.Build
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Health Connect запрашивает разрешения через registerForActivityResult,
 * которому нужен ComponentActivity. FlutterFragmentActivity даёт это из коробки.
 *
 * Дополнительно отдаём во Flutter полную системную палитру Android 12+,
 * чтобы тема точно совпадала с Material You, а не была пересчитана из одного
 * seed-цвета.
 */
class MainActivity : FlutterFragmentActivity() {
    private var shortcutChannel: MethodChannel? = null
    private var shortcutsReady = false
    private var pendingShortcut: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nefitness/theme")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "wallpaperColors" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            result.success(
                                listOf(
                                    getColor(android.R.color.system_accent1_500),
                                    getColor(android.R.color.system_accent2_500),
                                    getColor(android.R.color.system_accent3_500),
                                ),
                            )
                        } else {
                            result.success(null)
                        }
                    }
                    "dynamicPalette" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            result.success(dynamicPalette())
                        } else {
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "nefitness/calendar",
        ).setMethodCallHandler(CalendarBridge(this)::handle)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "nefitness/saf",
        ).setMethodCallHandler(SafBridge(this)::handle)

        val shortcuts = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "nefitness/shortcuts",
        )
        shortcutChannel = shortcuts
        shortcuts.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    shortcutsReady = true
                    result.success(null)
                }
                "consume" -> {
                    val action = pendingShortcut
                    pendingShortcut = null
                    result.success(action)
                }
                else -> result.notImplemented()
            }
        }

        handleShortcut(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShortcut(intent)
    }

    /**
     * Ярлыки и кнопки виджета приходят как action интента. На холодном старте
     * держим действие до `ready` от Flutter, на тёплом — сразу отдаём в канал.
     */
    private fun handleShortcut(intent: Intent?) {
        val action = when (intent?.action) {
            "com.nekabr.recomp.ADD_FOOD" -> "add_food"
            "com.nekabr.recomp.START_WORKOUT" -> "start_workout"
            "com.nekabr.recomp.COACH_ADVICE" -> "coach_advice"
            else -> null
        } ?: return
        // Не обрабатываем один и тот же action повторно при пересоздании activity.
        intent?.setAction(null)
        if (shortcutsReady) {
            shortcutChannel?.invokeMethod("shortcut", action)
        } else {
            pendingShortcut = action
        }
    }

    /**
     * 5 тональных палитр по 13 тонов:
     * accent1, accent2, accent3, neutral1, neutral2.
     * Порядок тонов: 1000, 900, ..., 0.
     */
    @RequiresApi(Build.VERSION_CODES.S)
    private fun dynamicPalette(): List<Int> {
        val accent1 = intArrayOf(
            android.R.color.system_accent1_1000,
            android.R.color.system_accent1_900,
            android.R.color.system_accent1_800,
            android.R.color.system_accent1_700,
            android.R.color.system_accent1_600,
            android.R.color.system_accent1_500,
            android.R.color.system_accent1_400,
            android.R.color.system_accent1_300,
            android.R.color.system_accent1_200,
            android.R.color.system_accent1_100,
            android.R.color.system_accent1_50,
            android.R.color.system_accent1_10,
            android.R.color.system_accent1_0,
        )
        val accent2 = intArrayOf(
            android.R.color.system_accent2_1000,
            android.R.color.system_accent2_900,
            android.R.color.system_accent2_800,
            android.R.color.system_accent2_700,
            android.R.color.system_accent2_600,
            android.R.color.system_accent2_500,
            android.R.color.system_accent2_400,
            android.R.color.system_accent2_300,
            android.R.color.system_accent2_200,
            android.R.color.system_accent2_100,
            android.R.color.system_accent2_50,
            android.R.color.system_accent2_10,
            android.R.color.system_accent2_0,
        )
        val accent3 = intArrayOf(
            android.R.color.system_accent3_1000,
            android.R.color.system_accent3_900,
            android.R.color.system_accent3_800,
            android.R.color.system_accent3_700,
            android.R.color.system_accent3_600,
            android.R.color.system_accent3_500,
            android.R.color.system_accent3_400,
            android.R.color.system_accent3_300,
            android.R.color.system_accent3_200,
            android.R.color.system_accent3_100,
            android.R.color.system_accent3_50,
            android.R.color.system_accent3_10,
            android.R.color.system_accent3_0,
        )
        val neutral1 = intArrayOf(
            android.R.color.system_neutral1_1000,
            android.R.color.system_neutral1_900,
            android.R.color.system_neutral1_800,
            android.R.color.system_neutral1_700,
            android.R.color.system_neutral1_600,
            android.R.color.system_neutral1_500,
            android.R.color.system_neutral1_400,
            android.R.color.system_neutral1_300,
            android.R.color.system_neutral1_200,
            android.R.color.system_neutral1_100,
            android.R.color.system_neutral1_50,
            android.R.color.system_neutral1_10,
            android.R.color.system_neutral1_0,
        )
        val neutral2 = intArrayOf(
            android.R.color.system_neutral2_1000,
            android.R.color.system_neutral2_900,
            android.R.color.system_neutral2_800,
            android.R.color.system_neutral2_700,
            android.R.color.system_neutral2_600,
            android.R.color.system_neutral2_500,
            android.R.color.system_neutral2_400,
            android.R.color.system_neutral2_300,
            android.R.color.system_neutral2_200,
            android.R.color.system_neutral2_100,
            android.R.color.system_neutral2_50,
            android.R.color.system_neutral2_10,
            android.R.color.system_neutral2_0,
        )
        return listOf(accent1, accent2, accent3, neutral1, neutral2)
            .flatMap { palette -> palette.map { getColor(it) } }
    }
}
