package app.healthtimeline.data

import androidx.room.Entity
import androidx.room.Index
import androidx.room.PrimaryKey
import kotlinx.serialization.Serializable

// Every table carries updatedAt (and records a deleted flag) so a sync layer can
// be added later without a schema rewrite: last-write-wins per row.

/** One row per calendar day: the daily check-in. */
@Serializable
@Entity(tableName = "day_log")
data class DayLog(
    @PrimaryKey val date: String,
    val mood: Int? = null,
    val energy: Int? = null,
    val stress: Int? = null,
    val connected: Int? = null,
    val sleepHours: Double? = null,
    val exerciseMin: Int? = null,
    val socialMin: Int? = null,
    val daydreamMin: Int? = null,
    val screenMin: Int? = null,
    val weight: Double? = null,
    val waist: Double? = null,
    val restingHr: Int? = null,
    val bpSys: Int? = null,
    val bpDia: Int? = null,
    val win: String? = null,
    val note: String? = null,
    val foodSpend: Double? = null,
    val updatedAt: Long = 0,
)

/**
 * A ticked item on a day: a routine item id, a habit id, or a medication dose
 * ("med:<recordId>:<HH:mm>").
 */
@Serializable
@Entity(tableName = "completion", primaryKeys = ["date", "itemKey"])
data class Completion(
    val date: String,
    val itemKey: String,
    val done: Boolean,
    val updatedAt: Long = 0,
)

/** How many times a "caught it" counter was tapped on a day. */
@Serializable
@Entity(tableName = "counter_value", primaryKeys = ["date", "counterId"])
data class CounterValue(
    val date: String,
    val counterId: String,
    val value: Int,
    val updatedAt: Long = 0,
)

// ---------- user-configurable setup ----------

@Entity(tableName = "routine_item")
data class RoutineItem(
    @PrimaryKey val id: String,
    val startMinute: Int,
    val durationMinutes: Int,
    val title: String,
    val detail: String = "",
    /** wake, training, hygiene, meal, study, rest, sleep, work, other */
    val kind: String = "other",
    val daysMask: Int = 0b1111111,
    val remind: Boolean = false,
    val updatedAt: Long = 0,
)

@Entity(tableName = "habit")
data class Habit(
    @PrimaryKey val id: String,
    val title: String,
    val detail: String = "",
    val sortOrder: Int = 0,
    val active: Boolean = true,
    val updatedAt: Long = 0,
)

@Entity(tableName = "counter")
data class Counter(
    @PrimaryKey val id: String,
    val label: String,
    val emoji: String = "•",
    val sortOrder: Int = 0,
    val active: Boolean = true,
    val updatedAt: Long = 0,
)

/** A titled block of personal guidance; body is one point per line. */
@Entity(tableName = "guide_section")
data class GuideSection(
    @PrimaryKey val id: String,
    val title: String,
    val body: String,
    val sortOrder: Int = 0,
    val updatedAt: Long = 0,
)

/** A daily logging reminder. type is one of [ReminderType]. */
@Entity(tableName = "reminder")
data class Reminder(
    @PrimaryKey val id: String,
    val type: String,
    val minuteOfDay: Int,
    val daysMask: Int = 0b1111111,
    val title: String,
    val message: String = "",
    val enabled: Boolean = true,
    val updatedAt: Long = 0,
)

object ReminderType {
    /** Mood with one-tap Low / Okay / Good buttons. */
    const val MOOD = "mood"
    /** Hours slept, typed straight into the notification. */
    const val SLEEP = "sleep"
    /** Today's win, typed straight into the notification. */
    const val WIN = "win"
    /** Opens the full daily log. */
    const val LOG = "log"
    /** Any custom nudge; tapping opens the app. */
    const val CUSTOM = "custom"

    val all = listOf(MOOD, SLEEP, WIN, LOG, CUSTOM)
    fun label(t: String) = when (t) {
        MOOD -> "Mood check (one-tap buttons)"
        SLEEP -> "Sleep hours (type in notification)"
        WIN -> "Today's win (type in notification)"
        LOG -> "Open daily log"
        else -> "Custom reminder"
    }
}

// ---------- records ----------

/**
 * Medications, appointments, symptoms, lab results, notes, thought records and
 * WOOP plans share one table. Fields live in [data] as a JSON object of
 * strings; [app.healthtimeline.model.Schemas] describes each type's fields.
 */
@Serializable
@Entity(tableName = "record", indices = [Index("type"), Index("sortTime")])
data class RecordEntity(
    @PrimaryKey val id: String,
    val type: String,
    val sortTime: Long,
    val data: String,
    val updatedAt: Long = 0,
    val deleted: Boolean = false,
)

/** Key-value app settings (profile name, study plan, support line, ...). */
@Entity(tableName = "setting")
data class Setting(
    @PrimaryKey val name: String,
    val value: String,
)
