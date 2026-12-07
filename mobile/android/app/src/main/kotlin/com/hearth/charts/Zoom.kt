package com.hearth.charts

import kotlin.math.roundToLong

/**
 * Zooming and panning a chart's time axis (frontend/src/charts/zoom.ts): the window is a part of
 * the full time domain, never outside it and never shorter than a day. Pure.
 */

/** A stretch of time, from and to in ms. */
typealias TimeWindow = Pair<Long, Long>

private const val MIN_SPAN = 86_400_000L

/** The window moved, and shortened if it must be, to lie inside the full domain. */
fun fitWindow(view: TimeWindow, full: TimeWindow): TimeWindow {
    val span = minOf(view.second - view.first, full.second - full.first)
    val from = view.first.coerceIn(full.first, full.second - span)
    return from to from + span
}

/**
 * The window scaled by [factor] (under 1 zooms in) with the time at [anchor] staying where it is
 * on screen: the middle for a button, the fingers for a pinch.
 */
fun zoomWindow(view: TimeWindow, full: TimeWindow, factor: Double, anchor: Long = (view.first + view.second) / 2): TimeWindow {
    val was = view.second - view.first
    val most = full.second - full.first
    val span = (was * factor).roundToLong().coerceIn(minOf(MIN_SPAN, most), most)
    val k = if (was > 0) (anchor - view.first).toDouble() / was else 0.5
    val from = (anchor - k * span).roundToLong()
    return fitWindow(from to from + span, full)
}

/** The window moved by [dt] ms, stopping at the ends of the full domain. */
fun panWindow(view: TimeWindow, full: TimeWindow, dt: Long): TimeWindow = fitWindow(view.first + dt to view.second + dt, full)

/** Whether the window shows less than the full domain. */
fun isZoomed(view: TimeWindow, full: TimeWindow): Boolean = view.first > full.first || view.second < full.second

/**
 * The points a window draws, oldest first as given: those inside it and the one just outside on
 * each side, which the line runs to. The value axis is scaled to these.
 */
fun pointsInView(points: List<Point>, view: TimeWindow): List<Point> {
    val first = points.indexOfFirst { it.t >= view.first }
    if (first < 0) return points.takeLast(1)
    var end = first
    while (end < points.size && points[end].t <= view.second) end++
    return points.subList(maxOf(0, first - 1), minOf(points.size, end + 1))
}
