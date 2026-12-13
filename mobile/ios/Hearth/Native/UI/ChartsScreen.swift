import SwiftUI

/// What Charts opens on: an entry's metrics for its person, or nothing for the last selection.
struct ChartsFocus {
    var person = ""
    var metrics: [String] = []
}

/// The time ranges, named by `charts.range.<raw>`.
enum ChartRange: String, CaseIterable, Codable {
    case threeMonths = "3m", year = "1y", fiveYears = "5y", all

    /// In ms; nil for everything.
    var span: Double? {
        switch self {
        case .threeMonths: return 92 * ChartSeries.day
        case .year: return 366 * ChartSeries.day
        case .fiveYears: return 5 * 366 * ChartSeries.day
        case .all: return nil
        }
    }
}

/// The last selection, a convenience kept on this phone: ids only, never values.
private struct ChartSelection: Codable {
    var people: [String]
    var metrics: [String]
    var range: ChartRange
    var refs: Bool

    private static let key = "hearth.charts"

    static func load() -> ChartSelection? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ChartSelection.self, from: $0) }
    }

    func store() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: ChartSelection.key) }
    }
}

/// A metric's name in the app's language (ChartsPage.tsx `metricLabel`).
func metricLabel(_ source: MetricSource) -> String {
    switch source {
    case .preset(let id, let part):
        let name = t("preset.\(id)")
        if let part, let pair = HealthPresets.find(id)?.pair, pair.indices.contains(part) {
            return "\(name) (\(t("preset.pair.\(pair[part])")))"
        }
        return name
    case .symptom(let preset, let title):
        return "\(preset.map { t("preset.\($0)") } ?? title): \(t("healthLog.severity"))"
    case .custom(let title):
        return title
    case .bmi:
        return t("charts.bmi")
    }
}

/// One person's line in a chart: who, and their fixed colour.
struct ChartLine: Identifiable {
    let personId: String
    let name: String
    let colour: Color

    var id: String { personId }
}

/// Four significant digits, in the app language's digits and separators: 71.52, 138.6.
private func chartNumber(_ v: Double) -> String {
    let rounded = Double(String(format: "%.3e", v)) ?? v
    return rounded.formatted(.number.precision(.fractionLength(0...6)).locale(Locale(identifier: Strings.shared.language)))
}

private func chartDate(_ ms: Double, _ style: Date.FormatStyle) -> String {
    Date(timeIntervalSince1970: ms / 1000).formatted(style.locale(Locale(identifier: Strings.shared.language)))
}

/// Charts (ChartsPage.tsx), over the Health tab: pick people, a time range and metrics, and see
/// each metric over time. One chart per metric, one line per person in that person's fixed colour,
/// every chart on the same time range, zoomed and moved together. Opened from an entry it starts on that entry's metrics for
/// its person, over all time, and leaves the remembered selection as it was.
struct ChartsScreen: View {
    let kb: Kb
    let persons: [Person]
    let entries: [HealthEntry]
    let focus: ChartsFocus
    /// Takes the health-log keys of the readings drawn to Ask.
    let onAsk: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var people: [String]?
    @State private var metrics: [String]?
    @State private var range: ChartRange
    @State private var refs: Bool
    @State private var picking = false
    /// The part of the time range every chart is zoomed to; nil shows all of it.
    @State private var zoom: ChartWindow?
    /// When the screen opened: the end of every fixed time range.
    @State private var now = Date().timeIntervalSince1970 * 1000

    private static let maxPeople = 8

    init(kb: Kb, persons: [Person], entries: [HealthEntry], focus: ChartsFocus, onAsk: @escaping ([String]) -> Void) {
        self.kb = kb
        self.persons = persons
        self.entries = entries
        self.focus = focus
        self.onAsk = onAsk
        let focused = !focus.metrics.isEmpty
        let saved = focused ? nil : ChartSelection.load()
        _people = State(initialValue: focused ? (focus.person.isEmpty ? nil : [focus.person]) : saved?.people)
        _metrics = State(initialValue: focused ? focus.metrics : saved?.metrics)
        _range = State(initialValue: saved?.range ?? .all)
        _refs = State(initialValue: saved?.refs ?? true)
    }

