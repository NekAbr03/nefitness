package com.nekabr.recomp

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle

/**
 * Домашний виджет в стиле Gemini / Material You.
 *
 * Цвета берутся из [GlanceTheme] — это системные динамические цвета Android 12+,
 * поэтому смена обоев меняет палитру виджета. Размеры описаны через
 * [SizeMode.Responsive], а контент раскладывается по [LocalSize].
 */
class NeFitnessGlanceWidget : GlanceAppWidget() {
    /**
     * Exact: на Android 12+ Glance получает реальные размеры ячеек от лаунчера
     * и рисует под них, а не растягивает один из фиксированных макетов.
     */
    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
        val kcal = prefs.getString("nefitness_kcal", null) ?: "— ккал"
        val percent = prefs.getInt("nefitness_kcal_percent", 0).coerceIn(0, 100)
        val stats = prefs.getString("nefitness_stats", null) ?: "Шаги — · Вода —"
        val workout = prefs.getString("nefitness_workout", null) ?: "Тренировка: —"

        provideContent {
            GlanceTheme {
                WidgetContent(
                    kcal = kcal,
                    percent = percent,
                    stats = stats,
                    workout = workout,
                )
            }
        }
    }

    companion object {
        const val PREFERENCES = "HomeWidgetPreferences"
    }
}

private enum class Bucket { Tiny, Compact, Medium, Full }

@Composable
private fun WidgetContent(
    kcal: String,
    percent: Int,
    stats: String,
    workout: String,
) {
    val height = LocalSize.current.height
    val bucket = when {
        height < 140.dp -> Bucket.Tiny
        height < 220.dp -> Bucket.Compact
        height < 300.dp -> Bucket.Medium
        else -> Bucket.Full
    }
    val colors = GlanceTheme.colors
    val context = LocalContext.current

    val tiny = bucket == Bucket.Tiny
    val outerPadding = if (tiny) 10.dp else 12.dp
    val kcalSize: TextUnit = when (bucket) {
        Bucket.Tiny -> 22.sp
        Bucket.Compact -> 26.sp
        Bucket.Medium -> 30.sp
        Bucket.Full -> 32.sp
    }
    val buttonHeight = if (bucket == Bucket.Compact) 48.dp else 56.dp
    val showButtons = bucket != Bucket.Tiny
    val showStats = bucket != Bucket.Tiny
    val showWorkout = bucket == Bucket.Medium || bucket == Bucket.Full

    val openApp = appAction(context)
    val addFood = appAction(context, ACTION_ADD_FOOD)
    val startWorkout = appAction(context, ACTION_START_WORKOUT)
    val coachAdvice = appAction(context, ACTION_COACH_ADVICE)

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(colors.widgetBackground)
            .cornerRadius(26.dp)
            .clickable(openApp)
            .padding(outerPadding),
    ) {
        if (tiny) {
            CompactHeader(openApp)
        } else {
            HeaderPill(compact = bucket == Bucket.Compact, onClick = openApp)
        }

        Text(
            text = kcal,
            style = TextStyle(
                color = colors.onSurface,
                fontSize = kcalSize,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
            modifier = GlanceModifier.padding(top = if (tiny) 4.dp else 8.dp),
        )

        Spacer(GlanceModifier.height(if (tiny) 4.dp else 8.dp))

        LinearProgressIndicator(
            progress = percent / 100f,
            modifier = GlanceModifier
                .fillMaxWidth()
                .height(if (tiny) 4.dp else 6.dp)
                .cornerRadius(3.dp),
            color = colors.primary,
            backgroundColor = colors.surfaceVariant,
        )

        if (showStats) {
            Text(
                text = stats,
                style = TextStyle(
                    color = colors.onSurfaceVariant,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                ),
                maxLines = 1,
                modifier = GlanceModifier.padding(top = 10.dp, start = 4.dp, end = 4.dp),
            )
        }

        if (showWorkout) {
            Text(
                text = workout,
                style = TextStyle(
                    color = colors.onSurfaceVariant,
                    fontSize = 12.sp,
                ),
                maxLines = 1,
                modifier = GlanceModifier.padding(top = 4.dp, start = 4.dp, end = 4.dp),
            )
        }

        Spacer(GlanceModifier.defaultWeight())

        if (showButtons) {
            Row(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .height(buttonHeight),
                horizontalAlignment = Alignment.Horizontal.Start,
                verticalAlignment = Alignment.Vertical.CenterVertically,
            ) {
                WidgetAction(
                    label = "Еда",
                    icon = R.drawable.ic_shortcut_food,
                    action = addFood,
                    compact = bucket == Bucket.Compact,
                )
                Spacer(GlanceModifier.width(6.dp))
                WidgetAction(
                    label = "Тренировка",
                    icon = R.drawable.ic_shortcut_workout,
                    action = startWorkout,
                    compact = bucket == Bucket.Compact,
                )
                Spacer(GlanceModifier.width(6.dp))
                WidgetAction(
                    label = "Совет",
                    icon = R.drawable.ic_shortcut_advice,
                    action = coachAdvice,
                    compact = bucket == Bucket.Compact,
                )
            }
        }
    }
}

