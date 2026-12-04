package app.healthtimeline.ui.screens

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.Checkbox
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.healthtimeline.HealthApp
import app.healthtimeline.data.DayLog
import app.healthtimeline.data.Keys
import app.healthtimeline.data.RoutineItem
import app.healthtimeline.model.Schemas
import app.healthtimeline.ui.CommitTextField
import app.healthtimeline.ui.CounterRow
import app.healthtimeline.ui.ListRow
import app.healthtimeline.ui.Muted
import app.healthtimeline.ui.Nav
import app.healthtimeline.ui.NumberField
import app.healthtimeline.ui.ScaleRow
import app.healthtimeline.ui.SectionCard
import app.healthtimeline.ui.Tag
import app.healthtimeline.util.Dates
import app.healthtimeline.util.DaysMask
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalTime

/** Emoji for a routine item's kind. */
fun kindEmoji(kind: String) = when (kind) {
    "wake" -> "🌅"; "training" -> "🏃"; "hygiene" -> "💧"; "meal" -> "🍽️"; "study" -> "📖"
    "work" -> "💼"; "rest" -> "☕"; "sleep" -> "🌙"; else -> "•"
}

/** The item running now and the next one, for today's routine. */
fun nowAndNext(items: List<RoutineItem>, date: LocalDate, minute: Int): Pair<RoutineItem?, RoutineItem?> {
    val today = items.filter { DaysMask.includes(it.daysMask, date.dayOfWeek) }.sortedBy { it.startMinute }
    if (today.isEmpty()) return null to null
    val now = today.lastOrNull { it.startMinute <= minute } ?: today.last()
    val next = today.firstOrNull { it.startMinute > minute } ?: today.first()
    return now to next
}

@Composable
fun DaySwitcher(date: LocalDate, allowFuture: Boolean, onChange: (LocalDate) -> Unit) {
    val today = Dates.today()
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        IconButton(onClick = { onChange(date.minusDays(1)) }) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, "Previous day") }
        Column(Modifier.weight(1f).clickable { onChange(today) }, horizontalAlignment = Alignment.CenterHorizontally) {
            Text(if (date == today) "Today" else date.dayOfWeek.name.lowercase().replaceFirstChar { it.uppercase() }, fontWeight = FontWeight.SemiBold)
            Muted(Dates.fmtLong(date))
        }
        IconButton(onClick = { onChange(date.plusDays(1)) }, enabled = allowFuture || date < today) {
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, "Next day")
        }
    }
}

