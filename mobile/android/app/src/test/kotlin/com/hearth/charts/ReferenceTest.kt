package com.hearth.charts

import com.hearth.data.Person
import com.hearth.kb.Kb
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** Mirrors frontend/src/charts/reference.test.ts, against the real kb.json. */
class ReferenceTest {
    private val kb = Kb.parse(File("../../../frontend/public/kb.json").readText())
    private val day = 86_400_000.0

    private fun at(date: String, time: String = "12:00") = pointTime(date, time)!!.toDouble()

    private fun person(birthDate: String = "2020-01-01", birthYear: Int? = 2020, sex: String = "male") =
        Person("kid", "kid", "Kid", sex, birthYear, "", "", birthDate)

    @Test fun `gives the published percentiles`() {
        // WHO weight-for-age, boys, 12 months: P3 7.8, P50 9.6, P97 11.8 kg.
        val w = kb.growth.getValue("wfa").boys[12]
        assertEquals(7.8, lmsValue(w, -1.880794), 0.05)
        assertEquals(9.6, lmsValue(w, 0.0), 0.05)
        assertEquals(11.8, lmsValue(w, 1.880794), 0.05)
        // WHO height-for-age, girls, 10 years: P50 138.6 cm.
        assertEquals(138.6, lmsValue(kb.growth.getValue("lhfa").girls[120], 0.0), 0.05)
    }

    @Test fun `places a child's reading on its percentile`() {
        val t = at("2021-01-01", "00:00")
        assertEquals(50.0, percentileOf(kb, "m:weight", person(), t, kb.growth.getValue("wfa").boys[12].m)!!, 0.5)
        assertTrue(percentileOf(kb, "m:weight", person(), t, 12.0)!! > 97)
        assertNull(percentileOf(kb, "m:heart-rate", person(), t, 100.0))
        assertNull(percentileOf(kb, "m:weight", person(birthDate = ""), t, 9.0))
    }

    @Test fun `draws P3 to P97 and P15 to P85 bands and the median for a child`() {
        val r = referenceFor(kb, "m:height", person(), at("2021-01-01"), at("2023-01-01"))
        assertNull(r.missing)
        assertTrue(r.reference!!.growth)
        assertEquals(listOf("P3" to "P97", "P15" to "P85"), r.reference!!.bands.map { it.labels })
        assertEquals(listOf("P50"), r.reference!!.lines.map { it.label })
        // A domain that runs past the last WHO month still ends on the last row.
        val late = referenceFor(kb, "m:weight", person(), at("2029-01-01"), at("2031-01-01")).reference!!
        assertTrue(late.lines[0].points.all { it.v.isFinite() })
    }

    @Test fun `says what is missing before a child's curves can be drawn`() {
        val (t0, t1) = at("2021-01-01") to at("2023-01-01")
        assertEquals(Missing.BIRTH_DATE, referenceFor(kb, "m:weight", person(birthDate = ""), t0, t1).missing)
        assertEquals(Missing.SEX, referenceFor(kb, "m:weight", person(sex = "unknown"), t0, t1).missing)
        // Nothing known about the age: weight has only curves, so ask; BMI falls back to adults.
        val nobody = person(birthDate = "", birthYear = null)
        assertEquals(Missing.BIRTH_DATE, referenceFor(kb, "m:weight", nobody, t0, t1).missing)
        assertEquals(listOf("underweight", "overweight", "obese"), referenceFor(kb, "d:bmi", nobody, t0, t1).reference!!.lines.map { it.label })
    }

    @Test fun `gives adults their ranges and no growth curve`() {
        val adult = person(birthDate = "1980-05-01", birthYear = 1980)
        val (t0, t1) = at("2021-01-01") to at("2023-01-01")
        assertNull(referenceFor(kb, "m:weight", adult, t0, t1).reference)
        val bp = referenceFor(kb, "m:blood-pressure:0", adult, t0, t1).reference!!
        assertEquals(90.0, bp.bands[0].lower[0].v, 0.0)
        assertEquals(120.0, bp.bands[0].upper[0].v, 0.0)
        // The phones often know the year only: the adult range still applies.
        assertEquals(120.0, referenceFor(kb, "m:blood-pressure:0", person(birthDate = "", birthYear = 1980), t0, t1).reference!!.bands[0].upper[0].v, 0.0)
    }

    @Test fun `cuts age-banded ranges where a birthday moves the band`() {
        // Pulse: 60–140 until 10 years, 60–100 after; the domain spans the 10th birthday.
        val r = referenceFor(kb, "m:heart-rate", person(), at("2029-06-01"), at("2030-06-01")).reference!!
        assertEquals(listOf(60.0 to 140.0, 60.0 to 100.0), r.bands.map { it.lower[0].v to it.upper[0].v })
        assertTrue(Math.abs(r.bands[0].upper[1].t - at("2030-01-01", "00:00")) < day)
    }
}
