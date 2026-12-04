package app.healthtimeline.model

import app.healthtimeline.util.Dates
import java.time.LocalDate

/** A record as the UI sees it: an id, a type and string fields. */
data class Rec(
    val id: String,
    val type: String,
    val sortTime: Long,
    val fields: Map<String, String>,
    val updatedAt: Long,
) {
    fun s(k: String): String = fields[k].orEmpty()
    fun num(k: String): Double? = fields[k]?.replace(',', '.')?.toDoubleOrNull()
    fun list(k: String): List<String> = s(k).split(",").map { it.trim() }.filter { it.isNotEmpty() }
}

enum class FieldType { TEXT, MULTILINE, NUMBER, DATE, DATETIME, SELECT, SLIDER, CHIPS, TIMES }

data class Field(
    val key: String,
    val label: String,
    val type: FieldType = FieldType.TEXT,
    val required: Boolean = false,
    val hint: String = "",
    val options: List<Pair<String, String>> = emptyList(),
    val min: Int = 0,
    val max: Int = 10,
    val step: Int = 1,
    val default: () -> String = { "" },
)

data class Schema(
    val type: String,
    val label: String,
    val one: String,
    val emoji: String,
    val intro: String = "",
    val fields: List<Field>,
    /** Field holding the date used for sorting and the timeline. */
    val dateField: String?,
    val title: (Rec) -> String,
    val subtitle: (Rec) -> String,
    val badge: (Rec) -> String = { "" },
)

object Patterns {
    val all = listOf(
        "rumination" to "Rumination / replaying",
        "perfectionism" to "Perfectionism / should",
        "allornothing" to "All-or-nothing",
        "mindreading" to "Mind-reading",
        "catastrophising" to "Catastrophising",
        "jealousy" to "Jealousy / possessiveness",
        "ego" to "Ego / feeling disrespected",
        "daydream" to "Escape daydream",
        "selfcritic" to "Harsh self-criticism",
    )
    fun label(id: String) = all.firstOrNull { it.first == id }?.second ?: id
}

object Schemas {
    const val MEDICATION = "medication"
    const val APPOINTMENT = "appointment"
    const val SYMPTOM = "symptom"
    const val LAB = "lab"
    const val NOTE = "note"
    const val THOUGHT = "thought"
    const val WOOP = "woop"

    private fun today() = Dates.key(LocalDate.now())
    private fun now() = Dates.nowStoreDateTime()
    private fun join(vararg parts: String) = parts.filter { it.isNotBlank() }.joinToString(" · ")

    val medication = Schema(
        type = MEDICATION, label = "Medications", one = "medication or supplement", emoji = "💊",
        fields = listOf(
            Field("name", "Name", required = true),
            Field("dose", "Dose", hint = "e.g. 500 mg"),
            Field("frequency", "How often", hint = "e.g. once at night"),
            Field("times", "Reminder times", FieldType.TIMES, hint = "e.g. 08:00, 21:00 (leave empty for no reminder)"),
            Field("kind", "Type", FieldType.SELECT, options = listOf("medication" to "Medication", "supplement" to "Supplement", "topical" to "Skin / topical"), default = { "medication" }),
            Field("status", "Status", FieldType.SELECT, options = listOf("active" to "Taking now", "paused" to "Paused", "stopped" to "Stopped"), default = { "active" }),
            Field("startDate", "Started", FieldType.DATE, default = { today() }),
            Field("endDate", "Stopped", FieldType.DATE),
            Field("reason", "What it is for"),
            Field("notes", "Notes / side effects", FieldType.MULTILINE),
        ),
        dateField = "startDate",
        title = { it.s("name") },
        subtitle = { join(it.s("dose"), it.s("frequency"), it.s("times")) },
        badge = { mapOf("active" to "Taking", "paused" to "Paused", "stopped" to "Stopped")[it.s("status")].orEmpty() },
    )

    val appointment = Schema(
        type = APPOINTMENT, label = "Appointments", one = "appointment", emoji = "🩺",
        fields = listOf(
            Field("when", "When", FieldType.DATETIME, required = true, default = { now() }),
            Field("remindBefore", "Remind me (minutes before)", FieldType.NUMBER, default = { "120" }),
            Field("doctor", "Doctor / clinic"),
            Field("place", "Where"),
            Field("reason", "Reason"),
            Field("questions", "Questions to ask", FieldType.MULTILINE, hint = "One per line"),
            Field("outcome", "What was said / decided", FieldType.MULTILINE),
        ),
        dateField = "when",
        title = { it.s("reason").ifBlank { it.s("doctor") }.ifBlank { "Appointment" } },
        subtitle = { join(Dates.fmtStored(it.s("when")), it.s("doctor"), it.s("place")) },
        badge = { if (Dates.storedMillis(it.s("when")) > System.currentTimeMillis()) "Upcoming" else "" },
    )

    val symptom = Schema(
        type = SYMPTOM, label = "Symptoms", one = "symptom", emoji = "🤒",
        fields = listOf(
            Field("when", "When", FieldType.DATETIME, required = true, default = { now() }),
            Field("title", "What", required = true, hint = "e.g. headache, hair fall, acne flare"),
            Field("severity", "Severity", FieldType.SLIDER, min = 0, max = 10, default = { "4" }),
            Field("area", "Body area"),
            Field("notes", "Notes / possible trigger", FieldType.MULTILINE),
        ),
        dateField = "when",
        title = { it.s("title") },
        subtitle = { join(Dates.fmtStored(it.s("when")), it.s("area")) },
        badge = { if (it.s("severity").isNotBlank()) "${it.s("severity")}/10" else "" },
    )

