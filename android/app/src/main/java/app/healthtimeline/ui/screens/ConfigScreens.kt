package app.healthtimeline.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.healthtimeline.HealthApp
import app.healthtimeline.data.Counter
import app.healthtimeline.data.GuideSection
import app.healthtimeline.data.Habit
import app.healthtimeline.data.Reminder
import app.healthtimeline.data.ReminderType
import app.healthtimeline.data.RoutineItem
import app.healthtimeline.ui.ChoiceField
import app.healthtimeline.ui.DaysPicker
import app.healthtimeline.ui.EmptyText
import app.healthtimeline.ui.ListRow
import app.healthtimeline.ui.Muted
import app.healthtimeline.ui.Nav
import app.healthtimeline.ui.PickerField
import app.healthtimeline.ui.SectionCard
import app.healthtimeline.ui.SubScaffold
import app.healthtimeline.ui.pickTime
import app.healthtimeline.util.Dates
import app.healthtimeline.util.DaysMask
import kotlinx.coroutines.launch

private val ROUTINE_KINDS = listOf(
    "wake" to "Wake", "training" to "Training", "hygiene" to "Hygiene", "meal" to "Meal",
    "study" to "Study (counts toward study hours)", "work" to "Work", "rest" to "Rest / break", "sleep" to "Sleep", "other" to "Other",
)

/** Editors for the user's own setup: routine, habits, counters, reminders, guide. */
@Composable
fun ConfigScreen(kind: String, nav: Nav) {
    when (kind) {
        "routine" -> RoutineConfig(nav)
        "habits" -> HabitsConfig(nav)
        "counters" -> CountersConfig(nav)
        "reminders" -> RemindersConfig(nav)
        "guide" -> GuideConfig(nav)
        else -> androidx.compose.runtime.LaunchedEffect(kind) { nav.pop() }
    }
}

@Composable
private fun ConfigList(title: String, nav: Nav, intro: String, empty: String, onAdd: () -> Unit, content: @Composable () -> Unit) {
    SubScaffold(title, nav, floating = {
        FloatingActionButton(onClick = onAdd) { Icon(Icons.Filled.Add, contentDescription = "Add") }
    }) { modifier ->
        Column(modifier.verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Muted(intro)
            SectionCard { content() }
            Muted(empty)
            Spacer(Modifier.height(80.dp))
        }
    }
}

/** Standard edit dialog with Save / Delete / Cancel. */
@Composable
private fun EditDialog(title: String, canDelete: Boolean, onDismiss: () -> Unit, onDelete: () -> Unit, onSave: () -> Unit, content: @Composable () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) { content() }
        },
        confirmButton = { TextButton(onClick = onSave) { Text("Save") } },
        dismissButton = {
            Row {
                if (canDelete) TextButton(onClick = onDelete) { Text("Delete") }
                TextButton(onClick = onDismiss) { Text("Cancel") }
            }
        },
    )
}

// ---------- routine ----------

