package com.nekabr.recomp

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Домашний виджет neFitness: калории, шаги, вода и тренировка на сегодня.
 *
 * Данные пишет Flutter через home_widget в SharedPreferences; провайдер только
 * раскладывает их по TextView. Клик по виджету открывает приложение.
 */
class NeFitnessWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val launchIntent = Intent(context, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val foodIntent = shortcutIntent(context, "com.nekabr.recomp.ADD_FOOD", 101)
        val workoutIntent = shortcutIntent(context, "com.nekabr.recomp.START_WORKOUT", 102)
        val adviceIntent = shortcutIntent(context, "com.nekabr.recomp.COACH_ADVICE", 103)

        appWidgetIds.forEach { appWidgetId ->
            val views = RemoteViews(context.packageName, R.layout.nefitness_widget)
            views.setTextViewText(
                R.id.widget_kcal,
                widgetData.getString("nefitness_kcal", "— ккал"),
            )
            views.setProgressBar(
                R.id.widget_kcal_progress,
                100,
                widgetData.getInt("nefitness_kcal_percent", 0),
                false,
            )
            views.setTextViewText(
                R.id.widget_stats,
                widgetData.getString("nefitness_stats", "Шаги — · Вода —"),
            )
            views.setTextViewText(
                R.id.widget_workout,
                widgetData.getString("nefitness_workout", "Тренировка: —"),
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)
            views.setOnClickPendingIntent(R.id.widget_action_food, foodIntent)
            views.setOnClickPendingIntent(R.id.widget_action_workout, workoutIntent)
            views.setOnClickPendingIntent(R.id.widget_action_advice, adviceIntent)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun shortcutIntent(
        context: Context,
        action: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).setAction(action)
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
