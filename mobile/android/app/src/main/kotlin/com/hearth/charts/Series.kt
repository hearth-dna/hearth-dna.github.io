package com.hearth.charts

import com.hearth.data.HealthEntry
import com.hearth.data.HealthKind
import com.hearth.data.Person
import com.hearth.health.MEASUREMENT_PRESETS
import com.hearth.health.SYMPTOM_PRESETS
import com.hearth.health.presetOf
import java.math.BigDecimal
import java.math.MathContext
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow

/**
 * Port of frontend/src/charts/series.ts: every numeric health-log reading, grouped into metrics
 * (one measurement preset, one symptom's severity, or one custom title and unit), ready to draw
 * over time. Pure; SeriesTest mirrors series.test.ts.
 *
 * The phones do not carry the lab catalogue (docs/architecture/native-apps.md, "Not on the phones
 * yet"), so a lab result is charted by its title and unit as printed, without unit conversion or
 * its printed range, and a symptom by its severity only.
 */

/** What a metric is, for its label: the screen resolves names through i18n. */
sealed interface MetricSource {
    /** A measurement preset; [part] 0 or 1 for one half of a pair (blood pressure). */
    data class Preset(val preset: String, val part: Int? = null) : MetricSource

    data class Custom(val title: String) : MetricSource

    /** A symptom's severity; [preset] is null for a symptom typed in the person's own words. */
    data class Symptom(val preset: String?, val title: String) : MetricSource

    /** Worked out from other readings: BMI from a weight and the height at that time. */
    data object Bmi : MetricSource
}

/** The picker's groups, named by `charts.group.<id>`. */
enum class MetricGroup(val id: String) { LAB("lab"), MEASUREMENT("measurement"), SYMPTOM("symptom"), OTHER("other") }

data class Metric(
    val key: String,
    val source: MetricSource,
    val unit: String,
    val group: MetricGroup,
    val count: Int,
    val personIds: List<String>,
)

/** [t] is ms since the epoch, local time; noon when no time was recorded. */
data class Point(val t: Long, val value: Double, val entry: HealthEntry)

data class PersonSeries(val personId: String, val points: List<Point>)

data class Panel(val key: String, val source: MetricSource, val unit: String, val series: List<PersonSeries>)

class Reading(
    val key: String,
    val source: MetricSource,
    val unit: String,
    val group: MetricGroup,
    val value: Double,
    val entry: HealthEntry,
    val t: Long,
)

/** When an entry happened, or null when its date or time does not read as one. */
fun pointTime(date: String, time: String, zone: ZoneId = ZoneId.systemDefault()): Long? = runCatching {
    LocalDateTime.parse("${date}T${time.ifEmpty { "12:00" }}").atZone(zone).toInstant().toEpochMilli()
}.getOrNull()

private fun presetFor(e: HealthEntry) =
    MEASUREMENT_PRESETS.firstOrNull { it.title.lowercase() == e.title.trim().lowercase() && it.unit == e.unit }

/** The symptom preset an entry names, by its title or a synonym (presets.ts `symptomPreset`). */
private fun symptomPreset(title: String) = presetOf(HealthKind.SYMPTOM, title)?.takeIf { it in SYMPTOM_PRESETS }

private fun symptomKey(e: HealthEntry) = "s:${symptomPreset(e.title)?.id ?: e.title.trim().lowercase()}:severity"

