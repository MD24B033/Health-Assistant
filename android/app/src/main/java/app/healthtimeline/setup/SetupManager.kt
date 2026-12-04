package app.healthtimeline.setup

import android.content.Context
import android.net.Uri
import androidx.room.withTransaction
import app.healthtimeline.data.AppDatabase
import app.healthtimeline.data.Counter
import app.healthtimeline.data.GuideSection
import app.healthtimeline.data.Habit
import app.healthtimeline.data.Keys
import app.healthtimeline.data.Reminder
import app.healthtimeline.data.Repo
import app.healthtimeline.data.RoutineItem
import app.healthtimeline.data.Setting
import app.healthtimeline.model.Schemas
import app.healthtimeline.notify.ReminderScheduler
import app.healthtimeline.util.Dates
import app.healthtimeline.util.DaysMask
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.time.LocalDateTime

data class Template(val file: String, val name: String, val description: String)

/** Loads templates, applies setups, and reads/writes setup and backup files. */
class SetupManager(private val context: Context, private val db: AppDatabase, private val repo: Repo) {
    private val json = Json { ignoreUnknownKeys = true; prettyPrint = true; encodeDefaults = true }
    private val dao get() = repo.dao

    // ---------- templates ----------
    /** Templates bundled in assets/templates (debug builds can add more in src/debug/assets). */
    suspend fun templates(): List<Template> = withContext(Dispatchers.IO) {
        val files = context.assets.list("templates").orEmpty().filter { it.endsWith(".json") }.sorted()
        files.mapNotNull { f ->
            runCatching {
                val s = readAsset("templates/$f")
                val setup = json.decodeFromString(SetupFile.serializer(), s)
                Template(f, setup.name.ifBlank { f.removeSuffix(".json") }, setup.description)
            }.getOrNull()
        }
    }

    private fun readAsset(path: String) = context.assets.open(path).bufferedReader().use { it.readText() }

    suspend fun applyTemplate(file: String, replace: Boolean = true) {
        val setup = withContext(Dispatchers.IO) { json.decodeFromString(SetupFile.serializer(), readAsset("templates/$file")) }
        apply(setup, replace)
    }

    // ---------- apply ----------
    /**
     * Writes a setup into the database. With [replace], the routine, habits,
     * counters, guide and reminders are replaced; logged days and records are
     * never touched. Medications are added if one with the same name is absent.
     */
    suspend fun apply(setup: SetupFile, replace: Boolean) {
        val now = System.currentTimeMillis()
        db.withTransaction {
            if (replace) {
                dao.clearRoutine(); dao.clearHabits(); dao.clearCounters(); dao.clearGuide(); dao.clearReminders()
            }
            dao.upsertRoutineItems(setup.routine.mapNotNull { r ->
                val start = Dates.parseHm(r.time) ?: return@mapNotNull null
                RoutineItem(r.id, start, r.minutes.coerceAtLeast(1), r.title, r.detail, r.kind, DaysMask.parse(r.days), r.remind, now)
            })
            dao.upsertHabits(setup.habits.mapIndexed { i, h -> Habit(h.id, h.title, h.detail, i, true, now) })
            dao.upsertCounters(setup.counters.mapIndexed { i, c -> Counter(c.id, c.label, c.emoji, i, true, now) })
            dao.upsertGuide(setup.guide.mapIndexed { i, g ->
                GuideSection("guide-${i + 1}-${g.title.hashCode().toUInt().toString(16)}", g.title, g.points.joinToString("\n"), i, now)
            })
            dao.upsertReminders(setup.reminders.mapNotNull { r ->
                val minute = Dates.parseHm(r.time) ?: return@mapNotNull null
                Reminder(r.id, r.type, minute, DaysMask.parse(r.days), r.title, r.message, r.enabled, now)
            })
            if (setup.settings.isNotEmpty()) dao.upsertSettings(setup.settings.map { (k, v) -> Setting(k, v) })
        }
        if (setup.medications.isNotEmpty()) {
            val existing = repo.recordsNow(Schemas.MEDICATION).map { it.s("name").lowercase() }.toSet()
            for (m in setup.medications) {
                val name = m["name"].orEmpty()
                if (name.isBlank() || name.lowercase() in existing) continue
                repo.saveRecord(Schemas.MEDICATION, null, Schemas.defaults(Schemas.medication) + m)
            }
        }
        ReminderScheduler.reschedule(context)
    }

