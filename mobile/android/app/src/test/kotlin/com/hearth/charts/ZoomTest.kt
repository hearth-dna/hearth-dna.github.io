package com.hearth.charts

import com.hearth.data.HealthEntry
import com.hearth.data.HealthKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Mirrors frontend/src/charts/zoom.test.ts. */
class ZoomTest {
    private val day = 86_400_000L
    private val full = 0L to 100 * day

    @Test
    fun `zooming halves the window around its middle`() {
        assertEquals(25 * day to 75 * day, zoomWindow(full, full, 0.5))
    }

    @Test
    fun `zooming keeps the anchor where it is on screen`() {
        assertEquals(25 * day to 45 * day, zoomWindow(20 * day to 60 * day, full, 0.5, 30 * day))
    }

    @Test
    fun `zooming out near an edge stays inside the full domain`() {
        assertEquals(0L to 20 * day, zoomWindow(0L to 10 * day, full, 2.0, 10 * day))
        assertEquals(60 * day to 100 * day, zoomWindow(90 * day to 100 * day, full, 4.0))
    }

    @Test
    fun `the window is never more than the full domain or less than a day`() {
        assertEquals(full, zoomWindow(10 * day to 90 * day, full, 8.0))
        val (from, to) = zoomWindow(50 * day to 52 * day, full, 0.01)
        assertEquals(day, to - from)
        assertTrue(from >= 50 * day && to <= 52 * day)
    }

    @Test
    fun `a domain shorter than a day stays as it is`() {
        assertEquals(0L to day / 2, zoomWindow(0L to day / 2, 0L to day / 2, 0.5))
    }

    @Test
    fun `panning moves the window and stops at the ends`() {
        assertEquals(25 * day to 45 * day, panWindow(20 * day to 40 * day, full, 5 * day))
        assertEquals(0L to 20 * day, panWindow(20 * day to 40 * day, full, -50 * day))
        assertEquals(80 * day to 100 * day, panWindow(20 * day to 40 * day, full, 500 * day))
    }

    @Test
    fun `a window left over from another domain is brought back inside`() {
        assertEquals(0L to 40 * day, fitWindow(-10 * day to 30 * day, full))
        assertEquals(full, fitWindow(-50 * day to 500 * day, full))
    }

    @Test
    fun `only the full domain is not zoomed`() {
        assertFalse(isZoomed(full, full))
        assertTrue(isZoomed(0L to 99 * day, full))
        assertTrue(isZoomed(day to 100 * day, full))
    }

    private val entry = HealthEntry("e", "mum", "2026-01-01", "", HealthKind.MEASUREMENT, "Weight", "", "", "", null, emptyList(), 1.0, null, "kg", "t")
    private val points = listOf(1, 5, 10, 20, 40).map { Point(it * day, 1.0, entry) }
    private fun days(view: TimeWindow) = pointsInView(points, view).map { (it.t / day).toInt() }

    @Test
    fun `the points in view come with one neighbour on each side`() {
        assertEquals(listOf(5, 10, 20, 40), days(8 * day to 25 * day))
        assertEquals(listOf(1, 5, 10, 20), days(5 * day to 10 * day))
        assertEquals(listOf(10, 20), days(11 * day to 19 * day))
        assertEquals(listOf(1, 5, 10, 20, 40), days(full))
    }

    @Test
    fun `a window past either end keeps the nearest point`() {
        assertEquals(listOf(40), days(50 * day to 60 * day))
        assertEquals(listOf(1), days(0L to day / 2))
    }
}
