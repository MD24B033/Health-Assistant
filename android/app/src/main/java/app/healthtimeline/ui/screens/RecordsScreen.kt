package app.healthtimeline.ui.screens

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.healthtimeline.HealthApp
import app.healthtimeline.model.Field
import app.healthtimeline.model.FieldType
import app.healthtimeline.model.Schemas
import app.healthtimeline.ui.ChipsField
import app.healthtimeline.ui.ChoiceField
import app.healthtimeline.ui.EmptyText
import app.healthtimeline.ui.ListRow
import app.healthtimeline.ui.LocalSnackbar
import app.healthtimeline.ui.Muted
import app.healthtimeline.ui.Nav
import app.healthtimeline.ui.PickerField
import app.healthtimeline.ui.SectionCard
import app.healthtimeline.ui.SubScaffold
import app.healthtimeline.ui.pickDate
import app.healthtimeline.ui.pickTime
import app.healthtimeline.util.Dates
import kotlinx.coroutines.launch
import java.time.LocalDateTime
import kotlin.math.roundToInt

@Composable
fun RecordsScreen(nav: Nav) {
    val repo = HealthApp.repo
    var type by rememberSaveable { mutableStateOf(Schemas.MEDICATION) }
    var query by rememberSaveable { mutableStateOf("") }
    val schema = Schemas.of(type)
    val records by remember(type) { repo.records(type) }.collectAsStateWithLifecycle(initialValue = emptyList())
    val shown = if (query.isBlank()) records else records.filter { r -> r.fields.values.any { it.contains(query, ignoreCase = true) } }

    Box(Modifier.fillMaxSize()) {
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Schemas.recordTabs.forEach { s ->
                    FilterChip(selected = s.type == type, onClick = { type = s.type; query = "" }, label = { Text("${s.emoji} ${s.label}") })
                }
            }
            OutlinedTextField(
                value = query, onValueChange = { query = it }, singleLine = true,
                label = { Text("Search ${schema.label.lowercase()}") }, modifier = Modifier.fillMaxWidth(),
            )
            SectionCard {
                if (shown.isEmpty()) EmptyText(if (query.isBlank()) "No ${schema.label.lowercase()} yet. Tap + to add one." else "Nothing matches.")
                shown.forEach { r ->
                    ListRow(schema.emoji, schema.title(r), schema.subtitle(r), schema.badge(r)) { nav.editRecord(type, r.id) }
                }
            }
            Spacer(Modifier.height(80.dp))
        }
        FloatingActionButton(
            onClick = { nav.editRecord(type) },
            modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp),
        ) { Icon(Icons.Filled.Add, contentDescription = "Add ${schema.one}") }
    }
}