/** Every chartable number in an entry: none, one, or two (a blood pressure pair). */
fun readings(e: HealthEntry): List<Reading> {
    val t = pointTime(e.date, e.time) ?: return emptyList()
    if (e.kind == HealthKind.SYMPTOM) {
        val severity = e.severity ?: return emptyList()
        val source = MetricSource.Symptom(symptomPreset(e.title)?.id, e.title.trim())
        return listOf(Reading(symptomKey(e), source, "/10", MetricGroup.SYMPTOM, severity.toDouble(), e, t))
    }
    val value = e.value?.takeIf { it.isFinite() } ?: return emptyList()
    val preset = if (e.kind == HealthKind.MEASUREMENT) presetFor(e) else null
    if (preset != null) {
        fun one(part: Int, v: Double) = Reading(
            if (preset.pair != null) "m:${preset.id}:$part" else "m:${preset.id}",
            MetricSource.Preset(preset.id, part.takeIf { preset.pair != null }),
            e.unit, MetricGroup.MEASUREMENT, v, e, t,
        )
        return if (preset.pair != null && e.value2 != null) listOf(one(0, value), one(1, e.value2)) else listOf(one(0, value))
    }
    val title = e.title.trim()
    val group = when (e.kind) {
        HealthKind.MEASUREMENT -> MetricGroup.MEASUREMENT
        HealthKind.LAB -> MetricGroup.LAB
        else -> MetricGroup.OTHER
    }
    return listOf(Reading("t:${title.lowercase()}|${e.unit}", MetricSource.Custom(title), e.unit, group, value, e, t))
}

/**
 * The metrics a log entry's "Chart over time" opens: its own readings', and for a symptom its
 * severity even when this one was not rated, so it still leads to the ones that were.
 */
fun entryMetricKeys(e: HealthEntry): List<String> {
    val keys = readings(e).map { it.key }
    return if (e.kind == HealthKind.SYMPTOM && keys.isEmpty()) listOf(symptomKey(e)) else keys
}

private const val DAY = 86_400_000L

/** A child's height is only trusted this far from the weighing when it cannot be interpolated. */
private const val CHILD_HEIGHT_DAYS = 90

/**
 * BMI for every weighing that has a height to go with it: interpolated between the person's
 * heights before and after, else the nearest height (within 90 days for a child; any for an adult
 * or someone whose age is unknown, whose height does not change). kg and cm only.
 */
fun bmiReadings(entries: List<HealthEntry>, persons: List<Person>): List<Reading> {
    class Sides(val w: MutableList<Point> = mutableListOf(), val h: MutableList<Point> = mutableListOf())
    val byPerson = LinkedHashMap<String, Sides>()
    for (e in entries) {
        val value = e.value ?: continue
        if (e.kind != HealthKind.MEASUREMENT || !(value > 0)) continue
        val id = presetFor(e)?.id
        val t = pointTime(e.date, e.time) ?: continue
        val sides = byPerson.getOrPut(e.personId) { Sides() }
        if (id == "weight" && e.unit == "kg") sides.w.add(Point(t, value, e))
        else if (id == "height" && e.unit == "cm") sides.h.add(Point(t, value, e))
    }
    val out = mutableListOf<Reading>()
    for ((personId, sides) in byPerson) {
        if (sides.h.isEmpty()) continue
        val h = sides.h.sortedBy { it.t }
        val person = persons.firstOrNull { it.id == personId }
        for (wt in sides.w) {
            val age = person?.let { ageYears(it, wt.t.toDouble()) }
            val before = h.lastOrNull { it.t <= wt.t }
            val after = h.firstOrNull { it.t >= wt.t }
            val cm = if (before != null && after != null) {
                if (after.t == before.t) before.value
                else before.value + (after.value - before.value) * (wt.t - before.t) / (after.t - before.t)
            } else {
                val near = (before ?: after)!!
                if (age == null || age >= 20 || abs(near.t - wt.t) <= CHILD_HEIGHT_DAYS * DAY) near.value else continue
            }
            val bmi = Math.round(wt.value / (cm / 100).pow(2) * 10) / 10.0
            out.add(Reading("d:bmi", MetricSource.Bmi, "kg/m²", MetricGroup.MEASUREMENT, bmi, wt.entry, wt.t))
        }
    }
    return out
}

/** Every reading the charts know: each entry's own, then the derived ones (BMI). */
private fun allReadings(entries: List<HealthEntry>, persons: List<Person>) =
    entries.flatMap { readings(it) } + bmiReadings(entries, persons)

