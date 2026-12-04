package app.healthtimeline.ui

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

private val LightColors = lightColorScheme(
    primary = Color(0xFF0F766E),
    onPrimary = Color.White,
    primaryContainer = Color(0xFFD8EFEC),
    onPrimaryContainer = Color(0xFF06201D),
    secondary = Color(0xFF6D5BD0),
    background = Color(0xFFF6F7F5),
    surface = Color(0xFFF6F7F5),
)

private val DarkColors = darkColorScheme(
    primary = Color(0xFF2DD4BF),
    onPrimary = Color(0xFF06201D),
    primaryContainer = Color(0xFF123A35),
    onPrimaryContainer = Color(0xFFE8ECE9),
    secondary = Color(0xFFA796FF),
    background = Color(0xFF0F1412),
    surface = Color(0xFF0F1412),
)

/** Chart line colours, readable on light and dark backgrounds. */
object ChartColors {
    val teal = Color(0xFF14B8A6)
    val blue = Color(0xFF3B82F6)
    val orange = Color(0xFFF97316)
    val violet = Color(0xFF8B5CF6)
    val amber = Color(0xFFEAB308)
}

@Composable
fun HealthTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val context = LocalContext.current
    val colors = when {
        // Android 12+: follow the wallpaper colours like other native apps.
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        dark -> DarkColors
        else -> LightColors
    }
    MaterialTheme(colorScheme = colors, content = content)
}
