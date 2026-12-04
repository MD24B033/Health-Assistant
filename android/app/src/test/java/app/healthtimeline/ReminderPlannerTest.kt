package app.healthtimeline

import app.healthtimeline.data.Reminder
import app.healthtimeline.data.ReminderType
import app.healthtimeline.data.RoutineItem
import app.healthtimeline.model.Rec
import app.healthtimeline.notify.ActionReceiver
import app.healthtimeline.notify.EventKind
import app.healthtimeline.notify.PlannerInputs
import app.healthtimeline.notify.ReminderPlanner
import app.healthtimeline.util.Dates
import app.healthtimeline.util.DaysMask
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

class ReminderPlannerTest {
    private val zone = ZoneId.of("Asia/Kolkata")
    private val monday = LocalDate.of(2026, 11, 30)
    private fun at(d: LocalDate, h: Int, m: Int) = d.atStartOfDay(zone).plusMinutes(h * 60L + m).toInstant().toEpochMilli()

    private val inputs = PlannerInputs(
        routine = listOf(
            RoutineItem("gym", 16 * 60 + 45, 45, "Gym", kind = "training", daysMask = DaysMask.parse("mon,wed,fri"), remind = true),
            RoutineItem("lunch", 12 * 60 + 30, 40, "Lunch", kind = "meal", remind = false),
        ),
        reminders = listOf(
            Reminder("mood", ReminderType.MOOD, 12 * 60 + 35, title = "Mood"),
            Reminder("off", ReminderType.WIN, 12 * 60 + 35, title = "Disabled", enabled = false),
        ),
        medications = listOf(
            Rec("med-1", "medication", 0, mapOf("name" to "Vit D", "status" to "active", "times" to "08:00, 21:00"), 0),
            Rec("med-2", "medication", 0, mapOf("name" to "Old", "status" to "stopped", "times" to "09:00"), 0),
        ),
        appointments = emptyList(),
    )

    @Test fun nextEventAfterMorningIsMedication() {
        val next = ReminderPlanner.next(inputs, at(monday, 7, 0), zone)!!
        assertEquals(at(monday, 8, 0), next.first)
        assertEquals(listOf(EventKind.MEDICATION), next.second.map { it.kind })
        assertEquals("08:00", next.second.single().extra)
    }

    @Test fun reminderOnlyOnItsDaysAndNotWhenDisabledOrStopped() {
        val tuesday = monday.plusDays(1)
        val events = ReminderPlanner.eventsBetween(inputs, at(tuesday, 0, 0), at(tuesday, 23, 59), zone)
        assertTrue(events.none { it.refId == "gym" })
        assertTrue(events.none { it.refId == "off" || it.refId == "med-2" || it.refId == "lunch" })
        val midnight = at(tuesday, 0, 0)
        assertEquals(listOf("08:00", "12:35", "21:00"), events.map { Dates.hm(((it.at - midnight) / 60_000).toInt()) })
    }

    @Test fun eventsStrictlyAfterCursor() {
        val next = ReminderPlanner.next(inputs, at(monday, 8, 0), zone)!!
        assertEquals(at(monday, 12, 35), next.first)
    }

    @Test fun appointmentLeadTime() {
        val appt = Rec("a1", "appointment", 0, mapOf("when" to "2026-12-02T10:00", "remindBefore" to "60", "reason" to "Dermatologist"), 0)
        val inp = PlannerInputs(emptyList(), emptyList(), emptyList(), listOf(appt))
        val events = ReminderPlanner.eventsBetween(
            inp,
            Dates.storedMillis("2026-12-01T00:00"),
            Dates.storedMillis("2026-12-03T00:00"),
            ZoneId.systemDefault(),
        )
        assertEquals(1, events.size)
        assertEquals(Dates.storedMillis("2026-12-02T10:00") - 60 * 60_000, events[0].at)
    }

    @Test fun nothingToScheduleReturnsNull() {
        assertNull(ReminderPlanner.next(PlannerInputs(emptyList(), emptyList(), emptyList(), emptyList()), 0, zone))
    }

    @Test fun daysMaskRoundTrip() {
        assertEquals("daily", DaysMask.format(DaysMask.parse("daily")))
        assertEquals("weekdays", DaysMask.format(DaysMask.parse("weekdays")))
        assertEquals("mon,wed,fri", DaysMask.format(DaysMask.parse("Mon, Wed, Fri")))
    }

    @Test fun parsesSleepReplies() {
        assertEquals(7.5, ActionReceiver.parseHours("7.5")!!, 0.001)
        assertEquals(7.5, ActionReceiver.parseHours("7,5 h")!!, 0.001)
        assertEquals(6.5, ActionReceiver.parseHours("6:30")!!, 0.001)
        assertNull(ActionReceiver.parseHours("lots"))
        assertNull(ActionReceiver.parseHours("30"))
    }
}
