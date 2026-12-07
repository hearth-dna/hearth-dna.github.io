/**
 * Zooming and panning a chart's time axis: the window is a part of the full time domain, never
 * outside it and never shorter than a day. Pure; the phones port it (Zoom.kt, ChartZoom.swift).
 */

/** A stretch of time, [from, to] in ms. */
export type TimeWindow = [number, number]

const MIN_SPAN = 86_400_000

/** The window moved, and shortened if it must be, to lie inside the full domain. */
export function fitWindow(view: TimeWindow, full: TimeWindow): TimeWindow {
  const span = Math.min(view[1] - view[0], full[1] - full[0])
  const from = Math.min(Math.max(view[0], full[0]), full[1] - span)
  return [from, from + span]
}

/**
 * The window scaled by `factor` (under 1 zooms in) with the time at `anchor` staying where it is
 * on screen: the middle for a button, the pointer or the fingers for a gesture.
 */
export function zoomWindow(
  view: TimeWindow,
  full: TimeWindow,
  factor: number,
  anchor = (view[0] + view[1]) / 2,
): TimeWindow {
  const was = view[1] - view[0]
  const most = full[1] - full[0]
  const span = Math.min(most, Math.max(Math.min(MIN_SPAN, most), was * factor))
  const k = was > 0 ? (anchor - view[0]) / was : 0.5
  return fitWindow([anchor - k * span, anchor + (1 - k) * span], full)
}

/** The window moved by `dt` ms, stopping at the ends of the full domain. */
export function panWindow(view: TimeWindow, full: TimeWindow, dt: number): TimeWindow {
  return fitWindow([view[0] + dt, view[1] + dt], full)
}

/** Whether the window shows less than the full domain. */
export function isZoomed(view: TimeWindow, full: TimeWindow): boolean {
  return view[0] > full[0] || view[1] < full[1]
}

/**
 * The points a window draws, oldest first as given: those inside it and the one just outside on
 * each side, which the line runs to. The value axis is scaled to these.
 */
export function pointsInView<P extends { t: number }>(points: P[], view: TimeWindow): P[] {
  const first = points.findIndex((p) => p.t >= view[0])
  if (first < 0) return points.slice(-1)
  let end = first
  while (end < points.length && points[end].t <= view[1]) end++
  return points.slice(Math.max(0, first - 1), end + 1)
}
