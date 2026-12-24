package com.auvia.app

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.text.format.DateFormat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Date

object Agenda {
    const val FIRE = "com.auvia.app.REMINDER"
    const val SNOOZE = "com.auvia.app.SNOOZE"
    const val DONE = "com.auvia.app.DONE"
    private const val CHANNEL = "reminders"
    private const val QUIET_CHANNEL = "reminders_quiet"
    private const val TASK_CHANNEL = "tasks"
    private const val EARLY = 5 * 60_000L
    private const val SLACK = 60_000L
    private const val TASK_STAYS = 60_000L
    private const val NEVER = Long.MAX_VALUE
    private const val MAX_ALARMS = 200

    private const val NAME = "agenda"

    private fun plain(context: Context) =
        context.getSharedPreferences("auvia_agenda", Context.MODE_PRIVATE)

    fun read(context: Context): JSONObject {
        val text = plain(context).getString(NAME, null)
            ?: runCatching { Safe.read(context, NAME) }.getOrNull()
        return JSONObject(text ?: "{}")
    }

    private fun write(context: Context, agenda: JSONObject) {
        val text = agenda.toString()
        val editor = plain(context).edit()
        runCatching { Safe.write(context, NAME, text) }
            .onSuccess { editor.remove(NAME) }
            .onFailure { editor.putString(NAME, text) }
        editor.commit()
    }

    private fun reminders(agenda: JSONObject): List<JSONObject> {
        val list = agenda.optJSONArray("reminders") ?: JSONArray()
        return List(list.length()) { list.getJSONObject(it) }
    }

    @Synchronized
    fun save(context: Context, text: String) {
        val now = System.currentTimeMillis()
        val old = reminders(read(context)).associateBy { it.getString("id") }
        val agenda = JSONObject(text)
        val fresh = reminders(agenda)
        for (id in old.keys - fresh.map { it.getString("id") }.toSet()) {
            alarms(context).cancel(alarm(context, id))
            NotificationManagerCompat.from(context).cancel(id, 0)
        }
        for (reminder in fresh) {
            val before = old[reminder.getString("id")]
            val same = before != null &&
                before.getLong("at") == reminder.getLong("at") &&
                before.getString("repeat") == reminder.getString("repeat")
            if (same) {
                for (key in listOf("next", "ring", "quiet", "snoozed")) {
                    if (before!!.has(key)) reminder.put(key, before.get(key))
                }
            } else if (before != null) {
                NotificationManagerCompat.from(context).cancel(reminder.getString("id"), 0)
            }
            if (!reminder.has("ring")) aim(reminder, now)
        }
        ringDue(context, agenda, fresh, now)
        AuviaWidget.refresh(context)
    }

    @Synchronized
    fun fire(context: Context, id: String?) {
        val agenda = read(context)
        val now = System.currentTimeMillis()
        val reminders = reminders(agenda)
        for (reminder in reminders) {
            if (!reminder.has("ring")) aim(reminder, now)
        }
        ringDue(context, agenda, reminders, now, id)
    }

    @Synchronized
    fun snooze(context: Context, id: String) = answer(context, id) { reminder, now ->
        reminder.put("ring", now + EARLY).put("quiet", true).put("snoozed", true)
    }

    @Synchronized
    fun finish(context: Context, id: String) = answer(context, id) { reminder, now ->
        aim(reminder, maxOf(now, reminder.getLong("next")))
    }

    private fun answer(context: Context, id: String, change: (JSONObject, Long) -> Unit) {
        NotificationManagerCompat.from(context).cancel(id, 0)
        val agenda = read(context)
        val reminders = reminders(agenda)
        val reminder = reminders.find { it.getString("id") == id } ?: return
        change(reminder, System.currentTimeMillis())
        plan(context, agenda, reminders)
    }

    private fun aim(reminder: JSONObject, after: Long) {
        val next = nextTime(reminder, after) ?: NEVER
        val early = next - EARLY
        reminder
            .put("next", next)
            .put("ring", if (next != NEVER && early > after) early else next)
            .put("quiet", false)
            .remove("snoozed")
    }

