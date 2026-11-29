package com.hearth.charts

import com.hearth.data.Person
import com.hearth.kb.Kb
import com.hearth.kb.Lms
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * Port of frontend/src/charts/reference.ts: reference values in a chart's own coordinates (time,
 * value) for one person: the WHO growth curves for a child's weight, height, BMI and head
 * circumference, and the curated normal ranges for adult BMI and vital signs
 * (kb/reviewed/ranges.json). Pure; ReferenceTest mirrors reference.test.ts.
 */

private const val DAY = 86_400_000.0
private const val MONTH = 30.4375 * DAY
private const val YEAR = 365.25 * DAY

/** Which WHO indicator a chart metric is compared with. */
private val GROWTH = mapOf("m:weight" to "wfa", "m:height" to "lhfa", "d:bmi" to "bfa", "m:head-circumference" to "hcfa")

/** The percentiles drawn, as normal quantiles: P3, P15, P50, P85, P97. */
private val CURVES = listOf(-1.880794, -1.036433, 0.0, 1.036433, 1.880794)

/** A point of a reference curve: ms since the epoch and the value there. */
data class Pt(val t: Double, val v: Double)

/** A shaded area; [labels] name its lower and upper edge ("P3", "P97"). */
data class RefBand(val lower: List<Pt>, val upper: List<Pt>, val labels: Pair<String, String>? = null)

/** A dashed line: the median ("P50") or a threshold ("overweight"), named by `charts.ref.<label>`. */
data class RefLine(val label: String, val points: List<Pt>)

data class Reference(
    /** WHO growth curves rather than a flat range. */
    val growth: Boolean,
    /** The range's own label ("fasting"), or "". */
    val label: String,
    /** The first drawn lightest: P3–P97 then P15–P85, or one normal range. */
    val bands: List<RefBand>,
    val lines: List<RefLine>,
)

/** Why a metric with a reference has none drawn for this person. */
enum class Missing { BIRTH_DATE, SEX }

data class ReferenceResult(val reference: Reference?, val missing: Missing?)

private fun birth(p: Person, zone: ZoneId): Double? =
    runCatching { LocalDate.parse(p.birthDate).atStartOfDay(zone).toInstant().toEpochMilli().toDouble() }.getOrNull()

private fun midYear(p: Person, zone: ZoneId): Double? =
    p.birthYear?.takeIf { it != 0 }?.let { LocalDate.of(it, 7, 1).atStartOfDay(zone).toInstant().toEpochMilli().toDouble() }

/** Age in years at [t]: exact from the birth date, else from the year (mid-year), else null. */
fun ageYears(p: Person, t: Double, zone: ZoneId = ZoneId.systemDefault()): Double? =
    (birth(p, zone) ?: midYear(p, zone))?.let { (t - it) / YEAR }

/** L, M, S at a fractional month, interpolated between the monthly rows; null outside them. */
private fun lmsAt(rows: List<Lms>, month: Double): Lms? {
    if (month < 0 || month > rows.size - 1) return null
    val i = minOf(rows.size - 2, floor(month).toInt())
    val f = month - i
    val a = rows[i]
    val b = rows[i + 1]
    return Lms(a.l + (b.l - a.l) * f, a.m + (b.m - a.m) * f, a.s + (b.s - a.s) * f)
}

/** The value at normal quantile z (LMS method). */
fun lmsValue(x: Lms, z: Double): Double = if (x.l == 0.0) x.m * exp(x.s * z) else x.m * (1 + x.l * x.s * z).pow(1 / x.l)

/** The normal quantile of a value. */
fun lmsZ(x: Lms, value: Double): Double = if (x.l == 0.0) ln(value / x.m) / x.s else ((value / x.m).pow(x.l) - 1) / (x.l * x.s)

/** Standard normal CDF (Abramowitz–Stegun 7.1.26 erf, |error| < 1.5e-7). */
private fun phi(z: Double): Double {
    val x = abs(z) / sqrt(2.0)
    val t = 1 / (1 + 0.3275911 * x)
    val erf = 1 - ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-x * x)
    return if (z >= 0) (1 + erf) / 2 else (1 - erf) / 2
}

private fun rowsFor(kb: Kb, indicator: String, p: Person): List<Lms>? = when (p.sex) {
    "male" -> kb.growth[indicator]?.boys
    "female" -> kb.growth[indicator]?.girls
    else -> null
}

