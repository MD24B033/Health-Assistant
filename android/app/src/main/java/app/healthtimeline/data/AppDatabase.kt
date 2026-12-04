package app.healthtimeline.data

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase

@Database(
    entities = [
        DayLog::class, Completion::class, CounterValue::class,
        RoutineItem::class, Habit::class, Counter::class, GuideSection::class, Reminder::class,
        RecordEntity::class, Setting::class,
    ],
    version = 1,
    exportSchema = true,
)
abstract class AppDatabase : RoomDatabase() {
    abstract fun dao(): HealthDao

    companion object {
        fun build(context: Context): AppDatabase =
            Room.databaseBuilder(context.applicationContext, AppDatabase::class.java, "health.db").build()
    }
}