    val lab = Schema(
        type = LAB, label = "Lab results", one = "lab result", emoji = "🧪",
        fields = listOf(
            Field("date", "Date", FieldType.DATE, required = true, default = { today() }),
            Field("name", "Test", required = true, hint = "e.g. Vitamin D, Ferritin, TSH"),
            Field("value", "Value", FieldType.NUMBER, required = true),
            Field("unit", "Unit"),
            Field("low", "Range low", FieldType.NUMBER),
            Field("high", "Range high", FieldType.NUMBER),
            Field("notes", "Notes", FieldType.MULTILINE),
        ),
        dateField = "date",
        title = { it.s("name") },
        subtitle = { join(Dates.fmtStored(it.s("date")), rangeText(it)) },
        badge = { "${it.s("value")} ${it.s("unit")}".trim() },
    )

    val note = Schema(
        type = NOTE, label = "Notes", one = "note", emoji = "📝",
        fields = listOf(
            Field("date", "Date", FieldType.DATE, default = { today() }),
            Field("title", "Title", required = true),
            Field("body", "Note", FieldType.MULTILINE),
        ),
        dateField = "date",
        title = { it.s("title") },
        subtitle = { join(Dates.fmtStored(it.s("date")), it.s("body").take(90)) },
    )

    val thought = Schema(
        type = THOUGHT, label = "Thought records", one = "thought record", emoji = "🧠",
        intro = "Catch a loop, look at it on paper, and write a more balanced version. About five minutes.",
        fields = listOf(
            Field("when", "When", FieldType.DATETIME, default = { now() }),
            Field("situation", "Situation: what happened?", FieldType.MULTILINE, required = true),
            Field("thought", "The automatic thought", FieldType.MULTILINE, hint = "What went through your mind?"),
            Field("emotion", "Feeling", hint = "e.g. anxious, jealous, ashamed"),
            Field("before", "How strong (before)", FieldType.SLIDER, min = 0, max = 100, step = 5, default = { "60" }),
            Field("patterns", "Thinking patterns", FieldType.CHIPS, options = Patterns.all),
            Field("evidenceFor", "Evidence for the thought", FieldType.MULTILINE),
            Field("evidenceAgainst", "Evidence against it", FieldType.MULTILINE),
            Field("friend", "What would I tell a friend in this situation?", FieldType.MULTILINE),
            Field("balanced", "A more balanced thought", FieldType.MULTILINE),
            Field("after", "How strong (after)", FieldType.SLIDER, min = 0, max = 100, step = 5, default = { "40" }),
        ),
        dateField = "when",
        title = { it.s("thought").ifBlank { it.s("situation") } },
        subtitle = { join(Dates.fmtStored(it.s("when")), it.list("patterns").joinToString(", ") { p -> Patterns.label(p) }) },
        badge = { r -> val b = r.num("before"); val a = r.num("after"); if (b != null && a != null) "${b.toInt()} → ${a.toInt()}" else "" },
    )

    val woop = Schema(
        type = WOOP, label = "WOOP plans", one = "WOOP plan", emoji = "🎯",
        intro = "Turn a daydream into a real step: Wish, Outcome, Obstacle, Plan. Picture the best outcome briefly, then face what is in the way.",
        fields = listOf(
            Field("wish", "Wish: what do you want?", required = true),
            Field("outcome", "Outcome: the best result, pictured briefly", FieldType.MULTILINE),
            Field("obstacle", "Obstacle: what in you stands in the way?", FieldType.MULTILINE),
            Field("plan", "Plan: \"If [obstacle], then I will …\"", FieldType.MULTILINE),
            Field("status", "Status", FieldType.SELECT, options = listOf("active" to "Working on it", "done" to "Done", "dropped" to "Let go"), default = { "active" }),
            Field("date", "Created", FieldType.DATE, default = { today() }),
        ),
        dateField = "date",
        title = { it.s("wish") },
        subtitle = { it.s("plan") },
        badge = { mapOf("active" to "Active", "done" to "Done", "dropped" to "Let go")[it.s("status")].orEmpty() },
    )

    val all = listOf(medication, appointment, symptom, lab, note, thought, woop)
    val recordTabs = listOf(medication, appointment, symptom, lab, note)

    fun of(type: String): Schema = all.first { it.type == type }

    fun rangeText(r: Rec): String {
        val lo = r.num("low")
        val hi = r.num("high")
        return when {
            lo != null && hi != null -> "range ${fmtNum(lo)}–${fmtNum(hi)}"
            lo != null -> "range ≥ ${fmtNum(lo)}"
            hi != null -> "range ≤ ${fmtNum(hi)}"
            else -> ""
        }
    }

    fun fmtNum(v: Double): String = if (v == Math.floor(v) && Math.abs(v) < 1e9) v.toLong().toString() else "%.1f".format(v)

    fun defaults(schema: Schema): Map<String, String> =
        schema.fields.associate { it.key to it.default() }.filterValues { it.isNotEmpty() }

    /** Sort time for a record: its date field, or now. */
    fun sortTime(schema: Schema, fields: Map<String, String>): Long {
        val v = schema.dateField?.let { fields[it] }.orEmpty()
        val t = Dates.storedMillis(v)
        return if (t > 0) t else System.currentTimeMillis()
    }
}