/** The WHO percentile (0–100) of a child's reading, or null when there is no curve for it. */
fun percentileOf(kb: Kb, metric: String, p: Person, t: Double, value: Double, zone: ZoneId = ZoneId.systemDefault()): Double? {
    val rows = GROWTH[metric]?.let { rowsFor(kb, it, p) } ?: return null
    val b = birth(p, zone) ?: return null
    if (!(value > 0)) return null
    return lmsAt(rows, (t - b) / MONTH)?.let { phi(lmsZ(it, value)) * 100 }
}

/** Time samples across [from, to]: about one per month, never fewer than two. */
private fun samples(from: Double, to: Double): List<Double> {
    val n = maxOf(2, minOf(240, ceil((to - from) / MONTH).toInt() + 1))
    return List(n) { i -> from + (to - from) * i / (n - 1) }
}

private fun growth(kb: Kb, indicator: String, p: Person, t0: Double, t1: Double, zone: ZoneId): Reference? {
    val b = birth(p, zone) ?: return null
    val rows = rowsFor(kb, indicator, p) ?: return null
    val from = maxOf(t0, b)
    val to = minOf(t1, b + (rows.size - 1) * MONTH)
    if (!(to > from)) return null
    val ts = samples(from, to)
    // The last sample can land a rounding error past the last row.
    fun curve(z: Double) = ts.map { t -> Pt(t, lmsValue(lmsAt(rows, minOf((t - b) / MONTH, rows.size - 1.0))!!, z)) }
    val (p3, p15, p50, p85, p97) = CURVES.map { curve(it) }
    return Reference(
        growth = true,
        label = "WHO",
        bands = listOf(RefBand(p3, p97, "P3" to "P97"), RefBand(p15, p85, "P15" to "P85")),
        lines = listOf(RefLine("P50", p50)),
    )
}

/**
 * The ranges that apply to this person across the domain, cut where an age band starts or ends.
 * Without any age, only adult ranges (no upper age) are drawn.
 */
private fun ranges(kb: Kb, metric: String, p: Person, t0: Double, t1: Double, zone: ZoneId): Reference? {
    val born = birth(p, zone) ?: midYear(p, zone)
    val bands = mutableListOf<RefBand>()
    val lines = mutableListOf<RefLine>()
    var label = ""
    for (r in kb.ranges.filter { it.metric == metric }) {
        var from = t0
        var to = t1
        if (born == null) {
            if (r.ageMax != null) continue
        } else {
            r.ageMin?.let { from = maxOf(from, born + it * YEAR) }
            r.ageMax?.let { to = minOf(to, born + it * YEAR) }
        }
        if (!(to > from)) continue
        fun flat(v: Double) = listOf(Pt(from, v), Pt(to, v))
        bands.add(RefBand(flat(r.low), flat(r.high)))
        for (l in r.lines) lines.add(RefLine(l.label, flat(l.value)))
        if (label.isEmpty()) label = r.label
    }
    return if (bands.isEmpty()) null else Reference(growth = false, label = label, bands = bands, lines = lines)
}

/** Whether a metric has any reference at all. */
fun hasReference(kb: Kb, metric: String): Boolean = metric in GROWTH || kb.ranges.any { it.metric == metric }

/**
 * The reference for one metric and person over the chart's time domain: the WHO curves while the
 * person is a child, the adult or age-banded range otherwise (BMI switches at 19). `missing` says
 * what the person needs before growth curves can be drawn.
 */
fun referenceFor(kb: Kb, metric: String, p: Person, t0: Double, t1: Double, zone: ZoneId = ZoneId.systemDefault()): ReferenceResult {
    val indicator = GROWTH[metric] ?: return ReferenceResult(ranges(kb, metric, p, t0, t1, zone), null)
    val age = ageYears(p, t0, zone)
    // A grown-up's weight or height has no curve; their BMI has the adult categories. With no age
    // at all, a metric that has an adult range gets it; one that has only curves asks for the date.
    val child = if (age == null) kb.ranges.none { it.metric == metric } else age < 19
    if (!child) return ReferenceResult(ranges(kb, metric, p, t0, t1, zone), null)
    if (birth(p, zone) == null) return ReferenceResult(null, Missing.BIRTH_DATE)
    if (p.sex != "male" && p.sex != "female") return ReferenceResult(null, Missing.SEX)
    val g = growth(kb, indicator, p, t0, t1, zone)
    val r = ranges(kb, metric, p, t0, t1, zone)
    if (g == null) return ReferenceResult(r, null)
    return ReferenceResult(if (r == null) g else g.copy(bands = g.bands + r.bands, lines = g.lines + r.lines), null)
}
