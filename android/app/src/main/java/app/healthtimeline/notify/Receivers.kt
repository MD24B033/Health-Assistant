package app.healthtimeline.notify

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.RemoteInput
import app.healthtimeline.HealthApp
import app.healthtimeline.util.Dates
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** Runs [block] off the main thread while keeping the receiver alive. */
private fun BroadcastReceiver.runAsync(block: suspend () -> Unit) {
    val pending = goAsync()
    CoroutineScope(Dispatchers.IO).launch {
        try {
            block()
        } finally {
            pending.finish()
        }
    }
}

/** The single reminder alarm fired. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        runAsync { ReminderScheduler.onAlarm(app) }
    }
}

/** Reboot, app update, clock or time-zone change, or exact-alarm grant: re-plan. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        runAsync { ReminderScheduler.rescheduleNow(app) }
    }
}

/** A button or typed reply on a reminder notification. */
class ActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        runAsync { handle(app, intent) }
    }

    private suspend fun handle(context: Context, intent: Intent) {
        val repo = HealthApp.repo
        val date = intent.getStringExtra(Notifications.EXTRA_DATE)?.let { Dates.parseKey(it) } ?: Dates.today()
        val notificationId = intent.getIntExtra(Notifications.EXTRA_NOTIFICATION, 0)

        when (intent.action) {
            Notifications.ACTION_MOOD -> {
                val value = intent.getIntExtra(Notifications.EXTRA_VALUE, 3).coerceIn(1, 5)
                repo.updateDayLog(date) { it.copy(mood = value) }
                Notifications.confirm(context, notificationId, "Mood logged")
            }
            Notifications.ACTION_SLEEP -> {
                val text = replyText(intent)
                val hours = parseHours(text)
                if (hours != null) {
                    repo.updateDayLog(date) { it.copy(sleepHours = hours) }
                    Notifications.confirm(context, notificationId, "Sleep logged: ${formatHours(hours)} h")
                } else {
                    Notifications.confirm(context, notificationId, "Couldn't read \"${text.orEmpty()}\". Tap to log in the app.")
                }
            }
            Notifications.ACTION_WIN -> {
                val text = replyText(intent)
                if (!text.isNullOrBlank()) {
                    repo.updateDayLog(date) { log ->
                        val previous = log.win.orEmpty()
                        log.copy(win = if (previous.isBlank()) text else previous + "\n" + text)
                    }
                    Notifications.confirm(context, notificationId, "Saved. Nice one.")
                } else {
                    Notifications.confirm(context, notificationId, "Nothing to save")
                }
            }
            Notifications.ACTION_DONE -> {
                val key = intent.getStringExtra(Notifications.EXTRA_KEY) ?: return
                repo.setDone(date, key, true)
                Notifications.confirm(context, notificationId, "Marked done")
            }
        }
    }

    private fun replyText(intent: Intent): String? =
        RemoteInput.getResultsFromIntent(intent)?.getCharSequence(Notifications.KEY_TEXT)?.toString()?.trim()

    companion object {
        /** "7.5", "7,5", "7.5h", "7 h" → hours; also "7:30" → 7.5. */
        fun parseHours(text: String?): Double? {
            if (text.isNullOrBlank()) return null
            val t = text.trim().lowercase().replace(',', '.')
            Dates.parseHm(t)?.let { return it / 60.0 }
            val number = Regex("""\d+(\.\d+)?""").find(t)?.value?.toDoubleOrNull() ?: return null
            return number.takeIf { it in 0.0..24.0 }
        }

        fun formatHours(h: Double): String = if (h == Math.floor(h)) h.toInt().toString() else "%.1f".format(h)
    }
}
