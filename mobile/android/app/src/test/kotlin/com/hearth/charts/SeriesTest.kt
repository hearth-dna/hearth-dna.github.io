package com.hearth.charts

import com.hearth.data.HealthEntry
import com.hearth.data.HealthKind
import com.hearth.data.Person
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Mirrors frontend/src/charts/series.test.ts and the BMI cases of reference.test.ts, for what the phones chart. */
class SeriesTest {
    private var n = 0

    private fun e(
        date: String,
        kind: HealthKind,
        title: String,
        value: Double? = null,
        unit: String = "",
        value2: Double? = null,
        severity: Int? = null,
        personId: String = "mum",
        time: String = "",
    ) = HealthEntry("e${++n}", personId, date, time, kind, title, "", "", "", severity, emptyList(), value, value2, unit, "t")

    private fun person(id: String = "kid", birthDate: String = "2020-01-01", birthYear: Int? = 2020, sex: String = "male") =
        Person(id, id, id, sex, birthYear, "", "", birthDate)

    private val log = listOf(
        e("2026-01-10", HealthKind.LAB, "Ferritin", 40.0, "ng/mL"),
        e("2026-03-10", HealthKind.LAB, "Ferritin", 55.0, "ng/mL"),
        e("2026-02-10", HealthKind.LAB, "Ferritin", 61.0, "ng/mL", personId = "dad"),
        e("2026-02-01", HealthKind.MEASUREMENT, "Blood pressure", 132.0, "mmHg", value2 = 84.0),
        e("2026-02-03", HealthKind.MEASUREMENT, "Weight", 71.5, "kg"),
        e("2026-02-04", HealthKind.MEASUREMENT, "Weight", 71.1, "kg", personId = "dad"),
        e("2026-02-05", HealthKind.MEASUREMENT, "Grip strength", 30.0, "kg"),
        e("2026-02-07", HealthKind.SYMPTOM, "Headache", severity = 5),
        e("2026-02-08", HealthKind.DIAGNOSIS, "Asthma"),
    )

    @Test fun `groups readings into presets, symptoms and titles, most recorded first`() {
        val ms = availableMetrics(log)
        assertEquals(
            listOf("t:ferritin|ng/mL", "m:weight", "m:blood-pressure:0", "m:blood-pressure:1", "s:headache:severity", "t:grip strength|kg"),
            ms.map { it.key },
        )
        assertEquals(Metric("t:ferritin|ng/mL", MetricSource.Custom("Ferritin"), "ng/mL", MetricGroup.LAB, 3, listOf("mum", "dad")), ms[0])
        assertEquals(MetricSource.Preset("weight"), ms[1].source)
        assertEquals(MetricSource.Preset("blood-pressure", 1), ms[3].source)
        assertEquals(MetricSource.Symptom("headache", "Headache"), ms[4].source)
        assertEquals("/10", ms[4].unit)
    }

    @Test fun `names what an entry is charted as`() {
        assertEquals(listOf("m:weight"), entryMetricKeys(log[4]))
        assertEquals(listOf("m:blood-pressure:0", "m:blood-pressure:1"), entryMetricKeys(log[3]))
        assertEquals(emptyList<String>(), entryMetricKeys(log[8]))
        // An unrated symptom leads to the ratings of the same symptom, under any name it has.
        assertEquals(listOf("s:headache:severity"), entryMetricKeys(e("2026-02-09", HealthKind.SYMPTOM, "головная боль")))
        assertEquals(listOf("s:headache:severity"), entryMetricKeys(log[7]))
    }

    @Test fun `splits blood pressure into systolic and diastolic`() {
        val ps = buildPanels(log, listOf("m:blood-pressure:0", "m:blood-pressure:1"), listOf("mum", "dad"))
        assertEquals(listOf(132.0, 84.0), ps.map { it.series[0].points[0].value })
    }

