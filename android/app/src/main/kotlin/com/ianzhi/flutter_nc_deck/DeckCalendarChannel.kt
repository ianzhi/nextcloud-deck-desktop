package com.ianzhi.flutter_nc_deck

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.pm.PackageManager
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.BinaryMessenger
import java.util.TimeZone

/**
 * 系统日历：卡片到期日与 Android 日历（CalendarContract）双向同步。
 *
 * 与 macOS 侧的 deck/calendar 通道同名同参，Dart 那边一套代码两平台通用：
 * ensureAccess / ensureCalendar / listCalendars / upsertEvent / readEvents / deleteEvent。
 *
 * 只读自己写过的那些事件 id，不扫用户其它日程。
 */
class DeckCalendarChannel(
    private val activity: MainActivity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "deck/calendar")
    private var pending: ((Boolean) -> Unit)? = null

    companion object {
        private const val REQ_CODE = 0x0D3C
        private const val OWN_CALENDAR_TITLE = "Deck Desktop"
    }

    fun attach() {
        channel.setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ensureAccess" -> withAccess(result) { result.success(true) }
            "ensureCalendar" -> withAccess(result) { result.success(ensureCalendar()) }
            "listCalendars" -> withAccess(result) { result.success(listCalendars()) }
            "upsertEvent" -> withAccess(result) { result.success(upsert(call)) }
            "readEvents" -> withAccess(result) {
                // 读不到就报错：返回空列表会被应用当成「日程全被删了」。
                if (!hasRead()) {
                    result.error("denied", "没有日历读取权限", null)
                    return@withAccess
                }
                result.success(readEvents(call.argument<List<String>>("eventIds") ?: emptyList()))
            }
            "deleteEvent" -> withAccess(result) {
                val id = call.argument<String>("eventId")
                result.success(delete(id))
            }
            else -> result.notImplemented()
        }
    }

    /** 已经有权限就直接干活；没有就当场申请，拿到后再跑（runner 只跑一次）。 */
    private fun withAccess(result: MethodChannel.Result, runner: () -> Unit) {
        if (hasWrite()) {
            runner()
            return
        }
        pending = { granted ->
            if (granted) {
                runner()
            } else {
                result.error("denied", "没有日历权限", null)
            }
        }
        activity.requestPermissions(
            arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR),
            REQ_CODE,
        )
    }

    fun onPermissionResult(requestCode: Int, granted: Boolean) {
        if (requestCode != REQ_CODE) return
        val runner = pending ?: return
        pending = null
        runner(granted)
    }

    private fun hasWrite(): Boolean =
        ContextCompat.checkSelfPermission(activity, Manifest.permission.WRITE_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED

    private fun hasRead(): Boolean =
        ContextCompat.checkSelfPermission(activity, Manifest.permission.READ_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED

    // MARK: 日历

    /** 找本应用建的那个本地日历；没有就建。返回 {id, title}。 */
    private fun ensureCalendar(): Map<String, Any>? {
        if (!hasRead()) return null
        val resolver = activity.contentResolver
        resolver.query(
            Calendars.CONTENT_URI,
            arrayOf(Calendars._ID, Calendars.CALENDAR_DISPLAY_NAME),
            "${Calendars.CALENDAR_DISPLAY_NAME} = ? AND ${Calendars.ACCOUNT_TYPE} = ?",
            arrayOf(OWN_CALENDAR_TITLE, CalendarContract.ACCOUNT_TYPE_LOCAL),
            null,
        )?.use { c ->
            if (c.moveToFirst()) {
                return mapOf("id" to c.getLong(0).toString(), "title" to c.getString(1))
            }
        }

        val values = ContentValues().apply {
            put(Calendars.ACCOUNT_NAME, OWN_CALENDAR_TITLE)
            put(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(Calendars.NAME, OWN_CALENDAR_TITLE)
            put(Calendars.CALENDAR_DISPLAY_NAME, OWN_CALENDAR_TITLE)
            put(Calendars.CALENDAR_COLOR, 0xFF1E6FE0.toInt())
            put(Calendars.CALENDAR_ACCESS_LEVEL, Calendars.CAL_ACCESS_OWNER)
            put(Calendars.OWNER_ACCOUNT, OWN_CALENDAR_TITLE)
            put(Calendars.VISIBLE, 1)
            put(Calendars.SYNC_EVENTS, 0)
            put(Calendars.CALENDAR_TIME_ZONE, TimeZone.getDefault().id)
        }
        val uri = resolver.insert(
            Calendars.CONTENT_URI,
            values,
        ) ?: return null
        val id = ContentUris.parseId(uri).toString()
        return mapOf("id" to id, "title" to OWN_CALENDAR_TITLE)
    }

    private fun listCalendars(): List<Map<String, Any>> {
        if (!hasRead()) return emptyList()
        val out = mutableListOf<Map<String, Any>>()
        activity.contentResolver.query(
            Calendars.CONTENT_URI,
            arrayOf(
                Calendars._ID,
                Calendars.CALENDAR_DISPLAY_NAME,
                Calendars.ACCOUNT_NAME,
                Calendars.CALENDAR_ACCESS_LEVEL,
            ),
            null,
            null,
            "${Calendars.CALENDAR_DISPLAY_NAME} ASC",
        )?.use { c ->
            while (c.moveToNext()) {
                val access = c.getInt(3)
                out.add(
                    mapOf(
                        "id" to c.getLong(0).toString(),
                        "title" to (c.getString(1) ?: ""),
                        "source" to (c.getString(2) ?: ""),
                        "writable" to (access >= Calendars.CAL_ACCESS_CONTRIBUTOR),
                    ),
                )
            }
        }
        return out
    }

    // MARK: 事件

    /** 卡片在日历里对应一条 30 分钟（或全天）的日程，备注写上看板和卡片位置。 */
    private fun upsert(call: MethodCall): String? {
        val eventId = call.argument<String>("eventId")
        val startMs = call.argument<Number>("startMs")?.toLong() ?: return null
        val allDay = call.argument<Boolean>("allDay") ?: false
        val title = call.argument<String>("title") ?: ""
        val notes = call.argument<String>("notes")
        val url = call.argument<String>("url")
        val resolver = activity.contentResolver

        val values = ContentValues().apply {
            put(Events.TITLE, title)
            put(Events.DESCRIPTION, notes)
            if (url != null) put(Events.CUSTOM_APP_URI, url)
            put(Events.EVENT_TIMEZONE, TimeZone.getDefault().id)
            if (allDay) {
                // 全天事件：DTSTART 当天 00:00，DTEND 次日 00:00（UTC 毫秒由 Dart 传）。
                put(Events.ALL_DAY, 1)
                put(Events.DTSTART, startMs)
                put(Events.DTEND, startMs + 24L * 60 * 60 * 1000)
            } else {
                put(Events.ALL_DAY, 0)
                put(Events.DTSTART, startMs)
                put(Events.DTEND, startMs + 30L * 60 * 1000)
            }
        }

        if (eventId != null) {
            val rows = resolver.update(
                ContentUris.withAppendedId(Events.CONTENT_URI, eventId.toLong()),
                values,
                null,
                null,
            )
            if (rows > 0) return eventId
            // 这条已经在日历里被删了，落到下面重建。
        }

        val calendarId = call.argument<String>("calendarId")
        val target = calendarId ?: ensureCalendar()?.get("id") as? String ?: return null
        values.put(Events.CALENDAR_ID, target.toLong())
        val uri = resolver.insert(Events.CONTENT_URI, values) ?: return null
        val newId = ContentUris.parseId(uri)
        // 到期当天早上 9 点提醒一次，跟应用内到期提醒的口径一致。
        resolver.insert(
            Reminders.CONTENT_URI,
            ContentValues().apply {
                put(Reminders.EVENT_ID, newId)
                put(Reminders.MINUTES, 0)
                put(Reminders.METHOD, Reminders.METHOD_ALERT)
            },
        )
        return newId.toString()
    }

    // MARK: 读回

    /**
     * 按 id 读回日程现状。已经被删掉的 id 不会出现在结果里，Dart 侧据此判断
     * 「用户在日历里删掉了」。
     */
    private fun readEvents(ids: List<String>): List<Map<String, Any?>> {
        if (ids.isEmpty() || !hasRead()) return emptyList()
        val numeric = ids.mapNotNull { it.toLongOrNull() }
        if (numeric.isEmpty()) return emptyList()
        val placeholders = numeric.joinToString(",") { "?" }
        val out = mutableListOf<Map<String, Any?>>()
        activity.contentResolver.query(
            Events.CONTENT_URI,
            arrayOf(
                Events._ID,
                Events.TITLE,
                Events.DTSTART,
                Events.ALL_DAY,
                Events.LAST_DATE,
                Events.CALENDAR_ID,
            ),
            "${Events._ID} IN ($placeholders)",
            numeric.map { it.toString() }.toTypedArray(),
            null,
        )?.use { c ->
            while (c.moveToNext()) {
                val start = c.getLong(2)
                out.add(
                    mapOf(
                        "eventId" to c.getLong(0).toString(),
                        "title" to (c.getString(1) ?: ""),
                        "startMs" to start,
                        "allDay" to (c.getInt(3) != 0),
                        "modifiedMs" to c.getLong(4),
                        "calendarId" to c.getLong(5).toString(),
                    ),
                )
            }
        }
        return out
    }

    private fun delete(eventId: String?): Boolean {
        if (eventId == null) return true
        return try {
            activity.contentResolver.delete(
                ContentUris.withAppendedId(Events.CONTENT_URI, eventId.toLong()),
                null,
                null,
            )
            true
        } catch (e: Exception) {
            false
        }
    }
}
