import Foundation

/// A stretch of time, from and to in ms.
struct ChartWindow: Equatable {
    var from: Double
    var to: Double

    var span: Double { to - from }
}

/// Zooming and panning a chart's time axis (frontend/src/charts/zoom.ts): the window is a part of
/// the full time domain, never outside it and never shorter than a day. Pure.
enum ChartZoom {
    private static let minSpan = ChartSeries.day

    /// The window moved, and shortened if it must be, to lie inside the full domain.
    static func fit(_ view: ChartWindow, _ full: ChartWindow) -> ChartWindow {
        let span = min(view.span, full.span)
        let from = min(max(view.from, full.from), full.to - span)
        return ChartWindow(from: from, to: from + span)
    }

    /// The window scaled by `factor` (under 1 zooms in) with the time at `anchor` staying where it
    /// is on screen: the middle for a button (nil), the fingers for a pinch.
    static func zoom(_ view: ChartWindow, _ full: ChartWindow, _ factor: Double, anchor: Double? = nil) -> ChartWindow {
        let at = anchor ?? (view.from + view.to) / 2
        let span = min(full.span, max(min(minSpan, full.span), view.span * factor))
        let k = view.span > 0 ? (at - view.from) / view.span : 0.5
        return fit(ChartWindow(from: at - k * span, to: at + (1 - k) * span), full)
    }

    /// The window moved by `dt` ms, stopping at the ends of the full domain.
    static func pan(_ view: ChartWindow, _ full: ChartWindow, _ dt: Double) -> ChartWindow {
        fit(ChartWindow(from: view.from + dt, to: view.to + dt), full)
    }

    /// Whether the window shows less than the full domain.
    static func isZoomed(_ view: ChartWindow, _ full: ChartWindow) -> Bool {
        view.from > full.from || view.to < full.to
    }

    /// The points a window draws, oldest first as given: those inside it and the one just outside
    /// on each side, which the line runs to. The value axis is scaled to these.
    static func pointsInView(_ points: [ChartPoint], _ view: ChartWindow) -> [ChartPoint] {
        guard let first = points.firstIndex(where: { $0.t >= view.from }) else { return Array(points.suffix(1)) }
        var end = first
        while end < points.count, points[end].t <= view.to { end += 1 }
        return Array(points[max(0, first - 1)..<min(points.count, end + 1)])
    }
}
