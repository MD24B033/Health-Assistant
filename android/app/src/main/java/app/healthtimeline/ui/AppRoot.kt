@file:OptIn(ExperimentalMaterial3Api::class)

package app.healthtimeline.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Insights
import androidx.compose.material.icons.filled.Psychology
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Today
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.toMutableStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.healthtimeline.HealthApp
import app.healthtimeline.data.Keys
import app.healthtimeline.ui.screens.ConfigScreen
import app.healthtimeline.ui.screens.MindScreen
import app.healthtimeline.ui.screens.OnboardingScreen
import app.healthtimeline.ui.screens.RecordEditorScreen
import app.healthtimeline.ui.screens.RecordsScreen
import app.healthtimeline.ui.screens.RoutineScreen
import app.healthtimeline.ui.screens.SettingsScreen
import app.healthtimeline.ui.screens.TodayScreen
import app.healthtimeline.ui.screens.TrendsScreen

enum class Tab(val label: String, val icon: ImageVector) {
    TODAY("Today", Icons.Filled.Today),
    ROUTINE("Routine", Icons.Filled.Schedule),
    MIND("Mind", Icons.Filled.Psychology),
    RECORDS("Records", Icons.Filled.Folder),
    TRENDS("Trends", Icons.Filled.Insights),
}

/**
 * Screens above the tabs, as a stack of string routes:
 *   settings · record/<type>/<id or new> · config/<routine|habits|counters|reminders|guide>
 */
class Nav(private val stack: SnapshotStateList<String>) {
    fun push(route: String) { stack.add(route) }
    fun pop() { if (stack.isNotEmpty()) stack.removeAt(stack.lastIndex) }
    fun editRecord(type: String, id: String? = null) = push("record/$type/${id ?: "new"}")
}

/** Snackbar messages from anywhere in the UI. */
val LocalSnackbar = staticCompositionLocalOf { SnackbarHostState() }

@Composable
fun AppRoot(openRequest: String?, onOpenHandled: () -> Unit) {
    val repo = HealthApp.repo
    val settings by repo.settings.collectAsStateWithLifecycle<Map<String, String>?>(initialValue = null)
    val snackbar = remember { SnackbarHostState() }

    CompositionLocalProvider(LocalSnackbar provides snackbar) {
        val s = settings
        when {
            s == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            s[Keys.ONBOARDED] != "1" -> OnboardingScreen()
            else -> MainShell(s, openRequest, onOpenHandled, snackbar)
        }
    }
}

@Composable
private fun MainShell(settings: Map<String, String>, openRequest: String?, onOpenHandled: () -> Unit, snackbar: SnackbarHostState) {
    var tab by rememberSaveable { mutableStateOf(Tab.TODAY) }
    val stack = rememberSaveable(
        saver = listSaver<SnapshotStateList<String>, String>(save = { it.toList() }, restore = { it.toMutableStateList() }),
    ) { mutableStateListOf() }
    val nav = remember(stack) { Nav(stack) }

    LaunchedEffect(openRequest) {
        if (openRequest != null) {
            stack.clear()
            tab = Tab.TODAY
            onOpenHandled()
        }
    }

    val top = stack.lastOrNull()
    BackHandler(enabled = top != null) { nav.pop() }

    if (top != null) {
        SubScreen(top, nav, settings)
    } else {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text(tab.label) },
                    actions = {
                        IconButton(onClick = { nav.push("settings") }) { Icon(Icons.Filled.Settings, contentDescription = "Settings") }
                    },
                )
            },
            bottomBar = {
                NavigationBar {
                    Tab.entries.forEach { t ->
                        NavigationBarItem(
                            selected = t == tab,
                            onClick = { tab = t },
                            icon = { Icon(t.icon, contentDescription = null) },
                            label = { Text(t.label) },
                        )
                    }
                }
            },
            snackbarHost = { SnackbarHost(snackbar) },
        ) { padding ->
            Box(Modifier.padding(padding)) {
                when (tab) {
                    Tab.TODAY -> TodayScreen(nav, settings)
                    Tab.ROUTINE -> RoutineScreen(nav, settings)
                    Tab.MIND -> MindScreen(nav)
                    Tab.RECORDS -> RecordsScreen(nav)
                    Tab.TRENDS -> TrendsScreen()
                }
            }
        }
    }
}

@Composable
private fun SubScreen(route: String, nav: Nav, settings: Map<String, String>) {
    val parts = route.split("/")
    when (parts.first()) {
        "settings" -> SettingsScreen(nav, settings)
        "record" -> RecordEditorScreen(type = parts[1], id = parts.getOrNull(2)?.takeIf { it != "new" }, nav = nav)
        "config" -> ConfigScreen(kind = parts[1], nav = nav)
        else -> LaunchedEffect(route) { nav.pop() }
    }
}

/** Scaffold for screens opened over the tabs: title, back arrow, optional actions. */
@Composable
fun SubScaffold(
    title: String,
    nav: Nav,
    actions: @Composable () -> Unit = {},
    floating: @Composable () -> Unit = {},
    content: @Composable (Modifier) -> Unit,
) {
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(title) },
                navigationIcon = {
                    IconButton(onClick = { nav.pop() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back") }
                },
                actions = { actions() },
            )
        },
        floatingActionButton = floating,
        snackbarHost = { SnackbarHost(LocalSnackbar.current) },
    ) { padding -> content(Modifier.padding(padding)) }
}
