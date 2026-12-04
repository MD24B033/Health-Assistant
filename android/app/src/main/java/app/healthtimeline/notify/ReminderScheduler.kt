package app.healthtimeline.notify

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import app.healthtimeline.HealthApp
import app.healthtimeline.model.Schemas
import app.healthtimeline.util.Dates
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * Keeps exactly one alarm set: the next moment anything is due. When it
 * fires, every event at that moment is shown and the following moment is
 * scheduled. Changing any setup simply re-plans, so no stale alarms survive.
 */
object ReminderScheduler {
    private const val PREFS = "reminder_scheduler"
    private const val KEY_NEXT = "nextAt"
    private const val ACTION_FIRE = "app.healthtimeline.REMINDER_FIRE"
    private const val HOUR_MS = 60L * 60 * 1000

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()

    /** Re-plan in the background (call after any change to reminders, routine, medications, appointments). */
    fun reschedule(context: Context) {
        val app = context.applicationContext
        scope.launch { rescheduleNow(app) }
    }

    suspend fun rescheduleNow(context: Context) = lock.withLock {
        planNext(context.applicationContext, System.currentTimeMillis())
    }

    /** Called by [ReminderReceiver] when the alarm fires. */
    suspend fun onAlarm(context: Context) = lock.withLock {
        val app = context.applicationContext
        val now = System.currentTimeMillis()
        val due = prefs(app).getLong(KEY_NEXT, 0L)
        if (due == 0L) {
            planNext(app, now)
            return@withLock
        }
        // Skip notifications that are more than an hour stale (phone was off, etc.).
        if (due >= now - HOUR_MS) {
            val events = ReminderPlanner.eventsBetween(loadInputs(), due, due, Dates.zone)
            events.forEach { Notifications.show(app, it) }
        }
        // If more moments were missed while waiting, they come next and fire at once.
        planNext(app, maxOf(due, now - HOUR_MS))
    }

    fun nextAt(context: Context): Long? =
        prefs(context).getLong(KEY_NEXT, 0L).takeIf { it > 0 }

    fun canScheduleExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
    }

    private suspend fun loadInputs(): PlannerInputs {
        val repo = HealthApp.repo
        return PlannerInputs(
            routine = repo.dao.routineItemsNow(),
            reminders = repo.dao.remindersNow(),
            medications = repo.recordsNow(Schemas.MEDICATION),
            appointments = repo.recordsNow(Schemas.APPOINTMENT),
        )
    }

    private suspend fun planNext(context: Context, after: Long) {
        val am = context.getSystemService(AlarmManager::class.java)
        val pi = fireIntent(context)
        val next = ReminderPlanner.next(loadInputs(), after, Dates.zone)
        if (next == null) {
            am.cancel(pi)
            prefs(context).edit().remove(KEY_NEXT).apply()
            return
        }
        val at = next.first
        prefs(context).edit().putLong(KEY_NEXT, at).apply()
        try {
            if (canScheduleExact(context)) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            } else {
                // Without the exact-alarm grant Android may delay this by a few minutes.
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            }
        } catch (e: SecurityException) {
            // The exact-alarm grant was revoked between the check and the call.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }

    private fun fireIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 0,
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_FIRE),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