    /// Everything the screen shows, worked out once per render.
    private struct Model {
        var available: [ChartMetric] = []
        var withReadings: [Person] = []
        var chosenPeople: [String] = []
        var chosenMetrics: [String] = []
        var panels: [ChartPanel] = []
        /// The whole time range, and the part of it in view.
        var full = ChartWindow(from: 0, to: 0)
        var view = ChartWindow(from: 0, to: 0)
    }

    private func model() -> Model {
        var m = Model()
        m.available = ChartSeries.availableMetrics(entries, persons)
        m.withReadings = persons.filter { p in m.available.contains { $0.personIds.contains(p.id) } }
        // Defaults, and a remembered selection pruned of what no longer exists.
        let known = m.withReadings.map(\.id)
        m.chosenPeople = Array((people ?? known).filter { known.contains($0) }.prefix(ChartsScreen.maxPeople))
        let keys = m.available.map(\.key)
        m.chosenMetrics = (metrics ?? Array(keys.prefix(3))).filter { keys.contains($0) }
        let span = range.span
        m.panels = ChartSeries.buildPanels(
            entries, metrics: m.chosenMetrics, people: m.chosenPeople, from: span.map { now - $0 }, persons: persons
        )
        // One time axis for every chart: the range, or for "all" the extent of what is shown.
        let ts = m.panels.flatMap { $0.series.flatMap { $0.points.map(\.t) } }
        if let span {
            m.full = ChartWindow(from: now - span, to: now)
        } else {
            m.full = ChartWindow(from: (ts.min() ?? now) - ChartSeries.day, to: (ts.max() ?? now) + ChartSeries.day)
        }
        // A window from before the selection changed is brought back inside what is shown now.
        m.view = zoom.map { ChartZoom.fit($0, m.full) } ?? m.full
        return m
    }

    private func setView(_ next: ChartWindow, _ m: Model) {
        zoom = ChartZoom.isZoomed(next, m.full) ? next : nil
    }

    private func save(_ m: Model, people: [String]? = nil, metrics: [String]? = nil, range: ChartRange? = nil, refs: Bool? = nil) {
        let next = ChartSelection(
            people: people ?? m.chosenPeople, metrics: metrics ?? m.chosenMetrics, range: range ?? self.range,
            refs: refs ?? self.refs
        )
        self.people = next.people
        self.metrics = next.metrics
        if next.range != self.range { zoom = nil }
        self.range = next.range
        self.refs = next.refs
        if focus.metrics.isEmpty { next.store() }
    }

    private func line(_ id: String) -> ChartLine {
        ChartLine(
            personId: id,
            name: persons.first { $0.id == id }?.displayName ?? id,
            colour: seriesColor(ChartSeries.colourSlot(persons, id))
        )
    }

    var body: some View {
        let m = model()
        return NavigationStack {
            Group {
                if m.available.isEmpty {
                    Text(t("charts.empty"))
                        .foregroundStyle(.secondary)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            controls(m)
                            if m.panels.isEmpty {
                                Text(t("charts.nothingSelected"))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal)
                            }
                            ForEach(m.panels) { panel in
                                chart(panel, m).padding(.horizontal)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(t("charts.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.close")) { dismiss() }
                }
            }
            .sheet(isPresented: $picking) {
                MetricPickerSheet(available: m.available, chosen: m.chosenMetrics) { key in
                    // Worked out again: the sheet stays open across several taps.
                    let current = model()
                    let chosen = current.chosenMetrics
                    save(current, metrics: chosen.contains(key) ? chosen.filter { $0 != key } : chosen + [key])
                }
            }
        }
    }

