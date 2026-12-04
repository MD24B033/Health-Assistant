package app.healthtimeline.data

import android.content.Context
import app.healthtimeline.model.Rec
import app.healthtimeline.model.Schemas
import app.healthtimeline.notify.ReminderScheduler
import app.healthtimeline.util.Dates
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import java.time.LocalDate
import java.util.UUID

/**
 * The app's only way into the database. Stamps updatedAt on every write and
 * re-plans reminders whenever something that drives them changes.
 */
class Repo(private val context: Context, db: AppDatabase) {
    val dao: HealthDao = db.dao()

    private val json = Json { ignoreUnknownKeys = true }
    private val mapSerializer = MapSerializer(String.serializer(), String.serializer())

    private fun now() = System.currentTimeMillis()
    fun newId(prefix: String) = "$prefix-${UUID.randomUUID()}"

    private fun reschedule() = ReminderScheduler.reschedule(context)

    // ---------- day log ----------
    fun dayLog(date: LocalDate): Flow<DayLog?> = dao.dayLog(Dates.key(date))

    fun dayLogs(from: LocalDate, to: LocalDate): Flow<List<DayLog>> = dao.dayLogs(Dates.key(from), Dates.key(to))

    suspend fun updateDayLog(date: LocalDate, change: (DayLog) -> DayLog) {
        val key = Dates.key(date)
        val current = dao.dayLogNow(key) ?: DayLog(date = key)
        dao.upsertDayLog(change(current).copy(date = key, updatedAt = now()))
    }

    // ---------- completions & counters ----------
    fun completions(date: LocalDate): Flow<Set<String>> =
        dao.completions(Dates.key(date)).map { list -> list.map { it.itemKey }.toSet() }

    fun completionsBetween(from: LocalDate, to: LocalDate): Flow<List<Completion>> =
        dao.completionsBetween(Dates.key(from), Dates.key(to))

    suspend fun setDone(date: LocalDate, itemKey: String, done: Boolean) =
        dao.upsertCompletion(Completion(Dates.key(date), itemKey, done, now()))

    fun counterValues(date: LocalDate): Flow<Map<String, Int>> =
        dao.counterValues(Dates.key(date)).map { list -> list.associate { it.counterId to it.value } }

    fun counterValuesBetween(from: LocalDate, to: LocalDate): Flow<List<CounterValue>> =
        dao.counterValuesBetween(Dates.key(from), Dates.key(to))

    suspend fun bumpCounter(date: LocalDate, counterId: String, delta: Int) {
        val key = Dates.key(date)
        val current = dao.counterValueNow(key, counterId)?.value ?: 0
        dao.upsertCounterValue(CounterValue(key, counterId, (current + delta).coerceAtLeast(0), now()))
    }

    // ---------- setup ----------
    fun routineItems() = dao.routineItems()
    fun habits() = dao.habits()
    fun counters() = dao.counters()
    fun guide() = dao.guide()
    fun reminders() = dao.reminders()

    suspend fun saveRoutineItem(item: RoutineItem) { dao.upsertRoutineItems(listOf(item.copy(updatedAt = now()))); reschedule() }
    suspend fun deleteRoutineItem(id: String) { dao.deleteRoutineItem(id); reschedule() }
    suspend fun saveHabit(h: Habit) = dao.upsertHabits(listOf(h.copy(updatedAt = now())))
    suspend fun deleteHabit(id: String) = dao.deleteHabit(id)
    suspend fun saveCounter(c: Counter) = dao.upsertCounters(listOf(c.copy(updatedAt = now())))
    suspend fun deleteCounter(id: String) = dao.deleteCounter(id)
    suspend fun saveGuideSection(g: GuideSection) = dao.upsertGuide(listOf(g.copy(updatedAt = now())))
    suspend fun deleteGuideSection(id: String) = dao.deleteGuideSection(id)
    suspend fun saveReminder(r: Reminder) { dao.upsertReminders(listOf(r.copy(updatedAt = now()))); reschedule() }
    suspend fun deleteReminder(id: String) { dao.deleteReminder(id); reschedule() }

    // ---------- records ----------
    fun toRec(e: RecordEntity): Rec = Rec(
        id = e.id, type = e.type, sortTime = e.sortTime, updatedAt = e.updatedAt,
        fields = runCatching { json.decodeFromString(mapSerializer, e.data) }.getOrDefault(emptyMap()),
    )

    fun encodeFields(fields: Map<String, String>): String = json.encodeToString(mapSerializer, fields)

    fun records(type: String): Flow<List<Rec>> = dao.records(type).map { list -> list.map(::toRec) }

    suspend fun recordsNow(type: String): List<Rec> = dao.recordsNow(type).map(::toRec)

    suspend fun record(id: String): Rec? = dao.record(id)?.takeIf { !it.deleted }?.let(::toRec)

    suspend fun saveRecord(type: String, id: String?, fields: Map<String, String>): String {
        val schema = Schemas.of(type)
        val clean = fields.filterValues { it.isNotBlank() }
        val recordId = id ?: newId(type)
        dao.upsertRecord(
            RecordEntity(recordId, type, Schemas.sortTime(schema, clean), encodeFields(clean), now(), deleted = false),
        )
        if (type == Schemas.MEDICATION || type == Schemas.APPOINTMENT) reschedule()
        return recordId
    }

    suspend fun deleteRecord(id: String) {
        val r = dao.record(id) ?: return
        dao.upsertRecord(r.copy(deleted = true, data = "{}", updatedAt = now()))
        if (r.type == Schemas.MEDICATION || r.type == Schemas.APPOINTMENT) reschedule()
    }

    // ---------- settings ----------
    val settings: Flow<Map<String, String>> = dao.settings().map { list -> list.associate { it.name to it.value } }

    suspend fun setting(name: String): String? = dao.setting(name)

    suspend fun setSetting(name: String, value: String) = dao.upsertSettings(listOf(Setting(name, value)))

    suspend fun setSettings(values: Map<String, String>) =
        dao.upsertSettings(values.map { (k, v) -> Setting(k, v) })
}

/** Setting names. */
object Keys {
    const val ONBOARDED = "onboarded"
    const val NAME = "profile.name"
    const val SUPPORT_LINE = "support.line"
    const val PLAN_START = "plan.start"
    const val PLAN_DAYS = "plan.days"
    const val PLAN_TARGET_HOURS = "plan.targetHours"
    const val CURRENCY = "currency"
    const val TRACK_FOOD_SPEND = "track.foodSpend"
}
