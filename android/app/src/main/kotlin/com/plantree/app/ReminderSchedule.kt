package com.plantree.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.util.Date
import java.util.GregorianCalendar
import java.util.TimeZone

/** Stores the active workspace plan and arms one alarm for its earliest reminder. */
internal object ReminderSchedule {
    private const val CHANNEL = "task_reminders"
    private const val STORE = "android_reminder_plan"
    private const val PLAN = "plan"
    private const val WORKSPACE = "workspace"
    private const val DELIVERED = "delivered"
    private const val TIME_ZONE = "zone"
    private const val NOTIFICATIONS_ENABLED = "notifications_enabled"
    private const val EXACT_ALARMS_ENABLED = "exact_alarms_enabled"
    private const val NOTIFICATION_ID = 1
    private const val LEDGER_GRACE_MILLIS = 7L * 24 * 60 * 60 * 1000
    private const val WAKE_ACTION = "com.plantree.app.WAKE_REMINDER_PLAN"

    @Synchronized
    fun replace(context: Context, workspace: String, reminders: List<Map<String, Any?>>) {
        require(workspace.isNotBlank())
        val plan = reminders.map { fromJson(JSONObject(it)) }
        val preferences = preferences(context)
        val previous = savedPlan(preferences)
        val retained = plan.mapTo(HashSet()) { it.id }
        val notifications = notificationManager(context)
        val delivered = delivered(preferences)
        val previousTasks = previous.associateBy(Reminder::taskKey)
        val currentZone = TimeZone.getDefault().id
        for (item in plan) {
            val old = previousTasks[item.taskKey]
            // A new period, start, or lead time replaces that task's previous
            // reminder. The task may have been moved back to an earlier slot.
            if (old != null && old.id != item.id) delivered.remove(item.id)
        }
        for (item in previous) {
            if (item.id !in retained) notifications.cancel(item.id, NOTIFICATION_ID)
        }
        check(preferences.edit()
            .putString(WORKSPACE, workspace)
            .putString(PLAN, encode(plan))
            .putString(TIME_ZONE, currentZone)
            .putString(DELIVERED, JSONObject(delivered).toString())
            .commit())
        resume(context)
    }

    @Synchronized
    fun clear(context: Context, workspace: String) {
        val preferences = preferences(context)
        if (preferences.getString(WORKSPACE, null) != workspace) return
        val notifications = notificationManager(context)
        for (item in savedPlan(preferences)) notifications.cancel(item.id, NOTIFICATION_ID)
        check(preferences.edit().remove(PLAN).remove(WORKSPACE).remove(TIME_ZONE).commit())
        alarmManager(context).cancel(wakeIntent(context))
    }

    @Synchronized
    fun resume(context: Context, rebase: Boolean = false) {
        val preferences = preferences(context)
        val zone = TimeZone.getDefault()
        val now = System.currentTimeMillis()
        val oldZone = preferences.getString(TIME_ZONE, null)
        val original = savedPlan(preferences)
        val plan = if (rebase || (oldZone != null && oldZone != zone.id)) {
            original.mapNotNull { it.inZone(zone) }
        } else {
            original
        }
        val delivered = delivered(preferences)
        val notifications = notificationManager(context)
        val active = plan.filter { now < it.expiresAt }
        val retained = active.mapTo(HashSet()) { it.id }
        for (item in original) {
            if (item.id !in retained) notifications.cancel(item.id, NOTIFICATION_ID)
        }
        delivered.values.removeAll { it <= now - LEDGER_GRACE_MILLIS }
        val alarm = wakeIntent(context)
        val manager = alarmManager(context)
        manager.cancel(alarm)

        if (notificationsEnabled(context) && notificationsAllowed(context)) {
            ensureNotificationChannel(notifications)
            val pending = active.filter { it.id !in delivered }
            for (item in pending) {
                if (item.at > now) continue
                if (post(context, notifications, item)) delivered[item.id] = item.expiresAt
            }
            val next = pending.filter { it.at > now }.minOfOrNull { it.at }
            if (next != null) schedule(context, manager, alarm, next)
        }
        check(preferences.edit()
            .putString(PLAN, encode(active))
            .putString(TIME_ZONE, zone.id)
            .putString(DELIVERED, JSONObject(delivered).toString())
            .commit())
    }

    fun permission(context: Context): Map<String, Boolean> = mapOf(
        "notifications_allowed" to notificationsAllowed(context),
        "exact_alarms_allowed" to exactAlarmsAllowed(context),
        "notifications_enabled" to notificationsEnabled(context),
        "exact_alarms_enabled" to exactAlarmsEnabled(context),
    )

