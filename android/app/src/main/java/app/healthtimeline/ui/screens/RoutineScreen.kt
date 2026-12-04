package app.healthtimeline.ui.screens

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.healthtimeline.HealthApp
import app.healthtimeline.data.Keys
import app.healthtimeline.ui.EmptyText
import app.healthtimeline.ui.Muted
import app.healthtimeline.ui.Nav
import app.healthtimeline.ui.SectionCard
import app.healthtimeline.ui.SectionHeader
import app.healthtimeline.ui.StatBox
import app.healthtimeline.ui.Tag
import app.healthtimeline.util.Dates
import app.healthtimeline.util.DaysMask
import kotlinx.coroutines.launch
import java.time.LocalTime

@Composable
fun RoutineScreen(nav: Nav, settings: Map<String, String>) {
    val repo = HealthApp.repo
    val scope = rememberCoroutineScope()
    var dateKey by rememberSaveable { mutableStateOf(Dates.key(Dates.today())) }
    val date = Dates.parseKey(dateKey) ?: Dates.today()
    val isToday = date == Dates.today()

    val routine by remember { repo.routineItems() }.collectAsStateWithLifecycle(initialValue = emptyList())
    val guide by remember { repo.guide() }.collectAsStateWithLifecycle(initialValue = emptyList())
    val done by remember(dateKey) { repo.completions(date) }.collectAsStateWithLifecycle(initialValue = emptySet())

    // Optional study plan: start date, length and target hours live in settings.
    val planStart = settings[Keys.PLAN_START]?.let { Dates.parseKey(it) }
    val planDays = settings[Keys.PLAN_DAYS]?.toIntOrNull() ?: 0
    val planTarget = settings[Keys.PLAN_TARGET_HOURS]?.toDoubleOrNull() ?: 0.0
    val planEnd = if (planStart != null && planDays > 0) planStart.plusDays(planDays - 1L) else null
    val planCompletions by remember(planStart, planEnd) {
        repo.completionsBetween(planStart ?: Dates.today(), planEnd ?: Dates.today())
    }.collectAsStateWithLifecycle(initialValue = emptyList())

    val items = routine.filter { DaysMask.includes(it.daysMask, date.dayOfWeek) }
    val studyItems = routine.filter { it.kind == "study" }.associateBy { it.id }
    val studyToday = items.filter { it.kind == "study" && it.id in done }.sumOf { it.durationMinutes }
    val studyFullDay = items.filter { it.kind == "study" }.sumOf { it.durationMinutes }
    val planMinutes = planCompletions.sumOf { c -> studyItems[c.itemKey]?.durationMinutes ?: 0 }
    val minuteNow = LocalTime.now().let { it.hour * 60 + it.minute }
    val nowId = if (isToday) nowAndNext(routine, date, minuteNow).first?.id else null

    Column(
        Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        DaySwitcher(date, allowFuture = true) { dateKey = Dates.key(it) }

        if (studyFullDay > 0) {
            SectionCard("Study") {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    StatBox("%.1f h".format(studyToday / 60.0), "today of %.1f h".format(studyFullDay / 60.0), Modifier.weight(1f))
                    if (planEnd != null && planTarget > 0) {
                        StatBox("%.1f h".format(planMinutes / 60.0), "plan total of ${planTarget.toInt()} h", Modifier.weight(1f))
                    }
                }
                if (planStart != null && planEnd != null && planTarget > 0) {
                    LinearProgressIndicator(
                        progress = { (planMinutes / 60.0 / planTarget).toFloat().coerceIn(0f, 1f) },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    val dayIndex = (java.time.temporal.ChronoUnit.DAYS.between(planStart, date) + 1).toInt()
                    Muted(if (dayIndex in 1..planDays) "Day $dayIndex of $planDays" else "Plan runs ${Dates.fmtShort(planStart)} – ${Dates.fmtShort(planEnd)}")
                }
            }
        }

        SectionCard("Schedule", trailing = { TextButton(onClick = { nav.push("config/routine") }) { Text("Edit") } }) {
            if (items.isEmpty()) EmptyText("Nothing scheduled for this day. Tap Edit to build your routine.")
            items.forEach { item ->
                CheckRow(
                    title = "${kindEmoji(item.kind)} ${item.title}",
                    detail = item.detail,
                    checked = item.id in done,
                    highlight = item.id == nowId,
                    leading = Dates.hm(item.startMinute),
                ) { on -> scope.launch { repo.setDone(date, item.id, on) } }
            }
            if (items.isNotEmpty()) Tag("${items.count { it.id in done }}/${items.size} done")
        }

        SectionHeader("Guide")
        SectionCard(trailing = { TextButton(onClick = { nav.push("config/guide") }) { Text("Edit") } }) {
            if (guide.isEmpty()) EmptyText("Your own notes and rules to live by. Tap Edit to add sections.")
            guide.forEachIndexed { i, g ->
                var open by rememberSaveable(g.id) { mutableStateOf(false) }
                Column(Modifier.fillMaxWidth().animateContentSize()) {
                    Text(
                        (if (open) "▾ " else "▸ ") + g.title,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.fillMaxWidth().clickable { open = !open }.padding(vertical = 10.dp),
                    )
                    if (open) {
                        g.body.lines().filter { it.isNotBlank() }.forEach { line ->
                            Text("•  $line", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(start = 8.dp, bottom = 6.dp))
                        }
                    }
                }
                if (i < guide.lastIndex) HorizontalDivider()
            }
        }
        Spacer(Modifier.padding(bottom = 16.dp))
    }
}