    private fun ringDue(
        context: Context,
        agenda: JSONObject,
        reminders: List<JSONObject>,
        now: Long,
        id: String? = null,
    ) {
        for (reminder in reminders) {
            val slack = if (reminder.getString("id") == id) SLACK else 0
            if (reminder.getLong("ring") > now + slack) continue
            notify(context, agenda, reminder)
            val next = reminder.getLong("next")
            if (reminder.optBoolean("task")) {
                reminder.put("ring", NEVER)
            } else if (now + slack < next && !reminder.optBoolean("snoozed")) {
                reminder.put("ring", next).put("quiet", true)
            } else {
                aim(reminder, maxOf(now, next))
            }
        }
        plan(context, agenda, reminders)
    }

    private fun plan(context: Context, agenda: JSONObject, reminders: List<JSONObject>) {
        write(context, agenda.put("reminders", JSONArray(reminders)))
        for ((index, reminder) in reminders.sortedBy { it.getLong("ring") }.withIndex()) {
            val id = reminder.getString("id")
            val ring = reminder.getLong("ring")
            if (ring == NEVER || index >= MAX_ALARMS) alarms(context).cancel(alarm(context, id))
            else schedule(context, id, ring)
        }
    }

    private fun nextTime(reminder: JSONObject, after: Long): Long? {
        val first = reminder.getLong("at")
        if (first > after) return first
        val (field, amount) = when (reminder.getString("repeat")) {
            "daily" -> Calendar.DATE to 1
            "weekly" -> Calendar.DATE to 7
            "monthly" -> Calendar.MONTH to 1
            else -> return null
        }
        val longest = amount * (if (field == Calendar.MONTH) 31L else 1L) * 86_400_000L
        var step = ((after - first) / longest).toInt()
        while (true) {
            val time = Calendar.getInstance().apply {
                timeInMillis = first
                add(field, amount * step)
            }.timeInMillis
            if (time > after) return time
            step++
        }
    }

    private fun alarms(context: Context) = context.getSystemService(AlarmManager::class.java)

    fun isOnTime(context: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarms(context).canScheduleExactAlarms()

    private fun alarm(context: Context, id: String, action: String = FIRE) =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, ReminderReceiver::class.java)
                .setAction(action)
                .setData(Uri.fromParts("reminder", id, null)),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun schedule(context: Context, id: String, time: Long) {
        if (isOnTime(context)) {
            alarms(context).setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP, time, alarm(context, id),
            )
        } else {
            alarms(context).setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP, time, alarm(context, id),
            )
        }
    }

    fun open(context: Context, route: String): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .setData(Uri.fromParts("auvia", route, null))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun notify(context: Context, agenda: JSONObject, reminder: JSONObject) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val id = reminder.getString("id")
        val next = reminder.getLong("next")
        val quiet = reminder.getBoolean("quiet")
        val task = reminder.optBoolean("task")
        val left = next + TASK_STAYS - System.currentTimeMillis()
        if (task && left <= 0) return
        val channel = when {
            task -> TASK_CHANNEL
            quiet -> QUIET_CHANNEL
            else -> CHANNEL
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val name = agenda.getString("remindersName")
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_HIGH),
            )
            manager.createNotificationChannel(
                NotificationChannel(
                    TASK_CHANNEL,
                    agenda.optString("tasksName", name),
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
            manager.createNotificationChannel(
                NotificationChannel(
                    QUIET_CHANNEL,
                    "$name (${agenda.optString("silent")})",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    setSound(null, null)
                    enableVibration(false)
                },
            )
        }
        NotificationManagerCompat.from(context).notify(
            id,
            0,
            NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_reminder)
                .setContentTitle(reminder.getString("title"))
                .setContentText(DateFormat.getTimeFormat(context).format(Date(next)))
                .setWhen(next)
                .setShowWhen(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setDefaults(if (quiet) 0 else NotificationCompat.DEFAULT_ALL)
                .setAutoCancel(true)
                .setContentIntent(open(context, if (task) "/tasks-page" else "/reminders-page"))
                .apply {
                    if (task) {
                        setTimeoutAfter(left)
                    } else {
                        addAction(0, agenda.optString("snooze"), alarm(context, id, SNOOZE))
                        addAction(0, agenda.optString("done"), alarm(context, id, DONE))
                    }
                }
                .build(),
        )
    }
}