@Composable
fun TodayScreen(nav: Nav, settings: Map<String, String>) {
    val repo = HealthApp.repo
    val scope = rememberCoroutineScope()
    var dateKey by rememberSaveable { mutableStateOf(Dates.key(Dates.today())) }
    val date = Dates.parseKey(dateKey) ?: Dates.today()
    val isToday = date == Dates.today()

    val log by remember(dateKey) { repo.dayLog(date) }.collectAsStateWithLifecycle(initialValue = null)
    val done by remember(dateKey) { repo.completions(date) }.collectAsStateWithLifecycle(initialValue = emptySet())
    val counts by remember(dateKey) { repo.counterValues(date) }.collectAsStateWithLifecycle(initialValue = emptyMap())
    val counters by remember { repo.counters() }.collectAsStateWithLifecycle(initialValue = emptyList())
    val habits by remember { repo.habits() }.collectAsStateWithLifecycle(initialValue = emptyList())
    val routine by remember { repo.routineItems() }.collectAsStateWithLifecycle(initialValue = emptyList())
    val meds by remember { repo.records(Schemas.MEDICATION) }.collectAsStateWithLifecycle(initialValue = emptyList())
    val appointments by remember { repo.records(Schemas.APPOINTMENT) }.collectAsStateWithLifecycle(initialValue = emptyList())
    val week by remember { repo.dayLogs(Dates.today().minusDays(6), Dates.today()) }.collectAsStateWithLifecycle(initialValue = emptyList())

    val d = log ?: DayLog(dateKey)
    fun update(change: (DayLog) -> DayLog) = scope.launch { repo.updateDayLog(date, change) }
    fun setDone(k: String, on: Boolean) = scope.launch { repo.setDone(date, k, on) }

    Column(
        Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        DaySwitcher(date, allowFuture = false) { dateKey = Dates.key(it) }

        // A gentle nudge after several low days.
        val lowDays = week.mapNotNull { it.mood }.count { it <= 2 }
        if (lowDays >= 3) {
            SectionCard("You've had several low days", highlight = true) {
                Text("That's worth taking seriously, not pushing through alone. Talk to someone you trust this week, or a counsellor or doctor. Low mood is very treatable.")
                val line = settings[Keys.SUPPORT_LINE].orEmpty()
                if (line.isNotBlank()) Text(line, fontWeight = FontWeight.SemiBold)
            }
        }

        if (isToday) {
            val minute = LocalTime.now().let { it.hour * 60 + it.minute }
            val (now, next) = nowAndNext(routine, date, minute)
            if (now != null) {
                SectionCard("Right now", highlight = true, trailing = { Tag(Dates.hm(now.startMinute), accent = true) }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(kindEmoji(now.kind), style = MaterialTheme.typography.headlineSmall)
                        Spacer(Modifier.width(10.dp))
                        Column {
                            Text(now.title, fontWeight = FontWeight.SemiBold)
                            if (now.detail.isNotBlank()) Muted(now.detail)
                        }
                    }
                    if (next != null && next.id != now.id) Muted("Next at ${Dates.hm(next.startMinute)}: ${next.title}")
                }
            }
        }

        // Keyed by day so the text fields reset when the date changes.
        key(dateKey) {
            SectionCard("Check-in") {
                ScaleRow("Mood", d.mood, "low", "great", listOf("😞", "😕", "😐", "🙂", "😄")) { v -> update { it.copy(mood = v) } }
                ScaleRow("Energy", d.energy, "drained", "full") { v -> update { it.copy(energy = v) } }
                ScaleRow("Stress / anxiety", d.stress, "calm", "very high") { v -> update { it.copy(stress = v) } }
                ScaleRow("Felt connected to people", d.connected, "lonely", "connected") { v -> update { it.copy(connected = v) } }
            }

            SectionCard("Sleep, movement, time") {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    NumberField(d.sleepHours, "Sleep (h)", Modifier.weight(1f), "7.5") { v -> update { it.copy(sleepHours = v) } }
                    NumberField(d.exerciseMin?.toDouble(), "Exercise (min)", Modifier.weight(1f)) { v -> update { it.copy(exerciseMin = v?.toInt()) } }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    NumberField(d.socialMin?.toDouble(), "With people (min)", Modifier.weight(1f)) { v -> update { it.copy(socialMin = v?.toInt()) } }
                    NumberField(d.daydreamMin?.toDouble(), "Daydreaming (min)", Modifier.weight(1f)) { v -> update { it.copy(daydreamMin = v?.toInt()) } }
                }
                NumberField(d.screenMin?.toDouble(), "Scrolling / screen time (min)") { v -> update { it.copy(screenMin = v?.toInt()) } }
            }

            SectionCard("Body") {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    NumberField(d.weight, "Weight (kg)", Modifier.weight(1f)) { v -> update { it.copy(weight = v) } }
                    NumberField(d.waist, "Waist (cm)", Modifier.weight(1f)) { v -> update { it.copy(waist = v) } }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    NumberField(d.restingHr?.toDouble(), "Resting HR", Modifier.weight(1f)) { v -> update { it.copy(restingHr = v?.toInt()) } }
                    NumberField(d.bpSys?.toDouble(), "BP sys", Modifier.weight(1f)) { v -> update { it.copy(bpSys = v?.toInt()) } }
                    NumberField(d.bpDia?.toDouble(), "BP dia", Modifier.weight(1f)) { v -> update { it.copy(bpDia = v?.toInt()) } }
                }
            }
        }

        val activeCounters = counters.filter { it.active }
        if (activeCounters.isNotEmpty()) {
            SectionCard("Caught it") {
                Muted("Tap when you notice a loop. Noticing is the skill, not a failure.")
                activeCounters.forEach { c ->
                    CounterRow(c.emoji, c.label, counts[c.id] ?: 0) { delta -> scope.launch { repo.bumpCounter(date, c.id, delta) } }
                }
            }
        }

        val activeHabits = habits.filter { it.active }
        if (activeHabits.isNotEmpty()) {
            SectionCard("Habits", trailing = { Tag("${activeHabits.count { it.id in done }}/${activeHabits.size}") }) {
                activeHabits.forEach { h ->
                    CheckRow(h.title, h.detail, h.id in done) { setDone(h.id, it) }
                }
            }
        }

        val activeMeds = meds.filter { it.s("status").ifBlank { "active" } == "active" }
        SectionCard("Medications & supplements", trailing = { TextButton(onClick = { nav.editRecord(Schemas.MEDICATION) }) { Text("+ Add") } }) {
            if (activeMeds.isEmpty()) Muted("Nothing you're currently taking. Add one to tick it off daily and get reminders.")
            activeMeds.forEach { m ->
                val times = Dates.parseTimes(m.s("times"))
                val detail = listOf(m.s("dose"), m.s("frequency")).filter { it.isNotBlank() }.joinToString(" · ")
                if (times.isEmpty()) {
                    val k = "med:${m.id}"
                    CheckRow(m.s("name"), detail, k in done) { setDone(k, it) }
                } else {
                    times.forEach { t ->
                        val k = "med:${m.id}:${Dates.hm(t)}"
                        CheckRow("${m.s("name")} · ${Dates.hm(t)}", detail, k in done) { setDone(k, it) }
                    }
                }
            }
        }

        val upcoming = appointments.filter { Dates.storedMillis(it.s("when")) > System.currentTimeMillis() }.minByOrNull { Dates.storedMillis(it.s("when")) }
        if (upcoming != null) {
            SectionCard("Next appointment") {
                ListRow("🩺", Schemas.appointment.title(upcoming), Schemas.appointment.subtitle(upcoming)) {
                    nav.editRecord(Schemas.APPOINTMENT, upcoming.id)
                }
            }
        }

        key(dateKey) {
            SectionCard("Reflection") {
                CommitTextField(d.win.orEmpty(), "One real win today (however small)", { v -> update { it.copy(win = v) } }, minLines = 2)
                CommitTextField(d.note.orEmpty(), "Notes", { v -> update { it.copy(note = v) } }, minLines = 2)
                if (settings[Keys.TRACK_FOOD_SPEND] == "true") {
                    NumberField(d.foodSpend, "Spent on food today ${settings[Keys.CURRENCY].orEmpty()}".trim()) { v -> update { it.copy(foodSpend = v) } }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { nav.editRecord(Schemas.SYMPTOM) }) { Text("+ Symptom") }
                    OutlinedButton(onClick = { nav.editRecord(Schemas.THOUGHT) }) { Text("+ Thought record") }
                }
            }
        }
        Spacer(Modifier.padding(bottom = 16.dp))
    }
}

@Composable
fun CheckRow(title: String, detail: String, checked: Boolean, highlight: Boolean = false, leading: String? = null, onChange: (Boolean) -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable { onChange(!checked) }
            .padding(vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(checked = checked, onCheckedChange = onChange)
        if (leading != null) {
            Text(leading, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.width(48.dp), textAlign = TextAlign.Start)
        }
        Column(Modifier.weight(1f)) {
            Text(
                title,
                fontWeight = if (highlight) FontWeight.Bold else FontWeight.SemiBold,
                color = if (checked) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
            )
            if (detail.isNotBlank()) Muted(detail)
        }
    }
}
