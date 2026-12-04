package app.healthtimeline.notify

import app.healthtimeline.data.Reminder
import app.healthtimeline.data.ReminderType
import app.healthtimeline.data.RoutineItem
import app.healthtimeline.model.Rec
import app.healthtimeline.util.Dates
import app.healthtimeline.util.DaysMask
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

enum class EventKind { ROUTINE, MOOD, SLEEP, WIN, LOG, CUSTOM, MEDICATION, APPOINTMENT }

/** One notification that should appear at [at]. */
data class ReminderEvent(
    val at: Long,
    val kind: EventKind,
    val refId: String,
    val title: String,
    val text: String,
    /** The day this event belongs to (what a tap or action logs against). */
    val date: String,
    /** Extra discriminator, e.g. the dose time "08:00" for medications. */
    val extra: String = "",
) {
    val notificationId: Int get() = "$kind|$refId|$date|$extra".hashCode()
}

data class PlannerInputs(
    val routine: List<RoutineItem>,
    val reminders: List<Reminder>,
    val medications: List<Rec>,
    val appointments: List<Rec>,
)

/**
 * Pure function from the user's setup to concrete notification times. No
 * Android types, so it is unit-tested on the JVM (see ReminderPlannerTest).
 */
object ReminderPlanner {
    private const val DAY_MS = 24L * 60 * 60 * 1000
    const val DEFAULT_APPOINTMENT_LEAD_MIN = 120.0

    fun kindOf(type: String): EventKind = when (type) {
        ReminderType.MOOD -> EventKind.MOOD
        ReminderType.SLEEP -> EventKind.SLEEP
        ReminderType.WIN -> EventKind.WIN
        ReminderType.LOG -> EventKind.LOG
        else -> EventKind.CUSTOM
    }

    /** All events with from <= at <= to, sorted by time. */
    fun eventsBetween(inputs: PlannerInputs, from: Long, to: Long, zone: ZoneId): List<ReminderEvent> {
        val out = mutableListOf<ReminderEvent>()
        var day: LocalDate = Instant.ofEpochMilli(from).atZone(zone).toLocalDate()
        val lastDay: LocalDate = Instant.ofEpochMilli(to).atZone(zone).toLocalDate()

        while (!day.isAfter(lastDay)) {
            val d = day
            val dow = d.dayOfWeek
            val key = d.toString()
            fun at(minute: Int) = d.atStartOfDay(zone).plusMinutes(minute.toLong()).toInstant().toEpochMilli()

            for (r in inputs.routine) {
                if (r.remind && DaysMask.includes(r.daysMask, dow)) {
                    out += ReminderEvent(at(r.startMinute), EventKind.ROUTINE, r.id, r.title, r.detail, key)
                }
            }
            for (r in inputs.reminders) {
                if (r.enabled && DaysMask.includes(r.daysMask, dow)) {
                    out += ReminderEvent(at(r.minuteOfDay), kindOf(r.type), r.id, r.title, r.message, key)
                }
            }
            for (m in inputs.medications) {
                if (m.s("status").ifBlank { "active" } != "active") continue
                val detail = listOf(m.s("dose"), m.s("frequency")).filter { it.isNotBlank() }.joinToString(" · ")
                for (t in Dates.parseTimes(m.s("times"))) {
                    out += ReminderEvent(at(t), EventKind.MEDICATION, m.id, "Time for ${m.s("name")}", detail, key, Dates.hm(t))
                }
            }
            day = day.plusDays(1)
        }

        for (a in inputs.appointments) {
            val start = Dates.storedMillis(a.s("when"))
            if (start <= 0) continue
            val lead = (a.num("remindBefore") ?: DEFAULT_APPOINTMENT_LEAD_MIN).coerceAtLeast(0.0)
            val at = start - (lead * 60_000).toLong()
            val title = a.s("reason").ifBlank { a.s("doctor") }.ifBlank { "Appointment" }
            val text = listOf(Dates.fmtStored(a.s("when")), a.s("doctor"), a.s("place")).filter { it.isNotBlank() }.joinToString(" · ")
            out += ReminderEvent(at, EventKind.APPOINTMENT, a.id, "Coming up: $title", text, Dates.dateOf(start).toString())
        }

        return out.filter { it.at in from..to }.sortedWith(compareBy({ it.at }, { it.kind.ordinal }, { it.title }))
    }

    /** The earliest moment strictly after [after] that has events, with all of its events. */
    fun next(inputs: PlannerInputs, after: Long, zone: ZoneId): Pair<Long, List<ReminderEvent>>? {
        val events = eventsBetween(inputs, after + 1, after + 8 * DAY_MS, zone)
        val first = events.firstOrNull() ?: return null
        return first.at to events.filter { it.at == first.at }
    }
}
