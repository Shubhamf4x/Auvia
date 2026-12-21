package com.auvia.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

class AuviaWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { manager.updateAppWidget(it, views(context)) }
    }

    companion object {
        private val ROWS = intArrayOf(R.id.task1, R.id.task2, R.id.task3, R.id.task4)

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val widgets = manager.getAppWidgetIds(ComponentName(context, AuviaWidget::class.java))
            if (widgets.isNotEmpty()) manager.updateAppWidget(widgets, views(context))
        }

        private fun today(agenda: JSONObject): List<String> {
            val midnight = Calendar.getInstance().apply {
                add(Calendar.DATE, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            val tasks = agenda.optJSONArray("tasks") ?: JSONArray()
            return List(tasks.length()) { tasks.getJSONObject(it) }
                .filter { it.getLong("due") < midnight }
                .sortedBy { it.getLong("due").let { due -> if (due == 0L) midnight else due } }
                .map { it.getString("title") }
        }

        private fun views(context: Context): RemoteViews {
            val agenda = Agenda.read(context)
            val look = agenda.optJSONObject("widget") ?: JSONObject()
            val text = look.optInt("text", 0xFF171B26.toInt())
            val faint = look.optInt("faint", 0xFF5A6478.toInt())
            val accent = look.optInt("accent", 0xFF5B34E8.toInt())
            val tasks = today(agenda)
            return RemoteViews(context.packageName, R.layout.widget).apply {
                setInt(
                    R.id.background, "setColorFilter", look.optInt("back", 0xFFFFFFFF.toInt()),
                )
                setTextViewText(R.id.title, look.optString("title", "Auvia"))
                setTextColor(R.id.title, text)
                setTextViewText(R.id.count, if (tasks.isEmpty()) "" else "${tasks.size}")
                setTextColor(R.id.count, accent)
                setTextViewText(R.id.empty, look.optString("empty"))
                setTextColor(R.id.empty, faint)
                setViewVisibility(R.id.empty, if (tasks.isEmpty()) View.VISIBLE else View.GONE)
                ROWS.forEachIndexed { index, row ->
                    val task = tasks.getOrNull(index)
                    setViewVisibility(row, if (task == null) View.GONE else View.VISIBLE)
                    setTextViewText(row, "○  ${task.orEmpty()}")
                    setTextColor(row, text)
                }
                for ((button, route, label) in listOf(
                    Triple(R.id.scan, "/scan", "scan"),
                    Triple(R.id.add, "/task-new", "add"),
                )) {
                    setInt(button, "setColorFilter", accent)
                    setContentDescription(button, look.optString(label))
                    setOnClickPendingIntent(button, Agenda.open(context, route))
                }
                setOnClickPendingIntent(R.id.root, Agenda.open(context, "/tasks-page"))
            }
        }
    }
}
