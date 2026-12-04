@file:OptIn(ExperimentalLayoutApi::class)

package app.healthtimeline.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.healthtimeline.HealthApp
import app.healthtimeline.model.Patterns
import app.healthtimeline.model.Schemas
import app.healthtimeline.ui.EmptyText
import app.healthtimeline.ui.ListRow
import app.healthtimeline.ui.Muted
import app.healthtimeline.ui.Nav
import app.healthtimeline.ui.SectionCard
import app.healthtimeline.ui.SectionHeader
import app.healthtimeline.ui.StatBox
import app.healthtimeline.ui.Tag
import app.healthtimeline.util.Dates

@Composable
fun MindScreen(nav: Nav) {
    val repo = HealthApp.repo
    val today = Dates.today()
    val thoughts by remember { repo.records(Schemas.THOUGHT) }.collectAsStateWithLifecycle(initialValue = emptyList())
    val woops by remember { repo.records(Schemas.WOOP) }.collectAsStateWithLifecycle(initialValue = emptyList())
    val counters by remember { repo.counters() }.collectAsStateWithLifecycle(initialValue = emptyList())
    val weekCounts by remember { repo.counterValuesBetween(today.minusDays(6), today) }.collectAsStateWithLifecycle(initialValue = emptyList())

    val monthAgo = System.currentTimeMillis() - 30L * 24 * 60 * 60 * 1000
    val patternCounts = thoughts.filter { it.sortTime >= monthAgo }
        .flatMap { it.list("patterns") }
        .groupingBy { it }.eachCount()
        .entries.sortedByDescending { it.value }
    val drops = thoughts.mapNotNull { t -> val b = t.num("before"); val a = t.num("after"); if (b != null && a != null) b - a else null }
    val sortedWoops = woops.sortedWith(compareBy<app.healthtimeline.model.Rec>({ it.s("status") != "active" }, { -it.sortTime }))

    Column(
        Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = { nav.editRecord(Schemas.THOUGHT) }) { Text("+ Thought record") }
            OutlinedButton(onClick = { nav.editRecord(Schemas.WOOP) }) { Text("+ WOOP plan") }
        }

        val active = counters.filter { it.active }
        SectionCard("Last 7 days", trailing = { androidx.compose.material3.TextButton(onClick = { nav.push("config/counters") }) { Text("Edit") } }) {
            if (active.isEmpty()) EmptyText("No counters yet. Tap Edit to add things you want to catch, like daydream loops or rumination.")
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                active.forEach { c ->
                    StatBox(weekCounts.filter { it.counterId == c.id }.sumOf { it.value }.toString(), "${c.emoji} ${c.label}", Modifier.widthIn(min = 140.dp))
                }
            }
            if (drops.isNotEmpty()) {
                Muted("Thought records lowered the feeling's strength by ${drops.average().toInt()} points on average (${drops.size} records).")
            }
        }

        SectionCard("Your common patterns (30 days)") {
            if (patternCounts.isEmpty()) EmptyText("Tag patterns in your thought records and they will show up here.")
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                patternCounts.forEach { (p, n) -> Tag("${Patterns.label(p)} · $n", accent = true) }
            }
        }

        SectionHeader("WOOP plans")
        SectionCard {
            if (sortedWoops.isEmpty()) EmptyText("No plans yet. Next time a daydream pulls you in, turn it into a WOOP.")
            sortedWoops.forEach { w ->
                ListRow(Schemas.woop.emoji, Schemas.woop.title(w), Schemas.woop.subtitle(w), Schemas.woop.badge(w)) { nav.editRecord(Schemas.WOOP, w.id) }
            }
        }

        SectionHeader("Thought records")
        SectionCard {
            if (thoughts.isEmpty()) EmptyText("No thought records yet.")
            thoughts.forEach { t ->
                ListRow(Schemas.thought.emoji, Schemas.thought.title(t), Schemas.thought.subtitle(t), Schemas.thought.badge(t)) { nav.editRecord(Schemas.THOUGHT, t.id) }
            }
        }

        SectionHeader("Quick tools")
        Tool("Friend test", "\"What would I say to a friend who was in exactly this situation?\" Say that to yourself.")
        Tool("Worry time", "Write the worry down, postpone it to a fixed 15 minutes later today, and go back to the task.")
        Tool("80% rule", "Decide what \"done\" means before starting. At 80%, submit. Nobody else sees the last 20%.")
        Tool("Pause", "When ego or anger flares: breathe out slowly three times, then decide whether to reply at all.")
        Spacer(Modifier.padding(bottom = 16.dp))
    }
}

@Composable
private fun Tool(title: String, body: String) {
    SectionCard {
        Column(Modifier.fillMaxWidth()) {
            Text(title, fontWeight = FontWeight.SemiBold)
            Muted(body)
        }
    }
}
