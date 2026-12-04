package app.healthtimeline.notify

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.RemoteInput
import androidx.core.content.ContextCompat
import app.healthtimeline.R
import app.healthtimeline.ui.MainActivity

/**
 * Builds the reminder notifications. Logging happens right in the
 * notification where possible:
 *  - mood: Low / Okay / Good buttons
 *  - sleep and today's win: type the answer into the notification
 *  - routine items and medication doses: a Done / Taken button
 */
object Notifications {
    const val CH_LOGGING = "logging"
    const val CH_ROUTINE = "routine"
    const val CH_MEDS = "medications"
    const val CH_APPTS = "appointments"
    const val CH_CONFIRM = "confirmations"

    const val ACTION_MOOD = "app.healthtimeline.action.MOOD"
    const val ACTION_SLEEP = "app.healthtimeline.action.SLEEP"
    const val ACTION_WIN = "app.healthtimeline.action.WIN"
    const val ACTION_DONE = "app.healthtimeline.action.DONE"

    const val EXTRA_DATE = "date"
    const val EXTRA_NOTIFICATION = "notificationId"
    const val EXTRA_VALUE = "value"
    const val EXTRA_KEY = "itemKey"
    const val KEY_TEXT = "reply"

    fun createChannels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannels(
            listOf(
                NotificationChannel(CH_LOGGING, "Daily logging", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "Mood, sleep, win and daily log reminders" },
                NotificationChannel(CH_ROUTINE, "Routine", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "Start of routine items you marked for a reminder" },
                NotificationChannel(CH_MEDS, "Medications", NotificationManager.IMPORTANCE_HIGH)
                    .apply { description = "Dose reminders" },
                NotificationChannel(CH_APPTS, "Appointments", NotificationManager.IMPORTANCE_HIGH)
                    .apply { description = "Upcoming appointments" },
                NotificationChannel(CH_CONFIRM, "Confirmations", NotificationManager.IMPORTANCE_LOW)
                    .apply { description = "Short \"saved\" messages after logging from a notification" },
            ),
        )
    }

    fun canPost(context: Context): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
    }

    @SuppressLint("MissingPermission") // checked by canPost
    fun show(context: Context, e: ReminderEvent) {
        if (!canPost(context)) return
        val channel = when (e.kind) {
            EventKind.MEDICATION -> CH_MEDS
            EventKind.APPOINTMENT -> CH_APPTS
            EventKind.ROUTINE -> CH_ROUTINE
            else -> CH_LOGGING
        }
        val id = e.notificationId
        val b = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_health)
            .setContentTitle(e.title)
            .setAutoCancel(true)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(if (channel == CH_MEDS || channel == CH_APPTS) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT)
            .setContentIntent(openApp(context, id, MainActivity.OPEN_TODAY))
        if (e.text.isNotBlank()) {
            b.setContentText(e.text).setStyle(NotificationCompat.BigTextStyle().bigText(e.text))
        }

        when (e.kind) {
            EventKind.MOOD -> listOf(2 to "😞 Low", 3 to "😐 Okay", 4 to "🙂 Good").forEachIndexed { i, (value, label) ->
                b.addAction(0, label, action(context, ACTION_MOOD, e, i) { putExtra(EXTRA_VALUE, value) })
            }
            EventKind.SLEEP -> b.addAction(reply(context, ACTION_SLEEP, e, "Log hours", "Hours slept, e.g. 7.5"))
            EventKind.WIN -> b.addAction(reply(context, ACTION_WIN, e, "Write it", "Today's win"))
            EventKind.ROUTINE -> b.addAction(0, "Done", action(context, ACTION_DONE, e, 0) { putExtra(EXTRA_KEY, e.refId) })
            EventKind.MEDICATION -> b.addAction(0, "Taken", action(context, ACTION_DONE, e, 0) { putExtra(EXTRA_KEY, "med:${e.refId}:${e.extra}") })
            EventKind.LOG, EventKind.CUSTOM, EventKind.APPOINTMENT -> Unit
        }
        NotificationManagerCompat.from(context).notify(id, b.build())
    }

    /** Replaces a notification with a short confirmation that disappears by itself. */
    @SuppressLint("MissingPermission")
    fun confirm(context: Context, notificationId: Int, text: String) {
        if (!canPost(context)) return
        val n = NotificationCompat.Builder(context, CH_CONFIRM)
            .setSmallIcon(R.drawable.ic_stat_health)
            .setContentTitle(text)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setAutoCancel(true)
            .setTimeoutAfter(4000)
            .setContentIntent(openApp(context, notificationId, MainActivity.OPEN_TODAY))
            .build()
        NotificationManagerCompat.from(context).notify(notificationId, n)
    }

    private fun baseIntent(context: Context, actionName: String, e: ReminderEvent) =
        Intent(context, ActionReceiver::class.java)
            .setAction(actionName)
            .putExtra(EXTRA_DATE, e.date)
            .putExtra(EXTRA_NOTIFICATION, e.notificationId)

    private fun action(context: Context, actionName: String, e: ReminderEvent, index: Int, extras: Intent.() -> Unit): PendingIntent =
        PendingIntent.getBroadcast(
            context, e.notificationId * 8 + index,
            baseIntent(context, actionName, e).apply(extras),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun reply(context: Context, actionName: String, e: ReminderEvent, label: String, hint: String): NotificationCompat.Action {
        // A reply action's intent must be mutable so the system can attach the typed text.
        val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val pi = PendingIntent.getBroadcast(
            context, e.notificationId * 8 + 7,
            baseIntent(context, actionName, e),
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        )
        val input = RemoteInput.Builder(KEY_TEXT).setLabel(hint).build()
        return NotificationCompat.Action.Builder(R.drawable.ic_stat_health, label, pi)
            .addRemoteInput(input)
            .setAllowGeneratedReplies(false)
            .build()
    }

    fun openApp(context: Context, requestCode: Int, target: String): PendingIntent =
        PendingIntent.getActivity(
            context, requestCode,
            Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_OPEN, target)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
}
