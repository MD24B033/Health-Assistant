package app.healthtimeline.ui

import android.graphics.Paint
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

data class ChartSeries(val label: String, val color: Color, val values: List<Double?>)

/**
 * Line chart drawn on a Canvas. [xs] are x positions (e.g. epoch millis),
 * aligned with each series' values; nulls leave gaps.
 */
@Composable
fun LineChart(
    xs: List<Long>,
    series: List<ChartSeries>,
    modifier: Modifier = Modifier,
    minY: Double? = null,
    maxY: Double? = null,
    band: Pair<Double?, Double?>? = null,
    xLabels: List<Pair<Long, String>> = emptyList(),
    height: Dp = 170.dp,
) {
    val all = series.flatMap { s -> s.values.filterNotNull() }
    if (all.isEmpty() || xs.isEmpty()) {
        EmptyText("No data in this range yet.")
        return
    }
    var lo = minY ?: all.min()
    var hi = maxY ?: all.max()
    if (band != null) {
        band.first?.let { lo = min(lo, it) }
        band.second?.let { hi = max(hi, it) }
    }
    if (lo == hi) { lo -= 1; hi += 1 }
    if (minY == null) { val p = (hi - lo) * 0.1; lo -= p; hi += p }
    val yMin = lo
    val yMax = hi
    val x0 = xs.min()
    val x1 = xs.max()

    val gridColor = MaterialTheme.colorScheme.outlineVariant
    val labelColor = MaterialTheme.colorScheme.onSurfaceVariant.toArgb()
    val bandColor = MaterialTheme.colorScheme.primaryContainer

    Column {
        Canvas(Modifier.fillMaxWidth().height(height)) {
            val left = 34.dp.toPx()
            val right = 8.dp.toPx()
            val top = 8.dp.toPx()
            val bottom = 22.dp.toPx()
            val w = size.width - left - right
            val h = size.height - top - bottom
            fun xp(x: Long) = left + if (x1 == x0) w / 2 else ((x - x0).toFloat() / (x1 - x0).toFloat()) * w
            fun yp(v: Double) = top + ((1 - (v - yMin) / (yMax - yMin)) * h).toFloat()

            val paint = Paint().apply {
                isAntiAlias = true
                textSize = 11.dp.toPx()
                color = labelColor
            }

            if (band != null) {
                val bLo = band.first ?: yMin
                val bHi = band.second ?: yMax
                drawRect(bandColor, topLeft = Offset(left, yp(bHi)), size = Size(w, max(0f, yp(bLo) - yp(bHi))))
            }
            val ticks = 4
            for (i in 0..ticks) {
                val v = yMin + (yMax - yMin) * i / ticks
                val y = yp(v)
                drawLine(gridColor, Offset(left, y), Offset(left + w, y), strokeWidth = 1f)
                paint.textAlign = Paint.Align.RIGHT
                val text = if (abs(yMax - yMin) < 10) String.format("%.1f", v) else v.toInt().toString()
                drawContext.canvas.nativeCanvas.drawText(text, left - 6.dp.toPx(), y + 4.dp.toPx(), paint)
            }
            xLabels.forEachIndexed { i, (x, text) ->
                paint.textAlign = when {
                    xLabels.size > 1 && i == 0 -> Paint.Align.LEFT
                    xLabels.size > 1 && i == xLabels.lastIndex -> Paint.Align.RIGHT
                    else -> Paint.Align.CENTER
                }
                drawContext.canvas.nativeCanvas.drawText(text, xp(x), size.height - 4.dp.toPx(), paint)
            }

            for (s in series) {
                val path = Path()
                var penDown = false
                s.values.forEachIndexed { i, v ->
                    if (v == null || i >= xs.size) { penDown = false; return@forEachIndexed }
                    val px = xp(xs[i]); val py = yp(v)
                    if (penDown) path.lineTo(px, py) else path.moveTo(px, py)
                    penDown = true
                }
                drawPath(path, s.color, style = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                s.values.forEachIndexed { i, v ->
                    if (v != null && i < xs.size) drawCircle(s.color, radius = 3.dp.toPx(), center = Offset(xp(xs[i]), yp(v)))
                }
            }
        }
        if (series.size > 1) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth()) {
                series.forEach { s ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Box(Modifier.size(10.dp).clip(RoundedCornerShape(3.dp)).background(s.color))
                        Muted(s.label)
                    }
                }
            }
        }
    }
}