    /// People, the time range, the metric picker and the reference switch.
    @ViewBuilder
    private func controls(_ m: Model) -> some View {
        if m.withReadings.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(m.withReadings) { person in
                        let on = m.chosenPeople.contains(person.id)
                        Chip(
                            label: person.displayName,
                            dot: seriesColor(ChartSeries.colourSlot(persons, person.id)),
                            selected: on
                        ) {
                            if on {
                                save(m, people: m.chosenPeople.filter { $0 != person.id })
                            } else if m.chosenPeople.count < ChartsScreen.maxPeople {
                                save(m, people: m.chosenPeople + [person.id])
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ChartRange.allCases, id: \.self) { r in
                    Chip(label: t("charts.range.\(r.rawValue)"), selected: range == r) { save(m, range: r) }
                }
                let zoomed = ChartZoom.isZoomed(m.view, m.full)
                Chip(label: "−", selected: false) { setView(ChartZoom.zoom(m.view, m.full, 2), m) }
                    .accessibilityLabel(t("charts.zoomOut"))
                    .disabled(!zoomed)
                Chip(label: "+", selected: false) { setView(ChartZoom.zoom(m.view, m.full, 0.5), m) }
                    .accessibilityLabel(t("charts.zoomIn"))
                    .disabled(m.panels.isEmpty || m.view.span <= ChartSeries.day)
                Chip(label: t("charts.zoomReset"), selected: false) { zoom = nil }
                    .disabled(!zoomed)
            }
            .padding(.horizontal)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(label: t("charts.metrics"), count: m.chosenMetrics.count, selected: false, trailingSymbol: "chevron.down") {
                    picking = true
                }
                Chip(label: t("charts.showReference"), selected: refs) { save(m, refs: !refs) }
            }
            .padding(.horizontal)
        }
        if !m.panels.isEmpty {
            Button {
                // The readings drawn right now, newest first, go to Ask as records of the context pack.
                let points = m.panels.flatMap { $0.series.flatMap(\.points) }
                    .filter { $0.t >= m.view.from && $0.t <= m.view.to }
                    .sorted { $0.t > $1.t }
                onAsk(AskBasket.merge([], points.map { AskKey.health($0.entry.personId, $0.entry.id) }))
            } label: {
                Label(t("charts.ask"), systemImage: "sparkles")
            }
            .buttonStyle(.bordered)
            .padding(.horizontal)
        }
    }

    /// One metric's chart, with the reference of the first child with growth curves, else of
    /// anyone with a range.
    private func chart(_ panel: ChartPanel, _ m: Model) -> TimeChartView {
        let shown = m.chosenPeople.filter { id in panel.series.contains { $0.personId == id } }.map(line)
        var best: (who: Person, reference: ChartReference?, missing: ReferenceMissing?, rank: Int)?
        if refs && ChartRef.hasReference(kb, panel.key) {
            for l in shown {
                guard let who = persons.first(where: { $0.id == l.personId }) else { continue }
                let r = ChartRef.referenceFor(kb, panel.key, who, m.view.from, m.view.to)
                let rank = r.reference?.growth == true ? 0 : r.reference != nil ? 1 : r.missing != nil ? 2 : 3
                if best == nil || rank < (best?.rank ?? 0) { best = (who, r.reference, r.missing, rank) }
            }
        }
        var note: String?
        if let best {
            let name = best.who.displayName
            if best.missing == .sex {
                // The birth date is set on the web's People page; the phones keep the year.
                note = t("charts.refMissing.sex", ["name": name])
            } else if let reference = best.reference {
                note = reference.growth
                    ? t("charts.refGrowth", ["name": name])
                    : t("charts.refRange", [
                        "name": name,
                        "label": reference.label.isEmpty ? "" : " (\(t("charts.ref.\(reference.label)")))",
                    ])
            }
        }
        let showPercentile = refs
        let kb = self.kb
        let persons = self.persons
        return TimeChartView(
            panel: panel,
            title: metricLabel(panel.source),
            lines: shown,
            from: m.view.from,
            to: m.view.to,
            full: m.full,
            onView: { setView($0, m) },
            reference: best?.reference,
            note: note,
            percentile: { personId, point in
                guard showPercentile, let who = persons.first(where: { $0.id == personId }) else { return nil }
                return ChartRef.percentileOf(kb, panel.key, who, point.t, point.value)
            }
        )
    }
}

/// Every metric that has readings, grouped as on the web, each ticked or not.
private struct MetricPickerSheet: View {
    let available: [ChartMetric]
    let chosen: [String]
    let onToggle: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    /// What is ticked now: the sheet's own copy, so a tap shows at once.
    @State private var ticked: Set<String>

    init(available: [ChartMetric], chosen: [String], onToggle: @escaping (String) -> Void) {
        self.available = available
        self.chosen = chosen
        self.onToggle = onToggle
        _ticked = State(initialValue: Set(chosen))
    }

