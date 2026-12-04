package app.healthtimeline.data

import androidx.room.Dao
import androidx.room.Query
import androidx.room.Upsert
import kotlinx.coroutines.flow.Flow

@Dao
interface HealthDao {
    // ---------- day log ----------
    @Query("SELECT * FROM day_log WHERE date = :date")
    fun dayLog(date: String): Flow<DayLog?>

    @Query("SELECT * FROM day_log WHERE date = :date")
    suspend fun dayLogNow(date: String): DayLog?

    @Query("SELECT * FROM day_log WHERE date BETWEEN :from AND :to ORDER BY date")
    fun dayLogs(from: String, to: String): Flow<List<DayLog>>

    @Query("SELECT * FROM day_log ORDER BY date")
    suspend fun allDayLogs(): List<DayLog>

    @Upsert
    suspend fun upsertDayLog(log: DayLog)

    @Upsert
    suspend fun upsertDayLogs(logs: List<DayLog>)

    // ---------- completions ----------
    @Query("SELECT * FROM completion WHERE date = :date AND done = 1")
    fun completions(date: String): Flow<List<Completion>>

    @Query("SELECT * FROM completion WHERE date BETWEEN :from AND :to AND done = 1")
    fun completionsBetween(from: String, to: String): Flow<List<Completion>>

    @Query("SELECT * FROM completion")
    suspend fun allCompletions(): List<Completion>

    @Upsert
    suspend fun upsertCompletion(c: Completion)

    @Upsert
    suspend fun upsertCompletions(list: List<Completion>)

    // ---------- counters ----------
    @Query("SELECT * FROM counter_value WHERE date = :date")
    fun counterValues(date: String): Flow<List<CounterValue>>

    @Query("SELECT * FROM counter_value WHERE date BETWEEN :from AND :to")
    fun counterValuesBetween(from: String, to: String): Flow<List<CounterValue>>

    @Query("SELECT * FROM counter_value WHERE date = :date AND counterId = :counterId")
    suspend fun counterValueNow(date: String, counterId: String): CounterValue?

    @Query("SELECT * FROM counter_value")
    suspend fun allCounterValues(): List<CounterValue>

    @Upsert
    suspend fun upsertCounterValue(v: CounterValue)

    @Upsert
    suspend fun upsertCounterValues(list: List<CounterValue>)

    // ---------- routine ----------
    @Query("SELECT * FROM routine_item ORDER BY startMinute, title")
    fun routineItems(): Flow<List<RoutineItem>>

    @Query("SELECT * FROM routine_item ORDER BY startMinute, title")
    suspend fun routineItemsNow(): List<RoutineItem>

    @Upsert
    suspend fun upsertRoutineItems(list: List<RoutineItem>)

    @Query("DELETE FROM routine_item WHERE id = :id")
    suspend fun deleteRoutineItem(id: String)

    @Query("DELETE FROM routine_item")
    suspend fun clearRoutine()

    // ---------- habits ----------
    @Query("SELECT * FROM habit ORDER BY sortOrder, title")
    fun habits(): Flow<List<Habit>>

    @Query("SELECT * FROM habit ORDER BY sortOrder, title")
    suspend fun habitsNow(): List<Habit>

    @Upsert
    suspend fun upsertHabits(list: List<Habit>)

    @Query("DELETE FROM habit WHERE id = :id")
    suspend fun deleteHabit(id: String)

    @Query("DELETE FROM habit")
    suspend fun clearHabits()

    // ---------- counters config ----------
    @Query("SELECT * FROM counter ORDER BY sortOrder, label")
    fun counters(): Flow<List<Counter>>

    @Query("SELECT * FROM counter ORDER BY sortOrder, label")
    suspend fun countersNow(): List<Counter>

    @Upsert
    suspend fun upsertCounters(list: List<Counter>)

    @Query("DELETE FROM counter WHERE id = :id")
    suspend fun deleteCounter(id: String)

    @Query("DELETE FROM counter")
    suspend fun clearCounters()

    // ---------- guide ----------
    @Query("SELECT * FROM guide_section ORDER BY sortOrder, title")
    fun guide(): Flow<List<GuideSection>>

    @Query("SELECT * FROM guide_section ORDER BY sortOrder, title")
    suspend fun guideNow(): List<GuideSection>

    @Upsert
    suspend fun upsertGuide(list: List<GuideSection>)

    @Query("DELETE FROM guide_section WHERE id = :id")
    suspend fun deleteGuideSection(id: String)

    @Query("DELETE FROM guide_section")
    suspend fun clearGuide()

    // ---------- reminders ----------
    @Query("SELECT * FROM reminder ORDER BY minuteOfDay, title")
    fun reminders(): Flow<List<Reminder>>

    @Query("SELECT * FROM reminder ORDER BY minuteOfDay, title")
    suspend fun remindersNow(): List<Reminder>

    @Upsert
    suspend fun upsertReminders(list: List<Reminder>)

    @Query("DELETE FROM reminder WHERE id = :id")
    suspend fun deleteReminder(id: String)

    @Query("DELETE FROM reminder")
    suspend fun clearReminders()

    // ---------- records ----------
    @Query("SELECT * FROM record WHERE type = :type AND deleted = 0 ORDER BY sortTime DESC")
    fun records(type: String): Flow<List<RecordEntity>>

    @Query("SELECT * FROM record WHERE type = :type AND deleted = 0 ORDER BY sortTime DESC")
    suspend fun recordsNow(type: String): List<RecordEntity>

    @Query("SELECT * FROM record WHERE id = :id")
    suspend fun record(id: String): RecordEntity?

    @Query("SELECT * FROM record WHERE deleted = 0")
    suspend fun allRecords(): List<RecordEntity>

    @Upsert
    suspend fun upsertRecord(r: RecordEntity)

    @Upsert
    suspend fun upsertRecords(list: List<RecordEntity>)

    // ---------- settings ----------
    @Query("SELECT * FROM setting")
    fun settings(): Flow<List<Setting>>

    @Query("SELECT * FROM setting")
    suspend fun settingsNow(): List<Setting>

    @Query("SELECT value FROM setting WHERE name = :name")
    suspend fun setting(name: String): String?

    @Upsert
    suspend fun upsertSettings(list: List<Setting>)
}
