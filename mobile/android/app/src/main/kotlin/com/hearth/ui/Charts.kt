package com.hearth.ui

import android.content.Context
import android.text.format.DateFormat
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AssistChip
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.hearth.ask.healthKey
import com.hearth.ask.mergeKeys
import com.hearth.charts.Metric
import com.hearth.charts.MetricGroup
import com.hearth.charts.MetricSource
import com.hearth.charts.Missing
import com.hearth.charts.Panel
import com.hearth.charts.Point
import com.hearth.charts.Pt
import com.hearth.charts.Reference
import com.hearth.charts.TimeWindow
import com.hearth.charts.availableMetrics
import com.hearth.charts.buildPanels
import com.hearth.charts.colourSlot
import com.hearth.charts.dateTicks
import com.hearth.charts.fitWindow
import com.hearth.charts.hasReference
import com.hearth.charts.isZoomed
import com.hearth.charts.niceTicks
import com.hearth.charts.panWindow
import com.hearth.charts.percentileOf
import com.hearth.charts.pointsInView
import com.hearth.charts.referenceFor
import com.hearth.charts.valueRange
import com.hearth.charts.zoomWindow
import com.hearth.data.HealthEntry
import com.hearth.data.Person
import com.hearth.health.findPreset
import com.hearth.health.formatValue
import com.hearth.i18n.Strings
import com.hearth.kb.Kb
import org.json.JSONArray
import org.json.JSONObject
import java.math.BigDecimal
import java.math.MathContext
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

private const val DAY = 86_400_000L
private const val MAX_PEOPLE = 8
private const val CHARTS_KEY = "charts"

/** What Charts opens on: an entry's metrics for its person, or nothing for the last selection. */
data class ChartsFocus(val person: String = "", val metrics: List<String> = emptyList())

/** The time ranges, named by `charts.range.<id>`; [span] in ms, null for everything. */
private enum class ChartRange(val id: String, val span: Long?) {
    M3("3m", 92 * DAY), Y1("1y", 366 * DAY), Y5("5y", 5 * 366 * DAY), ALL("all", null)
}

/** The last selection, a convenience kept on this phone: ids only, never values. */
private class Selection(val people: List<String>, val metrics: List<String>, val range: ChartRange, val refs: Boolean) {
    fun toJson(): String = JSONObject()
        .put("people", JSONArray(people)).put("metrics", JSONArray(metrics)).put("range", range.id).put("refs", refs).toString()

    companion object {
        fun parse(json: String?): Selection? = runCatching {
            val o = JSONObject(json!!)
            fun strings(key: String) = o.getJSONArray(key).let { a -> (0 until a.length()).map { a.getString(it) } }
            Selection(strings("people"), strings("metrics"), ChartRange.entries.first { it.id == o.getString("range") }, o.optBoolean("refs", true))
        }.getOrNull()
    }
}

/** A metric's name in the app's language (ChartsPage.tsx `metricLabel`). */
fun metricLabel(s: MetricSource, t: Strings): String = when (s) {
    is MetricSource.Preset -> {
        val name = t("preset.${s.preset}")
        val pair = findPreset(s.preset)?.pair
        if (pair != null && s.part != null) "$name (${t("preset.pair.${if (s.part == 0) pair.first else pair.second}")})" else name
    }
    is MetricSource.Symptom -> "${s.preset?.let { t("preset.$it") } ?: s.title}: ${t("healthLog.severity")}"
    is MetricSource.Custom -> s.title
    MetricSource.Bmi -> t("charts.bmi")
}

/** One person's line in a chart: who, and their fixed colour. */
private class ChartLine(val personId: String, val name: String, val colour: Color)

