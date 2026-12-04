package app.healthtimeline

import android.app.Application
import app.healthtimeline.data.AppDatabase
import app.healthtimeline.data.Repo
import app.healthtimeline.notify.Notifications
import app.healthtimeline.notify.ReminderScheduler
import app.healthtimeline.setup.SetupManager

/** Holds the single database and repository for the whole process. */
class HealthApp : Application() {
    lateinit var db: AppDatabase
        private set
    lateinit var repo: Repo
        private set
    lateinit var setup: SetupManager
        private set

    override fun onCreate() {
        super.onCreate()
        instance = this
        db = AppDatabase.build(this)
        repo = Repo(this, db)
        setup = SetupManager(this, db, repo)
        Notifications.createChannels(this)
        ReminderScheduler.reschedule(this)
    }

    companion object {
        lateinit var instance: HealthApp
            private set
        val repo: Repo get() = instance.repo
        val setup: SetupManager get() = instance.setup
    }
}
