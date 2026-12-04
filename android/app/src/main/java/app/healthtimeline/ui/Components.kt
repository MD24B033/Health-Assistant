@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package app.healthtimeline.ui

import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Card
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.healthtimeline.util.DaysMask
import kotlinx.coroutines.delay
import java.time.LocalDate

/** A titled card. */
@Composable
fun SectionCard(
    title: String? = null,
    modifier: Modifier = Modifier,
    trailing: @Composable (() -> Unit)? = null,
    highlight: Boolean = false,
    content: @Composable ColumnScope.() -> Unit,
) {
    val colors = if (highlight) {
        androidx.compose.material3.CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer)
    } else {
        androidx.compose.material3.CardDefaults.cardColors()
    }
    Card(modifier = modifier.fillMaxWidth(), shape = RoundedCornerShape(18.dp), colors = colors) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (title != null || trailing != null) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (title != null) {
                        Text(title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                    } else {
                        Spacer(Modifier.weight(1f))
                    }
                    trailing?.invoke()
                }
            }
            content()
        }
    }
}

@Composable
fun SectionHeader(text: String) {
    Text(
        text.uppercase(),
        style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(top = 8.dp, start = 4.dp),
    )
}

@Composable
fun Muted(text: String, modifier: Modifier = Modifier) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = modifier)
}

@Composable
fun EmptyText(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp),
    )
}

@Composable
fun Tag(text: String, accent: Boolean = false) {
    val bg = if (accent) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant
    val fg = if (accent) MaterialTheme.colorScheme.onPrimaryContainer else MaterialTheme.colorScheme.onSurfaceVariant
    Text(
        text,
        style = MaterialTheme.typography.labelMedium,
        color = fg,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(bg).padding(horizontal = 10.dp, vertical = 3.dp),
    )
}

/** A tappable row: emoji, title, subtitle, optional badge. */
@Composable
fun ListRow(emoji: String, title: String, subtitle: String = "", badge: String = "", onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick).padding(vertical = 10.dp, horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(emoji, style = MaterialTheme.typography.titleLarge)
        Column(Modifier.weight(1f)) {
            Text(title.ifBlank { "Untitled" }, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (subtitle.isNotBlank()) Muted(subtitle)
        }
        if (badge.isNotBlank()) Tag(badge)
    }
}

