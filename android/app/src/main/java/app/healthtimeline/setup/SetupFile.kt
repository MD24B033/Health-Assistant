package app.healthtimeline.setup

import app.healthtimeline.data.Completion
import app.healthtimeline.data.CounterValue
import app.healthtimeline.data.DayLog
import app.healthtimeline.data.RecordEntity
import kotlinx.serialization.Serializable

/**
 * A portable description of how someone wants the app set up: their routine,
 * habits, counters, guide, reminders, settings and (optionally) medications.
 * Templates in assets/templates are SetupFiles, and anyone can export theirs.
 */
@Serializable
data class SetupFile(
    val format: String = FORMAT,
    val version: Int = 1,
    val name: String = "",
    val description: String = "",
    val settings: Map<String, String> = emptyMap(),
    val routine: List<SetupRoutineItem> = emptyList(),
    val habits: List<SetupHabit> = emptyList(),
    val counters: List<SetupCounter> = emptyList(),
    val guide: List<SetupGuide> = emptyList(),
    val reminders: List<SetupReminder> = emptyList(),
    /** Each entry is a medication record's fields (see Schemas.medication). */
    val medications: List<Map<String, String>> = emptyList(),
) {
    companion object {
        const val FORMAT = "health-timeline-setup"
    }
}

@Serializable
data class SetupRoutineItem(
    val id: String,
    /** "HH:mm" */
    val time: String,
    val minutes: Int,
    val title: String,
    val detail: String = "",
    val kind: String = "other",
    /** "daily", "weekdays", "weekends" or "mon,wed,fri" */
    val days: String = "daily",
    val remind: Boolean = false,
)

@Serializable
data class SetupHabit(val id: String, val title: String, val detail: String = "")

@Serializable
data class SetupCounter(val id: String, val label: String, val emoji: String = "•")

@Serializable
data class SetupGuide(val title: String, val points: List<String>)

@Serializable
data class SetupReminder(
    val id: String,
    /** mood, sleep, win, log, custom */
    val type: String,
    val time: String,
    val days: String = "daily",
    val title: String,
    val message: String = "",
    val enabled: Boolean = true,
)

/** Everything: the setup plus every logged day and record. */
@Serializable
data class Backup(
    val format: String = FORMAT,
    val version: Int = 1,
    val exportedAt: String,
    val setup: SetupFile,
    val dayLogs: List<DayLog>,
    val completions: List<Completion>,
    val counterValues: List<CounterValue>,
    val records: List<RecordEntity>,
) {
    companion object {
        const val FORMAT = "health-timeline-backup"
    }
}
