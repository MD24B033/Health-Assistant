package app.healthtimeline.ui.screens

import android.Manifest
import android.net.Uri
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import app.healthtimeline.HealthApp
import app.healthtimeline.data.Keys
import app.healthtimeline.setup.Template
import app.healthtimeline.ui.Muted
import kotlinx.coroutines.launch

/**
 * First run: name, a starting setup (template or imported file), then the
 * notification permission. Nothing is personal until the user chooses it.
 */
@Composable
fun OnboardingScreen() {
    val repo = HealthApp.repo
    val setup = HealthApp.setup
    val scope = rememberCoroutineScope()

    var name by remember { mutableStateOf("") }
    var templates by remember { mutableStateOf<List<Template>>(emptyList()) }
    var chosen by remember { mutableStateOf<String?>(null) }
    var importedUri by remember { mutableStateOf<Uri?>(null) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        templates = setup.templates()
        // Debug builds may carry a personal template; prefer it, then the generic starter.
        if (chosen == null) {
            chosen = (templates.firstOrNull { it.file == "personal.json" }
                ?: templates.firstOrNull { it.file == "starter.json" }
                ?: templates.firstOrNull())?.file
        }
    }

    val finish: () -> Unit = {
        busy = true
        scope.launch {
            val result = runCatching {
                val uri = importedUri
                val file = chosen
                if (uri != null) setup.import(uri, replaceSetup = true)
                else if (file != null) setup.applyTemplate(file)
                if (name.isNotBlank()) repo.setSetting(Keys.NAME, name.trim())
                repo.setSetting(Keys.ONBOARDED, "1")
            }
            busy = false
            error = result.exceptionOrNull()?.message
        }
    }
    val askNotifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { finish() }
    val pickFile = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) { importedUri = uri; chosen = null }
    }

    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Column(
            Modifier.safeDrawingPadding().verticalScroll(rememberScrollState()).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Text("🌱", style = MaterialTheme.typography.displaySmall)
            Text("Health Timeline", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
            Text("Track sleep, mood, habits, routine and health records, with quick reminders that let you log straight from the notification. Everything stays on this phone.")

            OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Your name (optional)") }, singleLine = true, modifier = Modifier.fillMaxWidth())

            Text("How do you want to start?", style = MaterialTheme.typography.titleMedium)
            templates.forEach { t ->
                Choice(t.name, t.description, selected = chosen == t.file && importedUri == null) { chosen = t.file; importedUri = null }
            }
            Choice(
                "Import a setup or backup file",
                importedUri?.let { "Selected: ${it.lastPathSegment ?: "file"}" } ?: "Load a .json someone shared, or your own backup.",
                selected = importedUri != null,
            ) { pickFile.launch(arrayOf("application/json", "*/*")) }

            Muted("You can change everything later in Settings → Customise.")
            error?.let { Text(it, color = MaterialTheme.colorScheme.error) }

            Button(
                enabled = !busy && (chosen != null || importedUri != null),
                onClick = {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        // Ask for notifications first; finish() runs whatever the answer.
                        askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
                    } else {
                        finish()
                    }
                },
                modifier = Modifier.fillMaxWidth(),
            ) { Text(if (busy) "Setting up…" else "Get started") }
            OutlinedButton(onClick = { chosen = null; importedUri = null; finish() }, enabled = !busy, modifier = Modifier.fillMaxWidth()) {
                Text("Skip, start completely empty")
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
private fun Choice(title: String, subtitle: String, selected: Boolean, onClick: () -> Unit) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        shape = RoundedCornerShape(16.dp),
        border = if (selected) BorderStroke(2.dp, MaterialTheme.colorScheme.primary) else null,
        colors = CardDefaults.cardColors(
            containerColor = if (selected) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant,
        ),
    ) {
        Column(Modifier.padding(16.dp)) {
            Text(title, fontWeight = FontWeight.SemiBold)
            if (subtitle.isNotBlank()) Muted(subtitle)
        }
    }
}
