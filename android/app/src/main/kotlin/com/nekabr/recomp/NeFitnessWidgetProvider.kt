package com.nekabr.recomp

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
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
     * Responsive: лаунчер выбирает ближайший макет и растягивает его под
     * фактический размер. Exact на этом лаунчере иногда отдавал макет
     * «повыше» и обрезал нижнюю часть с подписями кнопок.
     */
    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(250.dp, 110.dp),
            DpSize(250.dp, 150.dp),
            DpSize(250.dp, 190.dp),
            DpSize(250.dp, 230.dp),
            DpSize(250.dp, 265.dp),
            DpSize(250.dp, 310.dp),
            DpSize(340.dp, 110.dp),
            DpSize(340.dp, 150.dp),
            DpSize(340.dp, 190.dp),
            DpSize(340.dp, 230.dp),
            DpSize(340.dp, 265.dp),
            DpSize(340.dp, 310.dp),
        ),
    )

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

@Composable
private fun WidgetContent(
    kcal: String,
    percent: Int,
    stats: String,
    workout: String,
) {
    // Приоритет на маленьком размере — кнопки. Калории остаются компактной
    // строкой, полоса/статистика/тренировка появляются только когда для них
    // есть место. Поэтому подписи кнопок никогда не уезжают за край.
    val height = LocalSize.current.height
    val colors = GlanceTheme.colors
    val context = LocalContext.current

    val micro = height < 150.dp
    val showStats = height >= 230.dp
    val showWorkout = height >= 265.dp
    val buttonsCompact = height < 230.dp
    val outerPadding = if (height < 230.dp) 10.dp else 12.dp
    val kcalSize: TextUnit = when {
        height < 230.dp -> 20.sp
        height < 300.dp -> 30.sp
        else -> 32.sp
    }
    val buttonHeight = when {
        micro -> 46.dp
        height < 230.dp -> 48.dp
        height < 265.dp -> 48.dp
        else -> 54.dp
    }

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
        if (micro) {
            // Самый низкий размер: калории уходят в одну строку с названием,
            // всё остальное место — кнопкам.
            MicroHeader(kcal = kcal, onClick = openApp)
            Spacer(GlanceModifier.height(4.dp))
        } else {
            HeaderPill(compact = buttonsCompact, onClick = openApp)

            Text(
                text = kcal,
                style = TextStyle(
                    color = colors.onSurface,
                    fontSize = kcalSize,
                    fontWeight = FontWeight.Medium,
                ),
                maxLines = 1,
                modifier = GlanceModifier.padding(top = if (buttonsCompact) 4.dp else 6.dp),
            )

            Spacer(GlanceModifier.height(if (buttonsCompact) 4.dp else 6.dp))

            LinearProgressIndicator(
                progress = percent / 100f,
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .height(if (height < 230.dp) 4.dp else 6.dp)
                    .cornerRadius(2.dp),
                color = colors.primary,
                backgroundColor = colors.surfaceVariant,
            )
        }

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
        Spacer(GlanceModifier.height(if (buttonsCompact) 4.dp else 6.dp))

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
                compact = buttonsCompact,
            )
            Spacer(GlanceModifier.width(6.dp))
            WidgetAction(
                label = "Тренировка",
                icon = R.drawable.ic_shortcut_workout,
                action = startWorkout,
                compact = buttonsCompact,
            )
            Spacer(GlanceModifier.width(6.dp))
            WidgetAction(
                label = "Совет",
                icon = R.drawable.ic_shortcut_advice,
                action = coachAdvice,
                compact = buttonsCompact,
            )
        }
    }
}

/** Самая компактная шапка: название и калории в одну строку. */
@Composable
private fun MicroHeader(kcal: String, onClick: Action) {
    val colors = GlanceTheme.colors
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .height(20.dp)
            .clickable(onClick),
        verticalAlignment = Alignment.Vertical.CenterVertically,
    ) {
        Text(
            text = "neFitness",
            style = TextStyle(
                color = colors.onSurface,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
            modifier = GlanceModifier.defaultWeight(),
        )
        Text(
            text = kcal,
            style = TextStyle(
                color = colors.onSurfaceVariant,
                fontSize = 11.sp,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
        )
    }
}

/** Пилюля в стиле Material You: акцентный фон, название и «сегодня». */
@Composable
private fun HeaderPill(compact: Boolean, onClick: Action) {
    val colors = GlanceTheme.colors
    val height = if (compact) 30.dp else 40.dp
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .height(height)
            .background(colors.primaryContainer)
            .cornerRadius(height)
            .clickable(onClick)
            .padding(start = if (compact) 12.dp else 14.dp, end = if (compact) 12.dp else 14.dp),
        verticalAlignment = Alignment.Vertical.CenterVertically,
    ) {
        Text(
            text = "neFitness",
            style = TextStyle(
                color = colors.onPrimaryContainer,
                fontSize = if (compact) 13.sp else 16.sp,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
            modifier = GlanceModifier.defaultWeight(),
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
            .padding(horizontal = 4.dp, vertical = if (compact) 2.dp else 3.dp),
        horizontalAlignment = Alignment.Horizontal.CenterHorizontally,
        verticalAlignment = Alignment.Vertical.CenterVertically,
    ) {
        Image(
            provider = ImageProvider(icon),
            contentDescription = null,
            modifier = GlanceModifier.size(if (compact) 18.dp else 22.dp),
            colorFilter = ColorFilter.tint(colors.onSurface),
        )
        Text(
            text = label,
            style = TextStyle(
                color = colors.onSurface,
                fontSize = if (compact) 9.sp else 10.sp,
                fontWeight = FontWeight.Medium,
            ),
            maxLines = 1,
            modifier = GlanceModifier.padding(top = if (compact) 2.dp else 3.dp),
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
