package app.healthtimeline.ui.screens

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.healthtimeline.HealthApp
import app.healthtimeline.data.DayLog
import app.healthtimeline.model.Insights
import app.healthtimeline.model.Schemas
import app.healthtimeline.ui.ChartColors
import app.healthtimeline.ui.ChartSeries
import app.healthtimeline.ui.EmptyText
import app.healthtimeline.ui.LineChart
import app.healthtimeline.ui.Muted
import app.healthtimeline.ui.SectionCard
import app.healthtimeline.ui.SectionHeader
import app.healthtimeline.util.Dates

@Composable
fun TrendsScreen() {
    val repo = HealthApp.repo
    var range by rememberSaveable { mutableIntStateOf(30) }
    val today = Dates.today()
    val from = today.minusDays(range - 1L)
    val logs by remember(range) { repo.dayLogs(from, today) }.collectAsStateWithLifecycle(initialValue = emptyList())
    val labs by remember { repo.records(Schemas.LAB) }.collectAsStateWithLifecycle(initialValue = emptyList())

    val days = (0 until range).map { from.plusDays(it.toLong()) }
    val byDate = logs.associateBy { it.date }
    val xs = days.map { Dates.startOfDayMillis(it) }
    fun col(get: (DayLog) -> Number?): List<Double?> = days.map { d -> byDate[Dates.key(d)]?.let(get)?.toDouble() }
    fun avgOf(values: List<Double?>): Double? = values.filterNotNull().takeIf { it.isNotEmpty() }?.average()
    val mid = range / 2
    val xLabels = listOf(
        xs.first() to Dates.fmtDay(days.first()),
        xs[mid] to Dates.fmtDay(days[mid]),
        xs.last() to Dates.fmtDay(days.last()),
    )

    Column(
        Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf(14 to "14 days", 30 to "30 days", 90 to "90 days", 365 to "1 year").forEach { (n, label) ->
                FilterChip(selected = range == n, onClick = { range = n }, label = { Text(label) })
            }
        }

        val insights = Insights.compute(logs)
        SectionCard("What your data suggests") {
            if (insights.isEmpty()) {
                EmptyText("Log mood plus sleep, exercise or time with people for a couple of weeks and comparisons will appear here.")
            } else {
                insights.forEach { i ->
                    Column {
                        Text(i.topic, fontWeight = FontWeight.SemiBold)
                        Text("Mood averaged %.1f %s vs %.1f %s".format(i.withAvg, i.withLabel, i.withoutAvg, i.withoutLabel))
                        Muted("${i.withDays} vs ${i.withoutDays} days")
                    }
                }
                Muted("Patterns in your own entries, not proof of cause, but a good hint about what helps you.")
            }
        }

        val mood = col { it.mood }
        ChartCard("Mood, energy, stress, connection", avgOf(mood)?.let { "mood avg %.1f/5".format(it) }) {
            LineChart(xs, listOf(
                ChartSeries("Mood", ChartColors.teal, mood),
                ChartSeries("Energy", ChartColors.blue, col { it.energy }),
                ChartSeries("Stress", ChartColors.orange, col { it.stress }),
                ChartSeries("Connected", ChartColors.violet, col { it.connected }),
            ), minY = 1.0, maxY = 5.0, xLabels = xLabels)
        }
        val sleep = col { it.sleepHours }
        ChartCard("Sleep", avgOf(sleep)?.let { "avg %.1f h".format(it) }) {
            LineChart(xs, listOf(ChartSeries("Sleep h", ChartColors.violet, sleep)), band = 7.0 to 9.0, xLabels = xLabels)
        }
        val exercise = col { it.exerciseMin }
        ChartCard("Exercise & time with people", avgOf(exercise)?.let { "exercise avg %.0f min".format(it) }) {
            LineChart(xs, listOf(
                ChartSeries("Exercise min", ChartColors.teal, exercise),
                ChartSeries("With people min", ChartColors.violet, col { it.socialMin }),
            ), minY = 0.0, xLabels = xLabels)
        }
        val daydream = col { it.daydreamMin }
        ChartCard("Daydreaming & scrolling", avgOf(daydream)?.let { "daydream avg %.0f min".format(it) }) {
            LineChart(xs, listOf(
                ChartSeries("Daydream min", ChartColors.amber, daydream),
                ChartSeries("Scrolling min", ChartColors.orange, col { it.screenMin }),
            ), minY = 0.0, xLabels = xLabels)
        }
        val weight = col { it.weight }
        ChartCard("Weight", avgOf(weight)?.let { "avg %.1f kg".format(it) }) {
            LineChart(xs, listOf(ChartSeries("Weight kg", ChartColors.blue, weight)), xLabels = xLabels)
        }
        val waist = col { it.waist }
        ChartCard("Waist", avgOf(waist)?.let { "avg %.1f cm".format(it) }) {
            LineChart(xs, listOf(ChartSeries("Waist cm", ChartColors.orange, waist)), xLabels = xLabels)
        }
        val hr = col { it.restingHr }
        ChartCard("Resting heart rate", avgOf(hr)?.let { "avg %.0f bpm".format(it) }) {
            LineChart(xs, listOf(ChartSeries("Resting HR", ChartColors.orange, hr)), xLabels = xLabels)
        }
        ChartCard("Blood pressure", null) {
            LineChart(xs, listOf(
                ChartSeries("Systolic", ChartColors.orange, col { it.bpSys }),
                ChartSeries("Diastolic", ChartColors.blue, col { it.bpDia }),
            ), xLabels = xLabels)
        }

        SectionHeader("Lab results over time")
        val groups = labs.filter { it.num("value") != null && it.s("name").isNotBlank() }
            .groupBy { it.s("name").lowercase().filter(Char::isLetterOrDigit) }
            .toSortedMap()
        if (groups.isEmpty()) {
            SectionCard { EmptyText("Add lab results under Records → Lab results to see a trend per test.") }
        }
        groups.values.forEach { rows ->
            val sorted = rows.sortedBy { it.sortTime }
            val last = sorted.last()
            val lxs = sorted.map { it.sortTime }
            val lo = last.num("low")
            val hi = last.num("high")
            ChartCard(last.s("name"), "latest ${last.s("value")} ${last.s("unit")}".trim()) {
                LineChart(
                    lxs, listOf(ChartSeries(last.s("name"), ChartColors.teal, sorted.map { it.num("value") })),
                    band = if (lo != null || hi != null) lo to hi else null,
                    xLabels = if (sorted.size > 1) {
                        listOf(lxs.first() to Dates.fmtStored(sorted.first().s("date")), lxs.last() to Dates.fmtStored(last.s("date")))
                    } else {
                        listOf(lxs.first() to Dates.fmtStored(last.s("date")))
                    },
                    height = 140.dp,
                )
                if (lo != null || hi != null) Muted("Shaded band: the reference range you entered.")
            }
        }
        Spacer(Modifier.padding(bottom = 16.dp))
    }
}

@Composable
private fun ChartCard(title: String, summary: String?, content: @Composable () -> Unit) {
    val trailing: (@Composable () -> Unit)? = if (summary != null) {
        { Text(summary, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
    } else {
        null
    }
    SectionCard(title, trailing = trailing) {
        content()
    }
}