/**
 * Charts (ChartsPage.tsx), over the Health tab: pick people, a time range and metrics, and see
 * each metric over time. One chart per metric, one line per person in that person's fixed colour,
 * every chart on the same time range, zoomed and moved together. Opened from an entry it starts on that entry's metrics for
 * its person, over all time, and leaves the remembered selection as it was.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChartsScreen(kb: Kb, persons: List<Person>, entries: List<HealthEntry>, focus: ChartsFocus, onDismiss: () -> Unit) {
    val t = LocalStrings.current
    val askAi = LocalAskAi.current
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("hearth.native", Context.MODE_PRIVATE) }
    val focused = focus.metrics.isNotEmpty()
    val saved = remember { if (focused) null else Selection.parse(prefs.getString(CHARTS_KEY, null)) }
    var people by remember { mutableStateOf(if (focused) listOf(focus.person).filter { it.isNotEmpty() }.ifEmpty { null } else saved?.people) }
    var metrics by remember { mutableStateOf(if (focused) focus.metrics else saved?.metrics) }
    var range by remember { mutableStateOf(saved?.range ?: ChartRange.ALL) }
    var refs by remember { mutableStateOf(saved?.refs ?: true) }
    var picking by remember { mutableStateOf(false) }
    /** The part of the time range every chart is zoomed to; null shows all of it. */
    var zoom by remember { mutableStateOf<TimeWindow?>(null) }

    val available = remember(entries, persons) { availableMetrics(entries, persons) }
    val withReadings = persons.filter { p -> available.any { p.id in it.personIds } }
    // Defaults, and a remembered selection pruned of what no longer exists.
    val chosenPeople = (people ?: withReadings.map { it.id }).filter { id -> withReadings.any { it.id == id } }.take(MAX_PEOPLE)
    val chosenMetrics = (metrics ?: available.take(3).map { it.key }).filter { k -> available.any { it.key == k } }
    fun save(p: List<String> = chosenPeople, m: List<String> = chosenMetrics, r: ChartRange = range, f: Boolean = refs) {
        people = p
        metrics = m
        if (r != range) zoom = null
        range = r
        refs = f
        if (!focused) prefs.edit().putString(CHARTS_KEY, Selection(p, m, r, f).toJson()).apply()
    }

    val now = remember { System.currentTimeMillis() }
    val span = range.span
    val panels = remember(entries, persons, chosenMetrics, chosenPeople, range) {
        buildPanels(entries, chosenMetrics, chosenPeople, from = span?.let { now - it }, persons = persons)
    }
    // One time axis for every chart: the range, or for "all" the extent of what is shown.
    val ts = panels.flatMap { p -> p.series.flatMap { s -> s.points.map { it.t } } }
    val domain = if (span != null) now - span to now else if (ts.isEmpty()) now - DAY to now else ts.min() - DAY to ts.max() + DAY
    // A window from before the selection changed is brought back inside what is shown now.
    val view = zoom?.let { fitWindow(it, domain) } ?: domain
    val zoomed = isZoomed(view, domain)
    fun setView(next: TimeWindow) {
        zoom = next.takeIf { isZoomed(it, domain) }
    }
    val lines = chosenPeople.map { id ->
        ChartLine(id, persons.firstOrNull { it.id == id }?.displayName ?: id, seriesColor(colourSlot(persons, id)))
    }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text(t("charts.title")) },
                    navigationIcon = { IconButton(onClick = onDismiss) { Icon(Icons.Filled.Close, contentDescription = t("common.close")) } },
                )
            },
            containerColor = MaterialTheme.colorScheme.background,
        ) { padding ->
            if (available.isEmpty()) {
                Text(
                    t("charts.empty"),
                    Modifier.padding(padding).padding(24.dp),
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                return@Scaffold
            }
            LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(top = padding.calculateTopPadding() + 8.dp, bottom = padding.calculateBottomPadding() + 24.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (withReadings.size > 1) {
                    item(key = "people") {
                        LazyRow(contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            items(withReadings, key = { it.id }) { p ->
                                val on = p.id in chosenPeople
                                FilterChip(
                                    selected = on,
                                    enabled = on || chosenPeople.size < MAX_PEOPLE,
                                    onClick = { save(p = if (on) chosenPeople - p.id else chosenPeople + p.id) },
                                    label = { Text(p.displayName) },
                                    leadingIcon = { Box(Modifier.size(10.dp).clip(CircleShape).background(seriesColor(colourSlot(persons, p.id)))) },
                                )
                            }
                        }
                    }
                }
                item(key = "range") {
                    LazyRow(contentPadding = PaddingValues(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        items(ChartRange.entries) { r ->
                            FilterChip(selected = range == r, onClick = { save(r = r) }, label = { Text(t("charts.range.${r.id}")) })
                        }
                        item {
                            AssistChip(
                                onClick = { setView(zoomWindow(view, domain, 2.0)) },
                                enabled = zoomed,
                                label = { Text("−") },
                                modifier = Modifier.semantics { contentDescription = t("charts.zoomOut") },
                            )
                        }
                        item {
                            AssistChip(
                                onClick = { setView(zoomWindow(view, domain, 0.5)) },
                                enabled = panels.isNotEmpty() && view.second - view.first > DAY,
                                label = { Text("+") },
                                modifier = Modifier.semantics { contentDescription = t("charts.zoomIn") },
                            )
                        }
                        item { AssistChip(onClick = { zoom = null }, enabled = zoomed, label = { Text(t("charts.zoomReset")) }) }
                    }
                }
                item(key = "what") {
                    Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        AssistChip(onClick = { picking = true }, label = { Text("${t("charts.metrics")} · ${chosenMetrics.size}") })
                        FilterChip(selected = refs, onClick = { save(f = !refs) }, label = { Text(t("charts.showReference")) })
                    }
                }
                if (panels.isNotEmpty()) {
                    item(key = "ask") {
                        // The readings drawn right now, newest first, go to Ask as records of the context pack.
                        AssistChip(
                            onClick = {
                                val points = panels.flatMap { p -> p.series.flatMap { it.points } }
                                    .filter { it.t >= view.first && it.t <= view.second }
                                    .sortedByDescending { it.t }
                                askAi.basket.keys = mergeKeys(askAi.basket.keys, points.map { healthKey(it.entry.personId, it.entry.id) })
                                onDismiss()
                                askAi.open()
                            },
                            label = { Text(t("charts.ask")) },
                            leadingIcon = { Icon(HearthIcons.Ai, contentDescription = null, Modifier.size(18.dp)) },
                            modifier = Modifier.padding(horizontal = 16.dp),
                        )
                    }
                }
                if (panels.isEmpty()) {
                    item(key = "none") {
                        Text(
                            t("charts.nothingSelected"),
                            Modifier.padding(horizontal = 16.dp, vertical = 24.dp),
                            style = MaterialTheme.typography.bodyLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                items(panels, key = { it.key }) { panel ->
                    val shown = lines.filter { l -> panel.series.any { it.personId == l.personId } }
                    // Whose reference is drawn: the first child with growth curves, else anyone with a range.
                    val candidates = if (refs && hasReference(kb, panel.key)) shown.mapNotNull { l ->
                        persons.firstOrNull { it.id == l.personId }?.let { who -> who to referenceFor(kb, panel.key, who, view.first.toDouble(), view.second.toDouble()) }
                    } else emptyList()
                    val pickedRef = candidates.minByOrNull { (_, r) -> if (r.reference?.growth == true) 0 else if (r.reference != null) 1 else if (r.missing != null) 2 else 3 }
                    val reference = pickedRef?.second?.reference
                    val whose = pickedRef?.first?.displayName ?: ""
                    val note = when {
                        // The birth date is set on the web's People page; the phones keep the year.
                        pickedRef?.second?.missing == Missing.SEX -> t("charts.refMissing.sex", "name" to whose)
                        reference == null -> null
                        reference.growth -> t("charts.refGrowth", "name" to whose)
                        else -> t("charts.refRange", "name" to whose, "label" to if (reference.label.isEmpty()) "" else " (${t("charts.ref.${reference.label}")})")
                    }
                    Box(Modifier.padding(horizontal = 16.dp)) {
                        TimeChart(panel, metricLabel(panel.source, t), shown, view, domain, { setView(it) }, reference, note) { personId, pt ->
                            persons.firstOrNull { it.id == personId }?.takeIf { refs }?.let { percentileOf(kb, panel.key, it, pt.t.toDouble(), pt.value) }
                        }
                    }
                }
            }
        }
        if (picking) {
            MetricPicker(available, chosenMetrics, onToggle = { key -> save(m = if (key in chosenMetrics) chosenMetrics - key else chosenMetrics + key) }) { picking = false }
        }
    }
}

/** Every metric that has readings, grouped as on the web, each with a checkbox. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MetricPicker(available: List<Metric>, chosen: List<String>, onToggle: (String) -> Unit, onDismiss: () -> Unit) {
    val t = LocalStrings.current
    var query by remember { mutableStateOf("") }
    val q = query.trim().lowercase()
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        LazyColumn(contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 32.dp)) {
            item(key = "search") {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
                    label = { Text(t("charts.search")) },
                    singleLine = true,
                )
            }
            for (g in MetricGroup.entries) {
                val ms = available.filter { it.group == g && (q.isEmpty() || metricLabel(it.source, t).lowercase().contains(q)) }
                if (ms.isEmpty()) continue
                item(key = "group-${g.id}") {
                    Text(
                        t("charts.group.${g.id}"),
                        Modifier.padding(top = 12.dp, bottom = 4.dp),
                        style = MaterialTheme.typography.labelLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                items(ms, key = { it.key }) { m ->
                    Row(Modifier.fillMaxWidth().clickable { onToggle(m.key) }, verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = m.key in chosen, onCheckedChange = { onToggle(m.key) })
                        Column {
                            Text(metricLabel(m.source, t) + if (m.unit.isEmpty()) "" else " (${m.unit})", style = MaterialTheme.typography.bodyLarge)
                            Text(t("charts.readings", "n" to m.count), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }
    }
}

/** 71.52 → "71.52", 138.64 → "138.6": four significant digits, in the language's digits and separators. */
private fun formatNumber(v: Double, locale: Locale): String =
    NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 6 }.format(BigDecimal(v).round(MathContext(4)))

/**
 * One metric over time (TimeChart.tsx): a 2dp line and ringed markers per person, reference curves
 * or ranges shaded underneath, and under the chart the reading at the chosen time: the latest in
 * view until a tap or a drag across the chart picks another.
 *
 * [domain] is the part of [full] in view. Two fingers ask for another through [onView]: spreading
 * or pinching zooms around them, moving them together moves the window; a double tap shows
 * everything again.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TimeChart(
    panel: Panel,
    title: String,
    lines: List<ChartLine>,
    domain: TimeWindow,
    full: TimeWindow,
    onView: (TimeWindow) -> Unit,
    reference: Reference?,
    note: String?,
    percentile: (String, Point) -> Double?,
) {
    val t = LocalStrings.current
    val locale = t.locale
    val zone = remember { ZoneId.systemDefault() }
    val byPerson = lines.associateBy { it.personId }
    val series = panel.series.filter { it.personId in byPerson }
    val all = remember(series) { series.flatMap { s -> s.points.map { it.t } }.distinct().sorted() }
    if (all.isEmpty()) return
    val (x0, x1) = domain
    // What a tap can pick: the readings in view, or the nearest one when there is none.
    val times = all.filter { it in x0..x1 }.ifEmpty { listOf(all.minBy { abs(it - (x0 + x1) / 2) }) }
    var chosen by remember(all) { mutableStateOf<Long?>(null) }
    // A reading picked before the window moved off it is no longer picked.
    val picked = chosen?.takeIf { it in x0..x1 }
    val at = picked ?: times.last()
    // The pinch outlives the windows it asks for, so it reads the newest.
    val window by rememberUpdatedState(domain)
    val whole by rememberUpdatedState(full)
    val ask by rememberUpdatedState(onView)

    val refPoints: List<Pt> = reference?.let { r -> r.bands.flatMap { it.lower + it.upper } + r.lines.flatMap { it.points } }.orEmpty()
    val (lo, hi) = valueRange(series.flatMap { s -> pointsInView(s.points, domain).map { it.value } } + refPoints.filter { it.t >= x0 && it.t <= x1 }.map { it.v })
    val yTicks = niceTicks(lo, hi, 4).filter { it in lo..hi }
    val xTicks = remember(x0, x1) { dateTicks(x0, x1, 4, zone) }
    val long = x1 - x0 > 400 * DAY
    val tickFormat = remember(long, locale) { DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, if (long) "MMMyy" else "dMMM"), locale) }
    val dateFormat = remember(locale) { DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale) }
    fun date(ms: Long) = dateFormat.format(Instant.ofEpochMilli(ms).atZone(zone))

    // As recorded; a pair (blood pressure) and BMI show the number this chart draws.
    fun printed(p: Point): String {
        val drawn = "${formatNumber(p.value, locale)} ${panel.unit}".trim()
        return if (panel.source == MetricSource.Bmi || p.entry.value2 != null) drawn else formatValue(p.entry).ifEmpty { drawn }
    }
    val readout = series.map { s ->
        val p = s.points.minBy { abs(it.t - at) }
        val pc = percentile(s.personId, p)?.let { " · ${t("charts.percentile", "n" to it.roundToInt())}" } ?: ""
        val name = if (series.size > 1) "${byPerson.getValue(s.personId).name}: " else ""
        s.personId to "$name${printed(p)}$pc${if (p.t != at) " (${date(p.t)})" else ""}"
    }

    val card = MaterialTheme.colorScheme.surfaceContainerLowest
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    val grid = MaterialTheme.colorScheme.outlineVariant
    val band = MaterialTheme.colorScheme.primary.copy(alpha = 0.12f)
    val axisStyle = MaterialTheme.typography.labelSmall.copy(color = muted)
    val measurer = rememberTextMeasurer()
    val refLabels = reference?.let { r ->
        r.bands.flatMap { b -> b.labels?.let { listOf(it.first to b.lower.last(), it.second to b.upper.last()) } ?: emptyList() } +
            r.lines.map { t("charts.ref.${it.label}") to it.points.last() }
    }.orEmpty()

    OutlinedCard(
        Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(12.dp),
        colors = CardDefaults.outlinedCardColors(containerColor = card),
    ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(title, Modifier.weight(1f, fill = false), style = MaterialTheme.typography.titleMedium)
                if (panel.unit.isNotEmpty()) Text("· ${panel.unit}", style = MaterialTheme.typography.bodyMedium, color = muted)
            }
            if (note != null) Text(note, style = MaterialTheme.typography.bodySmall, color = muted)
            val spoken = "$title, ${date(at)}: ${readout.joinToString(", ") { it.second }}"
            Canvas(
                Modifier.fillMaxWidth().height(190.dp)
                    .semantics { contentDescription = spoken }
                    .pointerInput(times, x0, x1) {
                        val left = 44.dp.toPx()
                        val w = size.width - left - 12.dp.toPx()
                        fun pick(px: Float) {
                            val time = x0 + ((px - left) / w * (x1 - x0)).toLong()
                            chosen = times.minBy { abs(it - time) }
                        }
                        detectTapGestures(onDoubleTap = { ask(whole) }) { pick(it.x) }
                    }
                    .pointerInput(times, x0, x1) {
                        val left = 44.dp.toPx()
                        val w = size.width - left - 12.dp.toPx()
                        detectHorizontalDragGestures { change, _ ->
                            val time = x0 + ((change.position.x - left) / w * (x1 - x0)).toLong()
                            chosen = times.minBy { abs(it - time) }
                        }
                    }
                    // Last, so two fingers are taken before the drag above or the list's scroll sees them.
                    .pointerInput(Unit) {
                        val left = 44.dp.toPx()
                        val w = size.width - left - 12.dp.toPx()
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false)
                            do {
                                val event = awaitPointerEvent()
                                if (event.changes.count { it.pressed } > 1) {
                                    val (from, to) = window
                                    val under = from + ((event.calculateCentroid(useCurrent = false).x - left) / w * (to - from)).toLong()
                                    val spread = zoomWindow(window, whole, 1.0 / event.calculateZoom(), under)
                                    val moved = (-event.calculatePan().x / w * (spread.second - spread.first)).toLong()
                                    ask(panWindow(spread, whole, moved))
                                    event.changes.forEach { if (it.positionChanged()) it.consume() }
                                }
                            } while (event.changes.any { it.pressed })
                        }
                    },
            ) {
                val left = 44.dp.toPx()
                val top = 10.dp.toPx()
                val w = size.width - left - 12.dp.toPx()
                val h = size.height - top - 24.dp.toPx()
                fun x(v: Double) = left + if (x1 > x0) ((v - x0) / (x1 - x0)).toFloat() * w else w / 2
                fun y(v: Double) = top + h - ((v - lo) / (hi - lo)).toFloat() * h
                fun path(points: List<Pt>) = Path().apply {
                    points.forEachIndexed { i, p -> if (i == 0) moveTo(x(p.t), y(p.v)) else lineTo(x(p.t), y(p.v)) }
                }

                if (reference != null) {
                    clipRect(left, top, left + w, top + h) {
                        for (b in reference.bands) drawPath(path(b.upper + b.lower.reversed()).apply { close() }, band)
                        for (l in reference.lines) {
                            drawPath(
                                path(l.points),
                                muted,
                                style = Stroke(1.25.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))),
                            )
                        }
                    }
                    // Where curves run close together, keep only labels that do not overlap.
                    val placed = refLabels.filter { it.second.v in lo..hi }.sortedBy { y(it.second.v) }
                    placed.forEachIndexed { i, (text, pt) ->
                        if (placed.take(i).any { abs(y(it.second.v) - y(pt.v)) < 10.dp.toPx() }) return@forEachIndexed
                        val layout = measurer.measure(text, axisStyle)
                        val right = minOf(x(pt.t), left + w) - 3.dp.toPx()
                        drawText(layout, topLeft = Offset(maxOf(left, right - layout.size.width), y(pt.v) - layout.size.height - 1.dp.toPx()))
                    }
                }
                for (v in yTicks) {
                    drawLine(grid, Offset(left, y(v)), Offset(left + w, y(v)))
                    val layout = measurer.measure(formatNumber(v, locale), axisStyle)
                    drawText(layout, topLeft = Offset(maxOf(0f, left - 6.dp.toPx() - layout.size.width), y(v) - layout.size.height / 2f))
                }
                for (v in xTicks) {
                    val layout = measurer.measure(tickFormat.format(Instant.ofEpochMilli(v).atZone(zone)), axisStyle)
                    val centre = x(v.toDouble()) - layout.size.width / 2f
                    drawText(layout, topLeft = Offset(centre.coerceIn(0f, maxOf(0f, size.width - layout.size.width)), size.height - layout.size.height))
                }
                picked?.let {
                    val px = x(it.toDouble())
                    drawLine(muted, Offset(px, top), Offset(px, top + h), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                }
                for (s in series) {
                    val colour = byPerson.getValue(s.personId).colour
                    val drawn = pointsInView(s.points, domain)
                    if (drawn.size > 1) {
                        clipRect(left, top, left + w, top + h) {
                            drawPath(
                                path(drawn.map { Pt(it.t.toDouble(), it.value) }),
                                colour,
                                style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
                            )
                        }
                    }
                    for (p in drawn.filter { it.t in x0..x1 }) {
                        val centre = Offset(x(p.t.toDouble()), y(p.value))
                        val r = if (picked == p.t) 5.5.dp.toPx() else 4.dp.toPx()
                        drawCircle(card, r + 1.dp.toPx(), centre)
                        drawCircle(colour, r, centre)
                    }
                }
            }
            Text(date(at), style = MaterialTheme.typography.labelMedium, color = muted)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                for ((personId, text) in readout) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Box(Modifier.size(10.dp).clip(CircleShape).background(byPerson.getValue(personId).colour))
                        Text(text, style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
        }
    }
}