    @Test fun `keeps the chosen order, the chosen people and the time range`() {
        val all = listOf("mum", "dad")
        val ps = buildPanels(log, listOf("m:weight", "t:ferritin|ng/mL"), listOf("dad"))
        assertEquals(listOf("m:weight", "t:ferritin|ng/mL"), ps.map { it.key })
        assertTrue(ps.all { p -> p.series.all { it.personId == "dad" } })
        val mum = buildPanels(log, listOf("t:ferritin|ng/mL"), all)[0]
        assertEquals(listOf("mum", "dad"), mum.series.map { it.personId })
        assertEquals(listOf("2026-01-10", "2026-03-10"), mum.series[0].points.map { it.entry.date })
        val feb = buildPanels(log, listOf("t:ferritin|ng/mL"), all, from = pointTime("2026-02-01", "00:00"), to = pointTime("2026-02-28", "23:59"))
        assertEquals(listOf("dad"), feb[0].series.map { it.personId })
        assertEquals(emptyList<Panel>(), buildPanels(log, listOf("m:weight"), all, from = pointTime("2027-01-01", "")))
    }

    @Test fun `reads noon when no time was recorded and skips a date that is not one`() {
        assertEquals(pointTime("2026-02-01", "12:00"), pointTime("2026-02-01", ""))
        assertEquals(emptyList<Reading>(), readings(e("soon", HealthKind.MEASUREMENT, "Weight", 70.0, "kg")))
    }

    @Test fun `interpolates the height between the measurements around a weighing`() {
        val es = listOf(
            e("2024-01-01", HealthKind.MEASUREMENT, "Height", 100.0, "cm", personId = "kid"),
            e("2024-03-01", HealthKind.MEASUREMENT, "Weight", 20.0, "kg", personId = "kid"),
            e("2024-05-01", HealthKind.MEASUREMENT, "Height", 110.0, "cm", personId = "kid"),
        )
        // 2024-03-01 is 60 of 121 days in: 104.96 cm.
        val r = bmiReadings(es, listOf(person()))
        assertEquals(listOf(18.2), r.map { it.value })
        assertEquals("d:bmi", r[0].key)
        assertTrue(availableMetrics(es, listOf(person())).any { it.key == "d:bmi" })
    }

    @Test fun `does not trust a child's height from long before, but does an adult's`() {
        val es = listOf(
            e("2023-01-01", HealthKind.MEASUREMENT, "Height", 100.0, "cm", personId = "kid"),
            e("2024-01-01", HealthKind.MEASUREMENT, "Weight", 20.0, "kg", personId = "kid"),
        )
        assertEquals(emptyList<Reading>(), bmiReadings(es, listOf(person())))
        val adult = listOf(
            e("2020-01-01", HealthKind.MEASUREMENT, "Height", 180.0, "cm", personId = "dad"),
            e("2024-01-01", HealthKind.MEASUREMENT, "Weight", 81.0, "kg", personId = "dad"),
        )
        assertEquals(listOf(25.0), bmiReadings(adult, listOf(person("dad", "1980-01-01", 1980))).map { it.value })
    }

    @Test fun `gives a person the same colour whoever else is shown`() {
        val ps = (1..9).map { person("p$it") }
        assertEquals(1, colourSlot(ps, "p1"))
        assertEquals(8, colourSlot(ps, "p8"))
        assertEquals(1, colourSlot(ps, "p9"))
    }

    @Test fun `picks round ticks and pads the value axis`() {
        assertEquals(listOf(0.0, 5.0, 10.0, 15.0, 20.0), niceTicks(0.0, 20.0))
        assertEquals(listOf(36.5, 37.0, 37.5, 38.0), niceTicks(36.4, 38.2))
        assertEquals(listOf(5.0), niceTicks(5.0, 5.0))
        assertEquals(69.5 to 76.5, valueRange(listOf(70.0, 76.0)).let { Math.round(it.first * 10) / 10.0 to Math.round(it.second * 10) / 10.0 })
        assertEquals(63.0 to 77.0, valueRange(listOf(70.0)))
    }

    @Test fun `puts date ticks on day and month starts`() {
        val week = dateTicks(pointTime("2026-02-01", "")!!, pointTime("2026-02-08", "")!!)
        assertEquals(pointTime("2026-02-02", "00:00"), week.first())
        assertTrue(week.size in 3..7)
        val years = dateTicks(pointTime("2024-01-15", "")!!, pointTime("2026-01-15", "")!!)
        assertEquals(pointTime("2024-02-01", "00:00"), years.first())
        assertTrue(years.size in 3..5)
    }
}
