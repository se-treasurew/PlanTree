package com.plantree.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            ReminderSchedule.resume(context, rebase = intent.action == Intent.ACTION_TIMEZONE_CHANGED)
        } catch (error: Exception) {
            // Logs identify the failing operation without exposing task text.
            Log.w("PlanTreeReminders", "Could not restore reminders: ${error.javaClass.simpleName}")
        }
    }
}
