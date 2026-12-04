package app.healthtimeline.ui

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.mutableStateOf
import app.healthtimeline.notify.ReminderScheduler

class MainActivity : ComponentActivity() {
    /** Set when a notification opened the app; AppRoot jumps there and clears it. */
    private val openRequest = mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // Only on a fresh start; after rotation the extra must not yank the user back to Today.
        if (savedInstanceState == null) {
            openRequest.value = intent?.getStringExtra(EXTRA_OPEN)
            intent?.removeExtra(EXTRA_OPEN)
        }
        setContent {
            HealthTheme {
                AppRoot(openRequest = openRequest.value, onOpenHandled = { openRequest.value = null })
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openRequest.value = intent.getStringExtra(EXTRA_OPEN)
        intent.removeExtra(EXTRA_OPEN)
        setIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        // The user may have just granted notifications or exact alarms in system settings.
        ReminderScheduler.reschedule(this)
    }

    companion object {
        const val EXTRA_OPEN = "open"
        const val OPEN_TODAY = "today"
    }
}
