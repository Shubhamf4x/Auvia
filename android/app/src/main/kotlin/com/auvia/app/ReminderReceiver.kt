package com.auvia.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.data?.schemeSpecificPart
        when (intent.action) {
            Agenda.SNOOZE -> Agenda.snooze(context, id ?: return)
            Agenda.DONE -> Agenda.finish(context, id ?: return)
            else -> Agenda.fire(context, id)
        }
    }
}