/** The metrics that have readings, most-recorded first. */
fun availableMetrics(entries: List<HealthEntry>, persons: List<Person> = emptyList()): List<Metric> =
    allReadings(entries, persons).groupBy { it.key }.map { (key, rs) ->
        Metric(key, rs[0].source, rs[0].unit, rs[0].group, rs.size, rs.map { it.entry.personId }.distinct())
    }.sortedWith(compareByDescending<Metric> { it.count }.thenBy { it.key })

/**
 * The panels for the chosen metrics and people, in the order chosen, points oldest first.
 * [from]/[to] are ms bounds (inclusive); null is open-ended.
 */
fun buildPanels(
    entries: List<HealthEntry>,
    metrics: List<String>,
    people: List<String>,
    from: Long? = null,
    to: Long? = null,
    persons: List<Person> = emptyList(),
): List<Panel> {
    // BMI pairs a weighing with heights outside the range too, so derive before cutting.
    val byKey = allReadings(entries.filter { it.personId in people }, persons)
        .filter { (from == null || it.t >= from) && (to == null || it.t <= to) && it.key in metrics }
        .groupBy { it.key }
    return metrics.mapNotNull { key ->
        val rs = byKey[key] ?: return@mapNotNull null
        val series = people.map { id ->
            PersonSeries(id, rs.filter { it.entry.personId == id }.map { Point(it.t, it.value, it.entry) }.sortedBy { it.t })
        }.filter { it.points.isNotEmpty() }
        Panel(key, rs[0].source, rs[0].unit, series)
    }
}

/**
 * A person's colour slot (1–8): their place among everyone, by creation order, so the colour
 * never changes when others are hidden. Past eight, slots repeat and the names carry identity.
 */
fun colourSlot(persons: List<Person>, personId: String): Int = (maxOf(0, persons.indexOfFirst { it.id == personId }) % 8) + 1

/** Round, readable axis ticks between lo and hi: 1, 2 or 5 × 10ⁿ steps, about [n] of them. */
fun niceTicks(lo: Double, hi: Double, n: Int = 4): List<Double> {
    if (!(hi > lo)) return listOf(lo)
    val raw = (hi - lo) / n
    val mag = 10.0.pow(floor(log10(raw)))
    val step = listOf(1, 2, 5, 10).map { it * mag }.reduce { a, b -> if (abs(b - raw) < abs(a - raw)) b else a }
    val out = mutableListOf<Double>()
    var v = ceil(lo / step) * step
    while (v <= hi + step * 1e-9) {
        out.add(BigDecimal(v).round(MathContext(12)).toDouble())
        v += step
    }
    return out
}

/** Date ticks at day or month boundaries, about [n] across the domain (TimeChart.tsx `dateTicks`). */
fun dateTicks(from: Long, to: Long, n: Int = 4, zone: ZoneId = ZoneId.systemDefault()): List<Long> {
    val days = (to - from).toDouble() / DAY
    val start = java.time.Instant.ofEpochMilli(from).atZone(zone).toLocalDate()
    fun ms(d: LocalDate) = d.atStartOfDay(zone).toInstant().toEpochMilli()
    val out = mutableListOf<Long>()
    if (days <= 62) {
        val step = maxOf(1L, ceil(days / n).toLong())
        var d = start.plusDays(1)
        while (ms(d) <= to) {
            out.add(ms(d))
            d = d.plusDays(step)
        }
    } else {
        val step = maxOf(1L, ceil(days / 30.4 / n).toLong())
        var d = start.withDayOfMonth(1).plusMonths(1)
        while (ms(d) <= to) {
            out.add(ms(d))
            d = d.plusMonths(step)
        }
    }
    return out
}

/** The value axis for what a chart draws: the extent, padded so nothing sits on the frame. */
fun valueRange(values: List<Double>): Pair<Double, Double> {
    val lo = values.min()
    val hi = values.max()
    val pad = if (hi > lo) (hi - lo) * 0.08 else (abs(hi) * 0.1).takeIf { it != 0.0 } ?: 1.0
    return lo - pad to hi + pad
}