/** Five tappable boxes for a 1–5 rating. Tapping the selected value clears it. */
@Composable
fun ScaleRow(label: String, value: Int?, lowText: String, highText: String, emojis: List<String>? = null, onSelect: (Int?) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row {
            Text(label, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
            Muted(if (value != null) "$value/5" else "$lowText → $highText")
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (n in 1..5) {
                val selected = value == n
                Box(
                    Modifier
                        .weight(1f)
                        .height(44.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceVariant)
                        .clickable(role = Role.Button) { onSelect(if (selected) null else n) },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        emojis?.getOrNull(n - 1) ?: n.toString(),
                        style = MaterialTheme.typography.titleMedium,
                        color = if (selected) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

/**
 * Text field that saves itself: after a short pause in typing, and when focus
 * leaves. Wrap in key(...) when the thing being edited can change underneath.
 */
@Composable
fun CommitTextField(
    value: String,
    label: String,
    onCommit: (String) -> Unit,
    modifier: Modifier = Modifier,
    minLines: Int = 1,
    number: Boolean = false,
    placeholder: String = "",
) {
    var text by remember { mutableStateOf(value) }
    var focused by remember { mutableStateOf(false) }
    val commit by rememberUpdatedState(onCommit)
    val latestValue by rememberUpdatedState(value)

    // Outside edits (e.g. logged from a notification) show up unless the user is typing.
    LaunchedEffect(value) { if (!focused && text != value) text = value }
    LaunchedEffect(text) {
        if (text != latestValue) {
            delay(700)
            commit(text)
        }
    }

    val placeholderContent: (@Composable () -> Unit)? = if (placeholder.isNotEmpty()) {
        { Text(placeholder) }
    } else {
        null
    }
    OutlinedTextField(
        value = text,
        onValueChange = { text = it },
        label = { Text(label) },
        placeholder = placeholderContent,
        modifier = modifier.fillMaxWidth().onFocusChanged { state ->
            if (focused && !state.isFocused && text != latestValue) commit(text)
            focused = state.isFocused
        },
        singleLine = minLines == 1,
        minLines = minLines,
        keyboardOptions = if (number) KeyboardOptions(keyboardType = KeyboardType.Decimal) else KeyboardOptions.Default,
    )
}

fun fmtNumber(v: Double?): String = when {
    v == null -> ""
    v == Math.floor(v) && Math.abs(v) < 1e9 -> v.toLong().toString()
    else -> v.toString()
}

/** Numeric [CommitTextField]: blank clears, anything unparseable is ignored. */
@Composable
fun NumberField(value: Double?, label: String, modifier: Modifier = Modifier, placeholder: String = "", onCommit: (Double?) -> Unit) {
    CommitTextField(
        value = fmtNumber(value),
        label = label,
        number = true,
        placeholder = placeholder,
        modifier = modifier,
        onCommit = { t ->
            val clean = t.trim().replace(',', '.')
            if (clean.isEmpty()) onCommit(null) else clean.toDoubleOrNull()?.let(onCommit)
        },
    )
}

/** Dropdown choice shown as an outlined button. */
@Composable
fun ChoiceField(label: String, value: String, options: List<Pair<String, String>>, modifier: Modifier = Modifier, onChange: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        OutlinedButton(onClick = { open = true }, modifier = Modifier.fillMaxWidth()) {
            Text("$label: ${options.firstOrNull { it.first == value }?.second ?: value.ifBlank { "—" }}", maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEach { (key, text) ->
                DropdownMenuItem(text = { Text(text) }, onClick = { onChange(key); open = false })
            }
        }
    }
}

/** Seven day chips (Mon..Sun) editing a [DaysMask]. */
@Composable
fun DaysPicker(mask: Int, onChange: (Int) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        DaysMask.shortLabels.forEachIndexed { i, label ->
            val on = DaysMask.has(mask, i)
            Box(
                Modifier
                    .size(36.dp)
                    .clip(RoundedCornerShape(50))
                    .background(if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceVariant)
                    .clickable { val next = DaysMask.toggle(mask, i); if (next != 0) onChange(next) },
                contentAlignment = Alignment.Center,
            ) {
                Text(label, color = if (on) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

/** Multi-select chips; [selected] are option keys. */
@Composable
fun ChipsField(options: List<Pair<String, String>>, selected: Set<String>, onChange: (Set<String>) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEach { (key, label) ->
            val on = key in selected
            FilterChip(selected = on, onClick = { onChange(if (on) selected - key else selected + key) }, label = { Text(label) })
        }
    }
}

/** A read-only field that opens a picker when tapped. */
@Composable
fun PickerField(label: String, value: String, onClick: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .border(1.dp, MaterialTheme.colorScheme.outline, RoundedCornerShape(8.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp),
    ) {
        Muted(label)
        Text(value.ifBlank { "Tap to choose" }, style = MaterialTheme.typography.bodyLarge)
    }
}

@Composable
fun CounterRow(emoji: String, label: String, value: Int, onChange: (Int) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        Text(emoji, style = MaterialTheme.typography.titleLarge)
        Spacer(Modifier.width(10.dp))
        Text(label, modifier = Modifier.weight(1f))
        OutlinedButton(onClick = { onChange(-1) }, modifier = Modifier.size(width = 48.dp, height = 40.dp), contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)) { Text("−") }
        Text(value.toString(), style = MaterialTheme.typography.titleMedium, modifier = Modifier.width(40.dp), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        OutlinedButton(onClick = { onChange(1) }, modifier = Modifier.size(width = 48.dp, height = 40.dp), contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)) { Text("+") }
    }
}

@Composable
fun StatBox(value: String, label: String, modifier: Modifier = Modifier) {
    Column(
        modifier.clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceVariant).padding(12.dp),
    ) {
        Text(value, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
        Muted(label)
    }
}

// ---------- platform pickers (stable, no experimental Compose APIs) ----------

fun pickDate(context: Context, initial: LocalDate, onPicked: (LocalDate) -> Unit) {
    DatePickerDialog(context, { _, y, m, d -> onPicked(LocalDate.of(y, m + 1, d)) }, initial.year, initial.monthValue - 1, initial.dayOfMonth).show()
}

fun pickTime(context: Context, initialMinute: Int, onPicked: (Int) -> Unit) {
    TimePickerDialog(context, { _, h, m -> onPicked(h * 60 + m) }, initialMinute / 60, initialMinute % 60, true).show()
}
