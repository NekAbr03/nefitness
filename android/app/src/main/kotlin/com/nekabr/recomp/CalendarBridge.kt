package com.nekabr.recomp

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

/**
 * Доступ к системному Android-календарю (Calendar Provider).
 *
 * Работает с Google Calendar, Samsung Calendar, локальными календарями и
 * любыми другими, которые установлены на телефоне. OAuth не нужен: доступ
 * выдаётся системным разрешением READ_CALENDAR / WRITE_CALENDAR.
 */
class CalendarBridge(private val context: Context) {

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "hasPermissions" -> result.success(hasReadPermission() && hasWritePermission())
                "listCalendars" -> {
                    if (!hasReadPermission()) {
                        result.error("calendar_permission", "Нет доступа к календарю", null)
                        return
                    }
                    result.success(listCalendars())
                }
                "readEvents" -> {
                    if (!hasReadPermission()) {
                        result.error("calendar_permission", "Нет доступа к календарю", null)
                        return
                    }
                    val from = (call.argument<Number>("from") ?: 0L).toLong()
                    val to = (call.argument<Number>("to") ?: 0L).toLong()
                    result.success(readEvents(from, to))
                }
                "insertEvent" -> {
                    if (!hasWritePermission()) {
                        result.error("calendar_permission", "Нет доступа на запись в календарь", null)
                        return
                    }
                    result.success(insertEvent(call))
                }
                "deleteEvent" -> {
                    if (!hasWritePermission()) {
                        result.error("calendar_permission", "Нет доступа на запись в календарь", null)
                        return
                    }
                    result.success(deleteEvent(call.argument<String>("eventId")))
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("calendar_error", error.message ?: error.toString(), null)
        }
    }

    private fun hasReadPermission(): Boolean =
        ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.READ_CALENDAR,
        ) == PackageManager.PERMISSION_GRANTED

    private fun hasWritePermission(): Boolean =
        ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.WRITE_CALENDAR,
        ) == PackageManager.PERMISSION_GRANTED

    private fun listCalendars(): List<Map<String, Any?>> {
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.ACCOUNT_TYPE,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.IS_PRIMARY,
            CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
            CalendarContract.Calendars.VISIBLE,
        )

        val calendars = mutableListOf<Map<String, Any?>>()
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            projection,
            null,
            null,
            "${CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL} DESC",
        )?.use { cursor ->
            val idIndex = cursor.getColumnIndex(CalendarContract.Calendars._ID)
            val nameIndex = cursor.getColumnIndex(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME)
            val accountIndex = cursor.getColumnIndex(CalendarContract.Calendars.ACCOUNT_NAME)
            val typeIndex = cursor.getColumnIndex(CalendarContract.Calendars.ACCOUNT_TYPE)
            val colorIndex = cursor.getColumnIndex(CalendarContract.Calendars.CALENDAR_COLOR)
            val primaryIndex = cursor.getColumnIndex(CalendarContract.Calendars.IS_PRIMARY)
            val accessIndex = cursor.getColumnIndex(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL)

            while (cursor.moveToNext()) {
                val access = if (accessIndex >= 0) cursor.getInt(accessIndex) else 0
                if (access < CalendarContract.Calendars.CAL_ACCESS_READ) continue
                calendars.add(
                    mapOf(
                        "id" to cursor.getLong(idIndex).toString(),
                        "name" to if (nameIndex >= 0) cursor.getString(nameIndex) ?: "Календарь" else "Календарь",
                        "account" to if (accountIndex >= 0) cursor.getString(accountIndex) ?: "" else "",
                        "accountType" to if (typeIndex >= 0) cursor.getString(typeIndex) ?: "" else "",
                        "color" to if (colorIndex >= 0) cursor.getInt(colorIndex) else 0,
                        "primary" to (primaryIndex >= 0 && cursor.getInt(primaryIndex) == 1),
                        "accessLevel" to access,
                    ),
                )
            }
        }
        return calendars
    }

    private fun readEvents(from: Long, to: Long): List<Map<String, Any?>> {
        val builder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, from)
        ContentUris.appendId(builder, to)

        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.CALENDAR_ID,
            CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.DESCRIPTION,
            CalendarContract.Instances.AVAILABILITY,
        )

        val events = mutableListOf<Map<String, Any?>>()
        context.contentResolver.query(
            builder.build(),
            projection,
            null,
            null,
            "${CalendarContract.Instances.BEGIN} ASC",
        )?.use { cursor ->
            val eventIdIndex = cursor.getColumnIndex(CalendarContract.Instances.EVENT_ID)
            val calendarIdIndex = cursor.getColumnIndex(CalendarContract.Instances.CALENDAR_ID)
            val calendarNameIndex = cursor.getColumnIndex(CalendarContract.Instances.CALENDAR_DISPLAY_NAME)
            val titleIndex = cursor.getColumnIndex(CalendarContract.Instances.TITLE)
            val beginIndex = cursor.getColumnIndex(CalendarContract.Instances.BEGIN)
            val endIndex = cursor.getColumnIndex(CalendarContract.Instances.END)
            val allDayIndex = cursor.getColumnIndex(CalendarContract.Instances.ALL_DAY)
            val locationIndex = cursor.getColumnIndex(CalendarContract.Instances.EVENT_LOCATION)
            val descriptionIndex = cursor.getColumnIndex(CalendarContract.Instances.DESCRIPTION)
            val availabilityIndex = cursor.getColumnIndex(CalendarContract.Instances.AVAILABILITY)

            while (cursor.moveToNext()) {
                val availability = if (availabilityIndex >= 0) {
                    when (cursor.getInt(availabilityIndex)) {
                        CalendarContract.Events.AVAILABILITY_FREE -> "free"
                        CalendarContract.Events.AVAILABILITY_TENTATIVE -> "tentative"
                        else -> "busy"
                    }
                } else {
                    "busy"
                }
                events.add(
                    mapOf<String, Any?>(
                        "eventId" to cursor.getLong(eventIdIndex).toString(),
                        "calendarId" to cursor.getLong(calendarIdIndex).toString(),
                        "calendarName" to ((if (calendarNameIndex >= 0) cursor.getString(calendarNameIndex) else null) ?: ""),
                        "title" to ((if (titleIndex >= 0) cursor.getString(titleIndex) else null) ?: "Без названия"),
                        "begin" to cursor.getLong(beginIndex),
                        "end" to cursor.getLong(endIndex),
                        "allDay" to (allDayIndex >= 0 && cursor.getInt(allDayIndex) == 1),
                        "location" to if (locationIndex >= 0) cursor.getString(locationIndex) else null,
                        "description" to if (descriptionIndex >= 0) cursor.getString(descriptionIndex) else null,
                        "availability" to availability,
                    ),
                )
            }
        }
        return events
    }

    private fun insertEvent(call: MethodCall): String {
        val calendarId = call.argument<String>("calendarId")?.toLongOrNull()
            ?: throw IllegalArgumentException("Не указан календарь")
        val title = call.argument<String>("title")?.trim().orEmpty()
        if (title.isEmpty()) throw IllegalArgumentException("Пустое название события")
        val begin = (call.argument<Number>("begin") ?: 0L).toLong()
        val end = (call.argument<Number>("end") ?: 0L).toLong()
        if (begin <= 0L || end <= begin) {
            throw IllegalArgumentException("Некорректное время события")
        }
        val reminderMinutes = (call.argument<Number>("reminderMinutes") ?: 0).toInt()
        val timezone = call.argument<String>("timezone") ?: TimeZone.getDefault().id

        val values = ContentValues().apply {
            put(CalendarContract.Events.CALENDAR_ID, calendarId)
            put(CalendarContract.Events.TITLE, title)
            put(CalendarContract.Events.DESCRIPTION, call.argument<String>("description") ?: "")
            put(CalendarContract.Events.EVENT_LOCATION, call.argument<String>("location") ?: "")
            put(CalendarContract.Events.DTSTART, begin)
            put(CalendarContract.Events.DTEND, end)
            put(CalendarContract.Events.EVENT_TIMEZONE, timezone)
            put(CalendarContract.Events.HAS_ALARM, if (reminderMinutes > 0) 1 else 0)
            put(CalendarContract.Events.ALL_DAY, 0)
        }

        val uri = context.contentResolver.insert(CalendarContract.Events.CONTENT_URI, values)
            ?: throw IllegalStateException("Календарь не принял событие")
        val eventId = ContentUris.parseId(uri)

        if (reminderMinutes > 0) {
            val reminder = ContentValues().apply {
                put(CalendarContract.Reminders.EVENT_ID, eventId)
                put(CalendarContract.Reminders.MINUTES, reminderMinutes)
                put(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT)
            }
            context.contentResolver.insert(CalendarContract.Reminders.CONTENT_URI, reminder)
        }

        return eventId.toString()
    }

    private fun deleteEvent(rawId: String?): Boolean {
        val eventId = rawId?.toLongOrNull()
            ?: throw IllegalArgumentException("Не указан eventId")
        val uri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId)
        return context.contentResolver.delete(uri, null, null) > 0
    }
}
