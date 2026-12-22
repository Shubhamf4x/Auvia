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
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

object Agenda {
    const val FIRE = "com.auvia.app.REMINDER"
    private const val CHANNEL = "reminders"
    private const val EARLY = 60_000L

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
        val old = reminders(read(context))
        val agenda = JSONObject(text)
        val fresh = reminders(agenda)
        val now = System.currentTimeMillis()
        val kept = fresh.map { it.getString("id") }.toSet()
        for (reminder in old) {
            alarms(context).cancel(alarm(context, reminder.getString("id")))
            if (reminder.getString("id") in kept && reminder.getLong("next") <= now) {
                notify(context, agenda, reminder)
            }
        }
        plan(context, agenda, fresh, now)
        AuviaWidget.refresh(context)
    }

    @Synchronized
    fun fire(context: Context, id: String?) {
        val agenda = read(context)
        val now = System.currentTimeMillis()
        val reminders = reminders(agenda)
        for (reminder in reminders) {
            val early = if (reminder.getString("id") == id) EARLY else 0
            if (reminder.getLong("next") <= now + early) {
                notify(context, agenda, reminder)
                reminder.put("next", nextTime(reminder, now + early) ?: Long.MAX_VALUE)
            }
        }
        val left = reminders.filter { it.getLong("next") != Long.MAX_VALUE }
        plan(context, agenda, left, null)
    }

    private fun plan(
        context: Context,
        agenda: JSONObject,
        reminders: List<JSONObject>,
        from: Long?,
    ) {
        val planned = JSONArray()
        for (reminder in reminders) {
            if (from != null) reminder.put("next", nextTime(reminder, from) ?: continue)
            planned.put(reminder)
            schedule(context, reminder.getString("id"), reminder.getLong("next"))
        }
        write(context, agenda.put("reminders", planned))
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

    private fun alarm(context: Context, id: String) = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, ReminderReceiver::class.java)
            .setAction(FIRE)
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
        val name = agenda.getString("remindersName")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.getSystemService(NotificationManager::class.java)
                .createNotificationChannel(
                    NotificationChannel(CHANNEL, name, NotificationManager.IMPORTANCE_HIGH),
                )
        }
        NotificationManagerCompat.from(context).notify(
            reminder.getString("id"),
            0,
            NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_reminder)
                .setContentTitle(reminder.getString("title"))
                .setContentText(name)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setAutoCancel(true)
                .setContentIntent(open(context, "/reminders-page"))
                .build(),
        )
    }
}
