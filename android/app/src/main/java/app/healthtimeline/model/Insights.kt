package app.healthtimeline.model

import app.healthtimeline.data.DayLog

data class Insight(val topic: String, val withLabel: String, val withoutLabel: String, val withAvg: Double, val withoutAvg: Double, val withDays: Int, val withoutDays: Int) {
    val diff: Double get() = withAvg - withoutAvg
}

/**
 * Compares average mood between days that did and did not have something
 * (enough sleep, exercise, time with people...). Needs 3+ days on each side.
 * Patterns in the person's own data, not proof of cause.
 */
object Insights {
    fun compute(days: List<DayLog>): List<Insight> {
        val rated = days.filter { it.mood != null }
        val out = mutableListOf<Insight>()
        fun compare(topic: String, yes: String, no: String, test: (DayLog) -> Boolean?) {
            val a = rated.filter { test(it) == true }.mapNotNull { it.mood?.toDouble() }
            val b = rated.filter { test(it) == false }.mapNotNull { it.mood?.toDouble() }
            if (a.size >= 3 && b.size >= 3) out += Insight(topic, yes, no, a.average(), b.average(), a.size, b.size)
        }
        compare("Sleep", "after 7h+ sleep", "after shorter nights") { d -> d.sleepHours?.let { it >= 7.0 } }
        compare("Exercise", "on days you exercised", "on days you didn't") { d -> d.exerciseMin?.let { it >= 20 } }
        compare("People", "with 30+ min with people", "with less") { d -> d.socialMin?.let { it >= 30 } }
        compare("Daydreaming", "on heavy daydream days (1h+)", "on lighter days") { d -> d.daydreamMin?.let { it >= 60 } }
        compare("Scrolling", "on 2h+ scrolling days", "on lighter days") { d -> d.screenMin?.let { it >= 120 } }
        compare("Connection", "on days you felt connected (4–5)", "on lonelier days") { d -> d.connected?.let { it >= 4 } }
        return out.sortedByDescending { kotlin.math.abs(it.diff) }
    }
}