    @Synchronized
    fun setPreferences(
        context: Context,
        notificationsEnabled: Boolean?,
        exactAlarmsEnabled: Boolean?,
    ): Map<String, Boolean> {
        val preferences = preferences(context)
        val editor = preferences.edit()
        if (notificationsEnabled != null) {
            editor.putBoolean(NOTIFICATIONS_ENABLED, notificationsEnabled)
        }
        if (exactAlarmsEnabled != null) {
            editor.putBoolean(EXACT_ALARMS_ENABLED, exactAlarmsEnabled)
        }
        check(editor.commit())
        if (notificationsEnabled == false) {
            val notifications = notificationManager(context)
            for (item in savedPlan(preferences)) {
                notifications.cancel(item.id, NOTIFICATION_ID)
            }
        }
        resume(context)
        return permission(context)
    }

    fun notificationsEnabled(context: Context): Boolean =
        preferences(context).getBoolean(NOTIFICATIONS_ENABLED, true)

    fun exactAlarmsEnabled(context: Context): Boolean =
        preferences(context).getBoolean(EXACT_ALARMS_ENABLED, true)

    fun notificationsAllowed(context: Context): Boolean {
        val manager = notificationManager(context)
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    fun exactAlarmsAllowed(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarmManager(context).canScheduleExactAlarms()

    private fun alarmManager(context: Context): AlarmManager =
        requireNotNull(context.getSystemService(AlarmManager::class.java))

    private fun notificationManager(context: Context): NotificationManager =
        requireNotNull(context.getSystemService(NotificationManager::class.java))

    private fun schedule(context: Context, manager: AlarmManager, wake: PendingIntent, timestamp: Long) {
        if (exactAlarmsEnabled(context) && exactAlarmsAllowed(context)) {
            try {
                manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timestamp, wake)
                return
            } catch (_: SecurityException) {
                // Special access may have been revoked between checking and scheduling.
            }
        }
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timestamp, wake)
    }

    private fun wakeIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, ReminderReceiver::class.java).setAction(WAKE_ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun ensureNotificationChannel(manager: NotificationManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL, "PlanTree 任务提醒", NotificationManager.IMPORTANCE_DEFAULT,
            ))
        }
    }

    @Suppress("DEPRECATION")
    private fun post(context: Context, manager: NotificationManager, item: Reminder): Boolean {
        val click = PendingIntent.getActivity(context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL)
        } else {
            Notification.Builder(context)
        }
        val notification = builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(item.title.take(160))
            .setContentText(item.body.take(300))
            .setContentIntent(click)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .build()
        if (!notificationsEnabled(context) || !notificationsAllowed(context)) return false
        return try {
            manager.notify(item.id, NOTIFICATION_ID, notification)
            true
        } catch (_: SecurityException) {
            false
        }
    }

    private fun preferences(context: Context): SharedPreferences =
        context.getSharedPreferences(STORE, Context.MODE_PRIVATE)

    private fun savedPlan(preferences: SharedPreferences): List<Reminder> =
        JSONArray(preferences.getString(PLAN, "[]") ?: "[]").let { encoded ->
            List(encoded.length()) { fromJson(encoded.getJSONObject(it)) }
        }

    private fun delivered(preferences: SharedPreferences): MutableMap<String, Long> =
        JSONObject(preferences.getString(DELIVERED, "{}") ?: "{}").let { encoded ->
            encoded.keys().asSequence().associateWithTo(mutableMapOf(), encoded::getLong)
        }

    private fun encode(plan: List<Reminder>): String = JSONArray(plan.map(Reminder::toJson)).toString()

    private fun fromJson(json: JSONObject): Reminder = Reminder(
        id = json.getString("id"), taskKey = json.getString("task_key"),
        at = json.getLong("at"), expiresAt = json.getLong("expires_at"),
        day = json.getString("day"), start = json.getInt("start_minute"),
        end = json.getInt("end_minute"), offset = json.getLong("offset_minutes"),
        title = json.getString("title"), body = json.getString("body"),
    )

    private data class Reminder(
        val id: String, val taskKey: String, val at: Long, val expiresAt: Long,
        val day: String, val start: Int, val end: Int, val offset: Long,
        val title: String, val body: String,
    ) {
        fun toJson(): JSONObject = JSONObject(mapOf(
            "id" to id, "task_key" to taskKey, "at" to at, "expires_at" to expiresAt,
            "day" to day, "start_minute" to start, "end_minute" to end, "offset_minutes" to offset,
            "title" to title, "body" to body,
        ))

        fun inZone(zone: TimeZone): Reminder? {
            val (year, month, date) = day.split('-').map(String::toInt)
            fun localTime(minute: Int): Long = GregorianCalendar(zone).apply {
                gregorianChange = Date(Long.MIN_VALUE)
                clear()
                set(year, month - 1, date, minute / 60, minute % 60, 0)
            }.timeInMillis
            return try {
                copy(at = Math.subtractExact(localTime(start), Math.multiplyExact(offset, 60_000L)),
                    expiresAt = localTime(end))
            } catch (_: ArithmeticException) {
                null
            }
        }
    }
}