    // ---------- export ----------
    suspend fun currentSetup(): SetupFile {
        val settings = dao.settingsNow().associate { it.name to it.value } - Keys.ONBOARDED
        return SetupFile(
            name = settings[Keys.NAME]?.let { "$it's setup" } ?: "My setup",
            description = "Exported ${Dates.fmtShort(Dates.today())}",
            settings = settings,
            routine = dao.routineItemsNow().map {
                SetupRoutineItem(it.id, Dates.hm(it.startMinute), it.durationMinutes, it.title, it.detail, it.kind, DaysMask.format(it.daysMask), it.remind)
            },
            habits = dao.habitsNow().filter { it.active }.map { SetupHabit(it.id, it.title, it.detail) },
            counters = dao.countersNow().filter { it.active }.map { SetupCounter(it.id, it.label, it.emoji) },
            guide = dao.guideNow().map { SetupGuide(it.title, it.body.lines().filter { l -> l.isNotBlank() }) },
            reminders = dao.remindersNow().map {
                SetupReminder(it.id, it.type, Dates.hm(it.minuteOfDay), DaysMask.format(it.daysMask), it.title, it.message, it.enabled)
            },
        )
    }

    suspend fun backup(): Backup = Backup(
        exportedAt = LocalDateTime.now().toString(),
        setup = currentSetup(),
        dayLogs = dao.allDayLogs(),
        completions = dao.allCompletions(),
        counterValues = dao.allCounterValues(),
        records = dao.allRecords(),
    )

    // ---------- files (Storage Access Framework URIs) ----------
    suspend fun writeSetup(uri: Uri) = write(uri, json.encodeToString(SetupFile.serializer(), currentSetup()))

    suspend fun writeBackup(uri: Uri) = write(uri, json.encodeToString(Backup.serializer(), backup()))

    /**
     * Reads a setup or a backup file and applies it. Returns a short summary.
     * A backup restores logged data too, keeping whichever copy of a row is newer.
     */
    suspend fun import(uri: Uri, replaceSetup: Boolean): String {
        val text = withContext(Dispatchers.IO) {
            context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
        } ?: error("Could not open that file")
        val format = runCatching { json.parseToJsonElement(text).jsonObject["format"]?.jsonPrimitive?.content }.getOrNull()
        return when (format) {
            SetupFile.FORMAT -> {
                val setup = json.decodeFromString(SetupFile.serializer(), text)
                apply(setup, replaceSetup)
                "Setup \"${setup.name}\" applied"
            }
            Backup.FORMAT -> {
                val b = json.decodeFromString(Backup.serializer(), text)
                apply(b.setup, replaceSetup)
                restoreData(b)
                "Restored ${b.dayLogs.size} days and ${b.records.size} records"
            }
            else -> error("Not a Health Timeline setup or backup file")
        }
    }

    private suspend fun restoreData(b: Backup) {
        db.withTransaction {
            val days = dao.allDayLogs().associateBy { it.date }
            dao.upsertDayLogs(b.dayLogs.filter { (days[it.date]?.updatedAt ?: -1) < it.updatedAt })
            val done = dao.allCompletions().associateBy { it.date + "|" + it.itemKey }
            dao.upsertCompletions(b.completions.filter { (done[it.date + "|" + it.itemKey]?.updatedAt ?: -1) < it.updatedAt })
            val counts = dao.allCounterValues().associateBy { it.date + "|" + it.counterId }
            dao.upsertCounterValues(b.counterValues.filter { (counts[it.date + "|" + it.counterId]?.updatedAt ?: -1) < it.updatedAt })
            val records = dao.allRecords().associateBy { it.id }
            dao.upsertRecords(b.records.filter { (records[it.id]?.updatedAt ?: -1) < it.updatedAt })
        }
        ReminderScheduler.reschedule(context)
    }

    private suspend fun write(uri: Uri, text: String) = withContext(Dispatchers.IO) {
        context.contentResolver.openOutputStream(uri, "wt")?.bufferedWriter()?.use { it.write(text) }
            ?: error("Could not write that file")
    }
}
