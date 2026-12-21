package com.auvia.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Agenda.fire(context, intent.data?.schemeSpecificPart)
    }
}