/** Generic editor driven by the record's [app.healthtimeline.model.Schema]. */
@Composable
fun RecordEditorScreen(type: String, id: String?, nav: Nav) {
    val repo = HealthApp.repo
    val schema = Schemas.of(type)
    val scope = rememberCoroutineScope()
    val snackbar = LocalSnackbar.current
    val values = remember { mutableStateMapOf<String, String>() }
    var loaded by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }

    LaunchedEffect(type, id) {
        val existing = id?.let { repo.record(it) }
        values.clear()
        values.putAll(existing?.fields ?: Schemas.defaults(schema))
        loaded = true
    }

    fun save() {
        val missing = schema.fields.filter { it.required && values[it.key].isNullOrBlank() }
        if (missing.isNotEmpty()) {
            scope.launch { snackbar.showSnackbar("Please fill in: " + missing.joinToString { it.label.substringBefore(":") }) }
            return
        }
        val badTimes = schema.fields.filter { it.type == FieldType.TIMES }
            .any { f -> values[f.key].orEmpty().isNotBlank() && Dates.parseTimes(values[f.key].orEmpty()).isEmpty() }
        if (badTimes) {
            scope.launch { snackbar.showSnackbar("Reminder times should look like 08:00, 21:30") }
            return
        }
        scope.launch {
            repo.saveRecord(type, id, values.toMap())
            nav.pop()
        }
    }

    SubScaffold(
        title = (if (id == null) "New " else "Edit ") + schema.one,
        nav = nav,
        actions = {
            if (id != null) TextButton(onClick = { confirmDelete = true }) { Text("Delete") }
            TextButton(onClick = { save() }) { Text("Save") }
        },
    ) { modifier ->
        if (loaded) {
            Column(
                modifier.verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (schema.intro.isNotBlank() && id == null) Muted(schema.intro)
                schema.fields.forEach { f ->
                    FieldEditor(f, values[f.key].orEmpty()) { v -> values[f.key] = v }
                }
                Spacer(Modifier.height(24.dp))
            }
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete this ${schema.one}?") },
            text = { Text("This can't be undone.") },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    scope.launch { repo.deleteRecord(id!!); nav.pop() }
                }) { Text("Delete") }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun FieldEditor(f: Field, value: String, onChange: (String) -> Unit) {
    val context = LocalContext.current
    val label = if (f.required) "${f.label} *" else f.label
    val hint: (@Composable () -> Unit)? = if (f.hint.isNotEmpty()) {
        { Text(f.hint) }
    } else {
        null
    }
    when (f.type) {
        FieldType.TEXT, FieldType.TIMES -> OutlinedTextField(
            value = value, onValueChange = onChange, label = { Text(label) }, singleLine = true,
            placeholder = hint,
            modifier = Modifier.fillMaxWidth(),
        )
        FieldType.MULTILINE -> OutlinedTextField(
            value = value, onValueChange = onChange, label = { Text(label) }, minLines = 3,
            placeholder = hint,
            modifier = Modifier.fillMaxWidth(),
        )
        FieldType.NUMBER -> OutlinedTextField(
            value = value, onValueChange = { onChange(it.replace(',', '.')) }, label = { Text(label) }, singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
            modifier = Modifier.fillMaxWidth(),
        )
        FieldType.DATE -> {
            val d = Dates.parseKey(value)
            Row(verticalAlignment = Alignment.CenterVertically) {
                PickerField(label, d?.let { Dates.fmtShort(it) }.orEmpty(), onClick = {
                    pickDate(context, d ?: Dates.today()) { onChange(Dates.key(it)) }
                }, modifier = Modifier.weight(1f))
                if (value.isNotBlank() && !f.required) TextButton(onClick = { onChange("") }) { Text("Clear") }
            }
        }
        FieldType.DATETIME -> {
            val dt = Dates.parseStoreDateTime(value) ?: LocalDateTime.now()
            PickerField(label, if (value.isBlank()) "" else Dates.fmtStored(value), onClick = {
                pickDate(context, dt.toLocalDate()) { day ->
                    pickTime(context, dt.hour * 60 + dt.minute) { minute ->
                        onChange(Dates.storeDateTime(day.atStartOfDay().plusMinutes(minute.toLong())))
                    }
                }
            })
        }
        FieldType.SELECT -> ChoiceField(label, value, f.options, Modifier.fillMaxWidth(), onChange)
        FieldType.SLIDER -> Column {
            val current = value.toFloatOrNull() ?: f.min.toFloat()
            Text("$label: ${current.roundToInt()}")
            val steps = ((f.max - f.min) / f.step - 1).coerceAtLeast(0)
            Slider(
                value = current,
                onValueChange = { onChange(it.roundToInt().toString()) },
                valueRange = f.min.toFloat()..f.max.toFloat(),
                steps = steps,
            )
        }
        FieldType.CHIPS -> Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(label)
            val selected = value.split(",").map { it.trim() }.filter { it.isNotEmpty() }.toSet()
            ChipsField(f.options, selected) { onChange(it.joinToString(",")) }
        }
    }
}
