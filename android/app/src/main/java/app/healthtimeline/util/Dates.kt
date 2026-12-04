package app.healthtimeline.util

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Date helpers. Day keys are ISO dates ("2026-11-29"), stored as strings. */
object Dates {
    val zone: ZoneId get() = ZoneId.systemDefault()

    private val dayFmt = DateTimeFormatter.ofPattern("EEE d MMM", Locale.getDefault())
    private val longFmt = DateTimeFormatter.ofPattern("EEEE, d MMMM yyyy", Locale.getDefault())
    private val shortFmt = DateTimeFormatter.ofPattern("d MMM yyyy", Locale.getDefault())
    private val dateTimeFmt = DateTimeFormatter.ofPattern("d MMM yyyy, HH:mm", Locale.getDefault())
    private val storeDateTime = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm")

    fun today(): LocalDate = LocalDate.now(zone)
    fun key(d: LocalDate): String = d.toString()
    fun parseKey(k: String): LocalDate? = runCatching { LocalDate.parse(k) }.getOrNull()

    fun fmtDay(d: LocalDate): String = d.format(dayFmt)
    fun fmtLong(d: LocalDate): String = d.format(longFmt)
    fun fmtShort(d: LocalDate): String = d.format(shortFmt)

    /** Minutes since midnight to "HH:mm". */
    fun hm(minute: Int): String = String.format(Locale.US, "%02d:%02d", (minute / 60) % 24, minute % 60)

    /** "7:05" or "07:05" to minutes since midnight; null when not a valid time. */
    fun parseHm(s: String): Int? {
        val parts = s.trim().split(":")
        if (parts.size != 2) return null
        val h = parts[0].trim().toIntOrNull() ?: return null
        val m = parts[1].trim().toIntOrNull() ?: return null
        if (h !in 0..23 || m !in 0..59) return null
        return h * 60 + m
    }

    /** Comma-separated times ("08:00, 21:30") to sorted minutes, invalid entries dropped. */
    fun parseTimes(s: String): List<Int> = s.split(",").mapNotNull { parseHm(it) }.distinct().sorted()

    fun nowStoreDateTime(): String = LocalDateTime.now(zone).format(storeDateTime)
    fun storeDateTime(dt: LocalDateTime): String = dt.format(storeDateTime)
    fun parseStoreDateTime(s: String): LocalDateTime? = runCatching { LocalDateTime.parse(s, storeDateTime) }.getOrNull()

    fun startOfDayMillis(d: LocalDate): Long = d.atStartOfDay(zone).toInstant().toEpochMilli()
    fun millisAt(d: LocalDate, minuteOfDay: Int): Long =
        d.atStartOfDay(zone).plusMinutes(minuteOfDay.toLong()).toInstant().toEpochMilli()
    fun millis(dt: LocalDateTime): Long = dt.atZone(zone).toInstant().toEpochMilli()
    fun dateOf(millis: Long): LocalDate = Instant.ofEpochMilli(millis).atZone(zone).toLocalDate()

    /** Display for a stored date ("2026-11-29") or date-time ("2026-11-29T09:30"). */
    fun fmtStored(v: String): String {
        if (v.isBlank()) return ""
        parseStoreDateTime(v)?.let { return it.format(dateTimeFmt) }
        parseKey(v)?.let { return fmtShort(it) }
        return v
    }

    /** Sort key for a stored date or date-time string. */
    fun storedMillis(v: String): Long {
        parseStoreDateTime(v)?.let { return millis(it) }
        parseKey(v)?.let { return startOfDayMillis(it) }
        return 0L
    }

    fun fmtDateTime(millis: Long): String =
        Instant.ofEpochMilli(millis).atZone(zone).toLocalDateTime().format(dateTimeFmt)
}

/**
 * Days of the week as a 7-bit mask: bit 0 = Monday ... bit 6 = Sunday
 * (java.time DayOfWeek.value - 1).
 */
object DaysMask {
    const val ALL = 0b1111111
    private val names = listOf("mon", "tue", "wed", "thu", "fri", "sat", "sun")
    val shortLabels = listOf("M", "T", "W", "T", "F", "S", "S")

    fun includes(mask: Int, day: DayOfWeek): Boolean = mask and (1 shl (day.value - 1)) != 0
    fun toggle(mask: Int, index: Int): Int = mask xor (1 shl index)
    fun has(mask: Int, index: Int): Boolean = mask and (1 shl index) != 0

    /** "daily", "weekdays", "weekends" or a list like "mon,wed,fri". */
    fun parse(s: String): Int {
        val t = s.trim().lowercase()
        return when (t) {
            "", "daily", "everyday", "all" -> ALL
            "weekdays" -> 0b0011111
            "weekends" -> 0b1100000
            else -> t.split(",").map { it.trim().take(3) }.fold(0) { acc, n ->
                val i = names.indexOf(n)
                if (i >= 0) acc or (1 shl i) else acc
            }.let { if (it == 0) ALL else it }
        }
    }

    fun format(mask: Int): String = when (mask and ALL) {
        ALL -> "daily"
        0b0011111 -> "weekdays"
        0b1100000 -> "weekends"
        else -> names.filterIndexed { i, _ -> has(mask, i) }.joinToString(",")
    }

    fun describe(mask: Int): String = when (mask and ALL) {
        ALL -> "Every day"
        0b0011111 -> "Weekdays"
        0b1100000 -> "Weekends"
        else -> names.filterIndexed { i, _ -> has(mask, i) }.joinToString(" ") { it.replaceFirstChar(Char::uppercase) }
    }
}