/** Компактная шапка для самого маленького размера: без пилюли, в одну строку. */
@Composable
private fun CompactHeader(onClick: Action) {
    val colors = GlanceTheme.colors
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .height(22.dp)
            .clickable(onClick),
        verticalAlignment = Alignment.Vertical.CenterVertically,
    ) {
        Image(
            provider = ImageProvider(R.drawable.ic_widget_spark),
            contentDescription = null,
            modifier = GlanceModifier.size(14.dp),
            colorFilter = ColorFilter.tint(colors.primary),
        )
        Text(
            text = "neFitness",
            style = TextStyle(
                color = colors.onSurface,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
            modifier = GlanceModifier
                .padding(start = 6.dp)
                .defaultWeight(),
        )
        Text(
            text = "сегодня",
            style = TextStyle(
                color = colors.onSurfaceVariant,
                fontSize = 10.sp,
            ),
            maxLines = 1,
        )
    }
}

/** Пилюля как в Gemini: акцентный фон, искра, название и «сегодня». */
@Composable
private fun HeaderPill(compact: Boolean, onClick: Action) {
    val colors = GlanceTheme.colors
    val height = if (compact) 36.dp else 42.dp
    val iconSize = if (compact) 16.dp else 18.dp
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .height(height)
            .background(colors.primaryContainer)
            .cornerRadius(height)
            .clickable(onClick)
            .padding(start = 13.dp, end = 14.dp),
        verticalAlignment = Alignment.Vertical.CenterVertically,
    ) {
        Image(
            provider = ImageProvider(R.drawable.ic_widget_spark),
            contentDescription = null,
            modifier = GlanceModifier.size(iconSize),
            colorFilter = ColorFilter.tint(colors.onPrimaryContainer),
        )
        Text(
            text = "neFitness",
            style = TextStyle(
                color = colors.onPrimaryContainer,
                fontSize = if (compact) 14.sp else 16.sp,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
            modifier = GlanceModifier
                .padding(start = 8.dp)
                .defaultWeight(),
        )
        Text(
            text = "сегодня",
            style = TextStyle(
                color = colors.onPrimaryContainer,
                fontSize = if (compact) 10.sp else 11.sp,
            ),
            maxLines = 1,
        )
    }
}

@Composable
private fun androidx.glance.layout.RowScope.WidgetAction(
    label: String,
    icon: Int,
    action: Action,
    compact: Boolean,
) {
    val colors = GlanceTheme.colors
    Column(
        modifier = GlanceModifier
            .defaultWeight()
            .fillMaxHeight()
            .background(colors.surfaceVariant)
            .cornerRadius(18.dp)
            .clickable(action)
            .padding(horizontal = 4.dp, vertical = 6.dp),
        horizontalAlignment = Alignment.Horizontal.CenterHorizontally,
        verticalAlignment = Alignment.Vertical.CenterVertically,
    ) {
        Image(
            provider = ImageProvider(icon),
            contentDescription = null,
            modifier = GlanceModifier.size(if (compact) 20.dp else 24.dp),
            colorFilter = ColorFilter.tint(colors.onSurface),
        )
        Text(
            text = label,
            style = TextStyle(
                color = colors.onSurface,
                fontSize = if (compact) 10.sp else 11.sp,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
            modifier = GlanceModifier.padding(top = if (compact) 2.dp else 4.dp),
        )
    }
}

private fun appAction(context: Context, shortcut: String? = null): Action {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        if (shortcut != null) action = shortcut
    }
    return actionStartActivity(intent)
}

private const val ACTION_ADD_FOOD = "com.nekabr.recomp.ADD_FOOD"
private const val ACTION_START_WORKOUT = "com.nekabr.recomp.START_WORKOUT"
private const val ACTION_COACH_ADVICE = "com.nekabr.recomp.COACH_ADVICE"

/** Провайдер для лаунчера: Glance сам рисует динамический Material You. */
class NeFitnessWidgetProvider : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = NeFitnessGlanceWidget()
}
