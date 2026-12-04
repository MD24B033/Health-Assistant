package app.healthtimeline.ui.screens

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import app.healthtimeline.BuildConfig
import app.healthtimeline.HealthApp
import app.healthtimeline.data.Keys
import app.healthtimeline.notify.Notifications
import app.healthtimeline.notify.ReminderScheduler
import app.healthtimeline.setup.Template
import app.healthtimeline.ui.CommitTextField
import app.healthtimeline.ui.ListRow
import app.healthtimeline.ui.LocalSnackbar
import app.healthtimeline.ui.Muted
import app.healthtimeline.ui.Nav
import app.healthtimeline.ui.PickerField
import app.healthtimeline.ui.SectionCard
import app.healthtimeline.ui.SubScaffold
import app.healthtimeline.ui.pickDate
import app.healthtimeline.util.Dates
import kotlinx.coroutines.launch

@Composable
fun SettingsScreen(nav: Nav, settings: Map<String, String>) {
    val context = LocalContext.current
    val repo = HealthApp.repo
    val setup = HealthApp.setup
    val scope = rememberCoroutineScope()
    val snackbar = LocalSnackbar.current

    // Re-read permission state whenever the screen comes back from system settings.
    var refresh by remember { mutableIntStateOf(0) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { refresh++ }
    val notificationsOk = remember(refresh) { Notifications.canPost(context) }
    val exactOk = remember(refresh) { ReminderScheduler.canScheduleExact(context) }
    val nextAt = remember(refresh, settings) { ReminderScheduler.nextAt(context) }

    val askNotifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { refresh++ }

    var templates by remember { mutableStateOf<List<Template>>(emptyList()) }
    var pendingTemplate by remember { mutableStateOf<Template?>(null) }
    LaunchedEffect(Unit) { templates = setup.templates() }

    fun report(block: suspend () -> String) = scope.launch {
        val msg = runCatching { block() }.getOrElse { it.message ?: "Something went wrong" }
        snackbar.showSnackbar(msg)
    }

    val exportSetup = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri: Uri? ->
        if (uri != null) report { setup.writeSetup(uri); "Setup exported" }
    }
    val exportBackup = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri: Uri? ->
        if (uri != null) report { setup.writeBackup(uri); "Backup saved" }
    }
    val importFile = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri != null) report { setup.import(uri, replaceSetup = true) }
    }

    SubScaffold("Settings", nav) { modifier ->
        Column(
            modifier.verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            SectionCard("Profile") {
                CommitTextField(settings[Keys.NAME].orEmpty(), "Your name", { v -> scope.launch { repo.setSetting(Keys.NAME, v.trim()) } })
                CommitTextField(
                    settings[Keys.SUPPORT_LINE].orEmpty(), "Support line shown on low days",
                    { v -> scope.launch { repo.setSetting(Keys.SUPPORT_LINE, v.trim()) } }, minLines = 2,
                )
            }

            SectionCard("Reminders & permissions") {
                StatusRow("Notifications", notificationsOk)
                if (!notificationsOk) {
                    Button(onClick = {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
                        } else {
                            runCatching { context.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)) }
                        }
                    }) { Text("Allow notifications") }
                }
                StatusRow("Exact alarm times", exactOk)
                if (!exactOk && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    Muted("Without this, Android may deliver reminders a few minutes late.")
                    OutlinedButton(onClick = {
                        runCatching { context.startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}"))) }
                    }) { Text("Allow exact alarms") }
                }
                Muted("Some phones (Xiaomi, Oppo, Vivo, Realme, Samsung) stop reminders to save battery. If reminders go missing, set this app's battery use to Unrestricted.")
                OutlinedButton(onClick = { runCatching { context.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) } }) { Text("Battery settings") }
                Muted(if (nextAt != null) "Next reminder: ${Dates.fmtDateTime(nextAt)}" else "No reminders scheduled.")
            }

            SectionCard("Customise") {
                ListRow("🗓️", "Routine", "Your daily schedule and its reminders") { nav.push("config/routine") }
                ListRow("🔔", "Logging reminders", "Mood, sleep, win and daily log notifications") { nav.push("config/reminders") }
                ListRow("✅", "Habits", "Daily ticks on the Today screen") { nav.push("config/habits") }
                ListRow("💭", "Counters", "Things to catch: loops, urges, pauses") { nav.push("config/counters") }
                ListRow("📘", "Guide", "Your own notes and rules") { nav.push("config/guide") }
            }

            SectionCard("Study plan (optional)") {
                Muted("Counts hours from routine items of kind Study toward a target over a fixed number of days.")
                val start = settings[Keys.PLAN_START]?.let { Dates.parseKey(it) }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    PickerField("Start", start?.let { Dates.fmtShort(it) }.orEmpty(), onClick = {
                        pickDate(context, start ?: Dates.today()) { d -> scope.launch { repo.setSetting(Keys.PLAN_START, Dates.key(d)) } }
                    }, modifier = Modifier.weight(1f))
                    if (start != null) TextButton(onClick = { scope.launch { repo.setSetting(Keys.PLAN_START, "") } }) { Text("Clear") }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CommitTextField(settings[Keys.PLAN_DAYS].orEmpty(), "Days", { v -> scope.launch { repo.setSetting(Keys.PLAN_DAYS, v.filter(Char::isDigit)) } }, Modifier.weight(1f), number = true)
                    CommitTextField(settings[Keys.PLAN_TARGET_HOURS].orEmpty(), "Target hours", { v -> scope.launch { repo.setSetting(Keys.PLAN_TARGET_HOURS, v.filter { it.isDigit() || it == '.' }) } }, Modifier.weight(1f), number = true)
                }
            }

            SectionCard("Food spend (optional)") {
                SwitchRow("Track food spend on Today", settings[Keys.TRACK_FOOD_SPEND] == "true") { on ->
                    scope.launch { repo.setSetting(Keys.TRACK_FOOD_SPEND, on.toString()) }
                }
                CommitTextField(settings[Keys.CURRENCY].orEmpty(), "Currency symbol", { v -> scope.launch { repo.setSetting(Keys.CURRENCY, v.trim()) } })
            }

            SectionCard("Templates & files") {
                Muted("A setup file holds your routine, habits, counters, reminders, guide and settings, never your logged data. Share yours, or load someone else's.")
                templates.forEach { t -> ListRow("📦", "Load template: ${t.name}", t.description) { pendingTemplate = t } }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { importFile.launch(arrayOf("application/json", "*/*")) }) { Text("Import file") }
                    OutlinedButton(onClick = { exportSetup.launch("health-setup.json") }) { Text("Export setup") }
                }
            }

            SectionCard("Backup") {
                Muted("Everything (setup, every logged day and record) in one file. Restoring keeps whichever copy of each entry is newer.")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = { exportBackup.launch("health-backup-${Dates.key(Dates.today())}.json") }) { Text("Save backup") }
                    OutlinedButton(onClick = { importFile.launch(arrayOf("application/json", "*/*")) }) { Text("Restore") }
                }
            }

            SectionCard("About") {
                Muted("Health Timeline ${BuildConfig.VERSION_NAME}. Your data stays in this app's database on this phone; nothing is sent anywhere. This app is for tracking and reflection, not medical advice.")
            }
            Spacer(Modifier.height(24.dp))
        }
    }

    pendingTemplate?.let { t ->
        AlertDialog(
            onDismissRequest = { pendingTemplate = null },
            title = { Text("Load \"${t.name}\"?") },
            text = { Text("This replaces your routine, habits, counters, reminders and guide. Your logged days and records are kept.") },
            confirmButton = {
                TextButton(onClick = {
                    pendingTemplate = null
                    report { setup.applyTemplate(t.file); "Loaded ${t.name}" }
                }) { Text("Replace") }
            },
            dismissButton = { TextButton(onClick = { pendingTemplate = null }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun StatusRow(label: String, ok: Boolean) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        Text(label, modifier = Modifier.weight(1f))
        Text(if (ok) "✓ On" else "Off", fontWeight = FontWeight.SemiBold)
    }
}