@Composable
private fun RoutineConfig(nav: Nav) {
    val repo = HealthApp.repo
    val scope = rememberCoroutineScope()
    val items by remember { repo.routineItems() }.collectAsStateWithLifecycle(initialValue = emptyList())
    var editing by remember { mutableStateOf<RoutineItem?>(null) }
    var isNew by remember { mutableStateOf(false) }

    ConfigList(
        "Routine", nav,
        intro = "Your daily schedule. Items marked with 🔔 send a notification when they start, with a Done button.",
        empty = if (items.isEmpty()) "No items yet. Tap + to add the first one." else "",
        onAdd = { isNew = true; editing = RoutineItem(repo.newId("routine"), 9 * 60, 30, "") },
    ) {
        if (items.isEmpty()) EmptyText("Empty routine.")
        items.forEach { item ->
            ListRow(
                kindEmoji(item.kind),
                "${Dates.hm(item.startMinute)}  ${item.title}" + if (item.remind) "  🔔" else "",
                "${item.durationMinutes} min · ${DaysMask.describe(item.daysMask)}",
            ) { isNew = false; editing = item }
        }
    }

    editing?.let { start ->
        var item by remember(start.id) { mutableStateOf(start) }
        val context = LocalContext.current
        EditDialog(
            title = if (isNew) "New routine item" else "Edit routine item",
            canDelete = !isNew,
            onDismiss = { editing = null },
            onDelete = { scope.launch { repo.deleteRoutineItem(item.id) }; editing = null },
            onSave = {
                if (item.title.isNotBlank()) { scope.launch { repo.saveRoutineItem(item) }; editing = null }
            },
        ) {
            OutlinedTextField(item.title, { item = item.copy(title = it) }, label = { Text("Title") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(item.detail, { item = item.copy(detail = it) }, label = { Text("Details") }, minLines = 2, modifier = Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                PickerField("Starts", Dates.hm(item.startMinute), onClick = {
                    pickTime(context, item.startMinute) { m -> item = item.copy(startMinute = m) }
                }, modifier = Modifier.weight(1f))
                OutlinedTextField(
                    item.durationMinutes.toString(),
                    { v -> v.filter(Char::isDigit).toIntOrNull()?.let { item = item.copy(durationMinutes = it.coerceIn(1, 24 * 60)) } },
                    label = { Text("Minutes") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.weight(1f),
                )
            }
            ChoiceField("Kind", item.kind, ROUTINE_KINDS, Modifier.fillMaxWidth()) { item = item.copy(kind = it) }
            Text("Days")
            DaysPicker(item.daysMask) { item = item.copy(daysMask = it) }
            SwitchRow("Notify when it starts", item.remind) { item = item.copy(remind = it) }
        }
    }
}

// ---------- habits ----------

@Composable
private fun HabitsConfig(nav: Nav) {
    val repo = HealthApp.repo
    val scope = rememberCoroutineScope()
    val habits by remember { repo.habits() }.collectAsStateWithLifecycle(initialValue = emptyList())
    var editing by remember { mutableStateOf<Habit?>(null) }
    var isNew by remember { mutableStateOf(false) }

    ConfigList(
        "Habits", nav,
        intro = "Daily habits you tick off on the Today screen.",
        empty = "",
        onAdd = { isNew = true; editing = Habit(repo.newId("habit"), "", sortOrder = habits.size) },
    ) {
        if (habits.isEmpty()) EmptyText("No habits yet.")
        habits.forEach { h ->
            ListRow(if (h.active) "✅" else "⏸️", h.title, h.detail) { isNew = false; editing = h }
        }
    }

    editing?.let { start ->
        var h by remember(start.id) { mutableStateOf(start) }
        EditDialog(
            title = if (isNew) "New habit" else "Edit habit",
            canDelete = !isNew,
            onDismiss = { editing = null },
            onDelete = { scope.launch { repo.deleteHabit(h.id) }; editing = null },
            onSave = { if (h.title.isNotBlank()) { scope.launch { repo.saveHabit(h) }; editing = null } },
        ) {
            OutlinedTextField(h.title, { h = h.copy(title = it) }, label = { Text("Habit") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(h.detail, { h = h.copy(detail = it) }, label = { Text("Details") }, minLines = 2, modifier = Modifier.fillMaxWidth())
            SwitchRow("Active", h.active) { h = h.copy(active = it) }
        }
    }
}

// ---------- counters ----------

@Composable
private fun CountersConfig(nav: Nav) {
    val repo = HealthApp.repo
    val scope = rememberCoroutineScope()
    val counters by remember { repo.counters() }.collectAsStateWithLifecycle(initialValue = emptyList())
    var editing by remember { mutableStateOf<Counter?>(null) }
    var isNew by remember { mutableStateOf(false) }

    ConfigList(
        "Counters", nav,
        intro = "Things you want to notice during the day (a daydream loop, an urge resisted, a pause before reacting). Tap + on Today each time.",
        empty = "",
        onAdd = { isNew = true; editing = Counter(repo.newId("counter"), "", "•", sortOrder = counters.size) },
    ) {
        if (counters.isEmpty()) EmptyText("No counters yet.")
        counters.forEach { c -> ListRow(c.emoji, c.label, if (c.active) "" else "Hidden") { isNew = false; editing = c } }
    }

    editing?.let { start ->
        var c by remember(start.id) { mutableStateOf(start) }
        EditDialog(
            title = if (isNew) "New counter" else "Edit counter",
            canDelete = !isNew,
            onDismiss = { editing = null },
            onDelete = { scope.launch { repo.deleteCounter(c.id) }; editing = null },
            onSave = { if (c.label.isNotBlank()) { scope.launch { repo.saveCounter(c) }; editing = null } },
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(c.emoji, { c = c.copy(emoji = it.take(4)) }, label = { Text("Emoji") }, singleLine = true, modifier = Modifier.width(90.dp))
                OutlinedTextField(c.label, { c = c.copy(label = it) }, label = { Text("Label") }, singleLine = true, modifier = Modifier.weight(1f))
            }
            SwitchRow("Show on Today", c.active) { c = c.copy(active = it) }
        }
    }
}

// ---------- reminders ----------

@Composable
private fun RemindersConfig(nav: Nav) {
    val repo = HealthApp.repo
    val scope = rememberCoroutineScope()
    val reminders by remember { repo.reminders() }.collectAsStateWithLifecycle(initialValue = emptyList())
    var editing by remember { mutableStateOf<Reminder?>(null) }
    var isNew by remember { mutableStateOf(false) }

    ConfigList(
        "Logging reminders", nav,
        intro = "Notifications that make daily logging quick. Mood has one-tap buttons; sleep and today's win let you type the answer right in the notification.",
        empty = "Medication reminders are set on each medication (Records → Medications → Reminder times). Appointments remind you automatically.",
        onAdd = { isNew = true; editing = Reminder(repo.newId("reminder"), ReminderType.MOOD, 20 * 60, title = "Quick mood check") },
    ) {
        if (reminders.isEmpty()) EmptyText("No reminders yet.")
        reminders.forEach { r ->
            ListRow(
                if (r.enabled) "🔔" else "🔕",
                "${Dates.hm(r.minuteOfDay)}  ${r.title}",
                "${ReminderType.label(r.type)} · ${DaysMask.describe(r.daysMask)}",
            ) { isNew = false; editing = r }
        }
    }

    editing?.let { start ->
        var r by remember(start.id) { mutableStateOf(start) }
        val context = LocalContext.current
        EditDialog(
            title = if (isNew) "New reminder" else "Edit reminder",
            canDelete = !isNew,
            onDismiss = { editing = null },
            onDelete = { scope.launch { repo.deleteReminder(r.id) }; editing = null },
            onSave = { if (r.title.isNotBlank()) { scope.launch { repo.saveReminder(r) }; editing = null } },
        ) {
            ChoiceField("Type", r.type, ReminderType.all.map { it to ReminderType.label(it) }, Modifier.fillMaxWidth()) { r = r.copy(type = it) }
            PickerField("Time", Dates.hm(r.minuteOfDay), onClick = { pickTime(context, r.minuteOfDay) { m -> r = r.copy(minuteOfDay = m) } })
            OutlinedTextField(r.title, { r = r.copy(title = it) }, label = { Text("Title") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(r.message, { r = r.copy(message = it) }, label = { Text("Message") }, modifier = Modifier.fillMaxWidth())
            Text("Days")
            DaysPicker(r.daysMask) { r = r.copy(daysMask = it) }
            SwitchRow("Enabled", r.enabled) { r = r.copy(enabled = it) }
        }
    }
}

// ---------- guide ----------

@Composable
private fun GuideConfig(nav: Nav) {
    val repo = HealthApp.repo
    val scope = rememberCoroutineScope()
    val guide by remember { repo.guide() }.collectAsStateWithLifecycle(initialValue = emptyList())
    var editing by remember { mutableStateOf<GuideSection?>(null) }
    var isNew by remember { mutableStateOf(false) }

    ConfigList(
        "Guide", nav,
        intro = "Your own notes: training plans, rules, advice from your doctor. Shown under Routine.",
        empty = "",
        onAdd = { isNew = true; editing = GuideSection(repo.newId("guide"), "", "", sortOrder = guide.size) },
    ) {
        if (guide.isEmpty()) EmptyText("No sections yet.")
        guide.forEach { g -> ListRow("📘", g.title, "${g.body.lines().count { it.isNotBlank() }} points") { isNew = false; editing = g } }
    }

    editing?.let { start ->
        var g by remember(start.id) { mutableStateOf(start) }
        var order by remember(start.id) { mutableIntStateOf(start.sortOrder) }
        EditDialog(
            title = if (isNew) "New section" else "Edit section",
            canDelete = !isNew,
            onDismiss = { editing = null },
            onDelete = { scope.launch { repo.deleteGuideSection(g.id) }; editing = null },
            onSave = { if (g.title.isNotBlank()) { scope.launch { repo.saveGuideSection(g.copy(sortOrder = order)) }; editing = null } },
        ) {
            OutlinedTextField(g.title, { g = g.copy(title = it) }, label = { Text("Title") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(g.body, { g = g.copy(body = it) }, label = { Text("Points (one per line)") }, minLines = 6, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(
                order.toString(), { v -> v.filter(Char::isDigit).toIntOrNull()?.let { order = it } },
                label = { Text("Position") }, singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
fun SwitchRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        Text(label, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}