    private func metrics(_ group: MetricGroup) -> [ChartMetric] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return available.filter { $0.group == group && (q.isEmpty || metricLabel($0.source).lowercased().contains(q)) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(MetricGroup.allCases, id: \.self) { group in
                    let list = metrics(group)
                    if !list.isEmpty {
                        Section(t("charts.group.\(group.rawValue)")) {
                            ForEach(list) { metric in row(metric) }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: Text(t("charts.search")))
            .navigationTitle(t("charts.metrics"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.close")) { dismiss() }
                }
            }
        }
    }

    private func row(_ metric: ChartMetric) -> some View {
        let on = ticked.contains(metric.key)
        return Button {
            if on { ticked.remove(metric.key) } else { ticked.insert(metric.key) }
            onToggle(metric.key)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(metric.unit.isEmpty ? metricLabel(metric.source) : "\(metricLabel(metric.source)) (\(metric.unit))")
                        .foregroundStyle(Color.primary)
                    Text(t("charts.readings", ["n": metric.count]))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One metric over time (TimeChart.tsx): a 2pt line and ringed markers per person, reference
/// curves or ranges shaded underneath, and under the chart the reading at the chosen time: the
/// latest in view until a tap on the chart picks another.
///
/// `from`–`to` is the part of `full` in view. Two fingers ask for another through `onView`:
/// spreading or pinching zooms around them, moving them together moves the window; a double tap
/// shows everything again.
struct TimeChartView: View {
    let panel: ChartPanel
    let title: String
    let lines: [ChartLine]
    let from: Double
    let to: Double
    let full: ChartWindow
    let onView: (ChartWindow) -> Void
    let reference: ChartReference?
    let note: String?
    /// A reading's growth percentile, for the readout.
    let percentile: (String, ChartPoint) -> Double?

    /// The reading time a tap picked; nil shows the latest.
    @State private var picked: Double?

    private static let height: CGFloat = 190
    private static let left: CGFloat = 44
    private static let right: CGFloat = 12
    private static let top: CGFloat = 10
    private static let bottom: CGFloat = 24

    /// What is drawn, worked out once per render.
    private struct Drawn {
        let series: [PersonSeries]
        let times: [Double]
        let at: Double
        let lo: Double
        let hi: Double
        let readout: [Readout]
    }

    private struct Readout: Identifiable {
        let id: String
        let colour: Color
        let text: String
    }

    private var dateStyle: Date.FormatStyle { Date.FormatStyle().day().month(.abbreviated).year() }

    /// As recorded; a pair (blood pressure) and BMI show the number this chart draws.
    private func printed(_ p: ChartPoint) -> String {
        let drawn = panel.unit.isEmpty ? chartNumber(p.value) : "\(chartNumber(p.value)) \(panel.unit)"
        if panel.source == .bmi || p.entry.value2 != nil { return drawn }
        let recorded = HealthLog.formatValue(p.entry)
        return recorded.isEmpty ? drawn : recorded
    }

    private func drawn() -> Drawn? {
        let series = panel.series.filter { s in lines.contains { $0.personId == s.personId } }
        let all = Array(Set(series.flatMap { $0.points.map(\.t) })).sorted()
        // What a tap can pick: the readings in view, or the nearest one when there is none.
        var times = all.filter { $0 >= from && $0 <= to }
        if times.isEmpty, let nearest = all.min(by: { abs($0 - (from + to) / 2) < abs($1 - (from + to) / 2) }) {
            times = [nearest]
        }
        guard let latest = times.last else { return nil }
        let at = picked.flatMap { times.contains($0) ? $0 : nil } ?? latest
        let view = ChartWindow(from: from, to: to)
        var values = series.flatMap { ChartZoom.pointsInView($0.points, view).map(\.value) }
        if let reference {
            let points = reference.bands.flatMap { $0.lower + $0.upper } + reference.lines.flatMap(\.points)
            values += points.filter { $0.t >= from && $0.t <= to }.map(\.v)
        }
        let range = ChartSeries.valueRange(values)
        let readout: [Readout] = series.compactMap { s in
            guard let line = lines.first(where: { $0.personId == s.personId }),
                  let p = s.points.min(by: { abs($0.t - at) < abs($1.t - at) })
            else { return nil }
            var text = series.count > 1 ? "\(line.name): \(printed(p))" : printed(p)
            if let pc = percentile(s.personId, p) { text += " · \(t("charts.percentile", ["n": Int(pc.rounded())]))" }
            if p.t != at { text += " (\(chartDate(p.t, dateStyle)))" }
            return Readout(id: s.personId, colour: line.colour, text: text)
        }
        return Drawn(series: series, times: times, at: at, lo: range.lo, hi: range.hi, readout: readout)
    }

    var body: some View {
        if let d = drawn() {
            card(d)
        }
    }

    private func card(_ d: Drawn) -> some View {
        let when = chartDate(d.at, dateStyle)
        let spoken = "\(title), \(when): \(d.readout.map(\.text).joined(separator: ", "))"
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).font(.headline)
                if !panel.unit.isEmpty {
                    Text(verbatim: "· \(panel.unit)").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if let note {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            Canvas { context, size in
                draw(d, &context, size)
            }
            .overlay(
                ChartTouches(
                    onTap: { x, width in pick(x, width: width, d) },
                    onDoubleTap: { onView(full) },
                    onPinch: { scale, before, after, width in pinch(scale, before, after, width: width) }
                )
            )
            .frame(height: TimeChartView.height)
            .accessibilityElement()
            .accessibilityLabel(spoken)
            Text(when).font(.caption).foregroundStyle(.secondary)
            ForEach(d.readout) { row in
                HStack(spacing: 6) {
                    Circle().fill(row.colour).frame(width: 10, height: 10)
                    Text(row.text).font(.subheadline).monospacedDigit()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    /// The reading time nearest to where the chart was tapped.
    private func pick(_ px: CGFloat, width: CGFloat, _ d: Drawn) {
        let w = width - TimeChartView.left - TimeChartView.right
        guard w > 0 else { return }
        let time = from + Double((px - TimeChartView.left) / w) * (to - from)
        picked = d.times.min { abs($0 - time) < abs($1 - time) }
    }

    /// Two fingers that spread by `scale` while their middle went from `before` to `after`: the
    /// time under them stays under them.
    private func pinch(_ scale: CGFloat, _ before: CGFloat, _ after: CGFloat, width: CGFloat) {
        let w = width - TimeChartView.left - TimeChartView.right
        guard w > 0, scale > 0 else { return }
        let view = ChartWindow(from: from, to: to)
        let under = from + Double((before - TimeChartView.left) / w) * view.span
        let spread = ChartZoom.zoom(view, full, Double(1 / scale), anchor: under)
        onView(ChartZoom.pan(spread, full, Double((before - after) / w) * spread.span))
    }

    private func draw(_ d: Drawn, _ context: inout GraphicsContext, _ size: CGSize) {
        let left = TimeChartView.left
        let top = TimeChartView.top
        let w = size.width - left - TimeChartView.right
        let h = size.height - top - TimeChartView.bottom
        guard w > 0, h > 0, d.hi > d.lo else { return }
        let muted = Color(uiColor: .secondaryLabel)
        let card = Color(uiColor: .secondarySystemGroupedBackground)
        func x(_ v: Double) -> CGFloat { left + (to > from ? CGFloat((v - from) / (to - from)) * w : w / 2) }
        func y(_ v: Double) -> CGFloat { top + h - CGFloat((v - d.lo) / (d.hi - d.lo)) * h }
        func path(_ points: [RefPoint]) -> Path {
            var p = Path()
            for (i, pt) in points.enumerated() {
                let c = CGPoint(x: x(pt.t), y: y(pt.v))
                if i == 0 { p.move(to: c) } else { p.addLine(to: c) }
            }
            return p
        }
        func label(_ text: String, size: CGFloat = 11) -> Text {
            Text(verbatim: text).font(.system(size: size)).foregroundColor(muted)
        }

        if let reference {
            var clipped = context
            clipped.clip(to: Path(CGRect(x: left, y: top, width: w, height: h)))
            for band in reference.bands {
                var area = path(band.upper + band.lower.reversed())
                area.closeSubpath()
                clipped.fill(area, with: .color(Color.accentColor.opacity(0.12)))
            }
            for line in reference.lines {
                clipped.stroke(path(line.points), with: .color(muted), style: StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
            }
            // Where curves run close together, keep only labels that do not overlap.
            var labels: [(text: String, at: RefPoint)] = []
            for band in reference.bands {
                if let names = band.labels, names.count == 2, let low = band.lower.last, let high = band.upper.last {
                    labels.append((names[0], low))
                    labels.append((names[1], high))
                }
            }
            for line in reference.lines {
                if let last = line.points.last { labels.append((t("charts.ref.\(line.label)"), last)) }
            }
            let placed = labels.filter { $0.at.v >= d.lo && $0.at.v <= d.hi }.sorted { y($0.at.v) < y($1.at.v) }
            for (i, l) in placed.enumerated() where !placed[..<i].contains(where: { abs(y($0.at.v) - y(l.at.v)) < 10 }) {
                context.draw(
                    label(l.text, size: 10),
                    at: CGPoint(x: min(x(l.at.t), left + w) - 3, y: y(l.at.v) - 2),
                    anchor: .bottomTrailing
                )
            }
        }
        for v in ChartSeries.niceTicks(d.lo, d.hi, 4) where v >= d.lo && v <= d.hi {
            var rule = Path()
            rule.move(to: CGPoint(x: left, y: y(v)))
            rule.addLine(to: CGPoint(x: left + w, y: y(v)))
            context.stroke(rule, with: .color(Color(uiColor: .separator)), lineWidth: 0.5)
            context.draw(label(chartNumber(v)), at: CGPoint(x: left - 6, y: y(v)), anchor: .trailing)
        }
        let long = to - from > 400 * ChartSeries.day
        let tickStyle = long
            ? Date.FormatStyle().month(.abbreviated).year(.twoDigits)
            : Date.FormatStyle().day().month(.abbreviated)
        for v in ChartSeries.dateTicks(from, to, 4) {
            context.draw(label(chartDate(v, tickStyle)), at: CGPoint(x: x(v), y: size.height), anchor: .bottom)
        }
        if let picked, d.times.contains(picked), picked >= from, picked <= to {
            var cross = Path()
            cross.move(to: CGPoint(x: x(picked), y: top))
            cross.addLine(to: CGPoint(x: x(picked), y: top + h))
            context.stroke(cross, with: .color(muted), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        var plot = context
        plot.clip(to: Path(CGRect(x: left, y: top, width: w, height: h)))
        for s in d.series {
            let colour = lines.first { $0.personId == s.personId }?.colour ?? muted
            let drawn = ChartZoom.pointsInView(s.points, ChartWindow(from: from, to: to))
            if drawn.count > 1 {
                plot.stroke(
                    path(drawn.map { RefPoint(t: $0.t, v: $0.value) }),
                    with: .color(colour),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                )
            }
            for p in drawn where p.t >= from && p.t <= to {
                let r: CGFloat = picked == p.t ? 5.5 : 4
                let c = CGPoint(x: x(p.t), y: y(p.value))
                func dot(_ radius: CGFloat) -> Path {
                    Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
                }
                context.fill(dot(r + 1), with: .color(card))
                context.fill(dot(r), with: .color(colour))
            }
        }
    }
}

/// The chart's touches, taken by UIKit so the page under it still scrolls with one finger: a tap
/// (x, width), a double tap, and two fingers (how far they spread since the last report, where
/// their middle was and is, width).
private struct ChartTouches: UIViewRepresentable {
    let onTap: (CGFloat, CGFloat) -> Void
    let onDoubleTap: () -> Void
    let onPinch: (CGFloat, CGFloat, CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let double = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped))
        double.numberOfTapsRequired = 2
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.require(toFail: double)
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinched(_:)))
        for recogniser in [double, tap, pinch] { view.addGestureRecognizer(recogniser) }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.touches = self
    }

    final class Coordinator: NSObject {
        var touches: ChartTouches
        /// Where the middle of the two fingers was at the last report.
        private var middle: CGFloat = 0

        init(_ touches: ChartTouches) {
            self.touches = touches
        }

        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view else { return }
            touches.onTap(tap.location(in: view).x, view.bounds.width)
        }

        @objc func doubleTapped() {
            touches.onDoubleTap()
        }

        @objc func pinched(_ pinch: UIPinchGestureRecognizer) {
            guard let view = pinch.view, pinch.numberOfTouches > 1 else { return }
            let x = pinch.location(in: view).x
            if pinch.state == .changed {
                touches.onPinch(pinch.scale, middle, x, view.bounds.width)
            }
            // Each report is measured from the one before.
            middle = x
            pinch.scale = 1
        }
    }
}
