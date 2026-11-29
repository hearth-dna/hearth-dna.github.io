import Foundation

// A port of `frontend/src/charts/series.ts`: every numeric health-log reading, grouped into metrics
// (one measurement preset, one symptom's severity, or one custom title and unit), ready to draw
// over time. Pure; ChartSeriesTests mirrors series.test.ts.
//
// The phones do not carry the lab catalogue (docs/architecture/native-apps.md, "Not on the phones
// yet"), so a lab result is charted by its title and unit as printed, without unit conversion or
// its printed range, and a symptom by its severity only.

/// What a metric is, for its label: the screen resolves names through i18n.
enum MetricSource: Equatable {
    /// A measurement preset; `part` 0 or 1 for one half of a pair (blood pressure).
    case preset(String, part: Int?)
    case custom(String)
    /// A symptom's severity; `preset` is nil for a symptom typed in the person's own words.
    case symptom(preset: String?, title: String)
    /// Worked out from other readings: BMI from a weight and the height at that time.
    case bmi
}

/// The picker's groups, named by `charts.group.<raw>`.
enum MetricGroup: String, CaseIterable {
    case lab, measurement, symptom, other
}

struct ChartMetric: Equatable, Identifiable {
    let key: String
    let source: MetricSource
    let unit: String
    let group: MetricGroup
    let count: Int
    let personIds: [String]

    var id: String { key }
}

/// `t` is ms since the epoch, local time; noon when no time was recorded.
struct ChartPoint: Equatable {
    let t: Double
    let value: Double
    let entry: HealthEntry
}

struct PersonSeries: Equatable {
    let personId: String
    let points: [ChartPoint]
}

struct ChartPanel: Equatable, Identifiable {
    let key: String
    let source: MetricSource
    let unit: String
    let series: [PersonSeries]

    var id: String { key }
}

struct ChartReading: Equatable {
    let key: String
    let source: MetricSource
    let unit: String
    let group: MetricGroup
    let value: Double
    let entry: HealthEntry
    let t: Double
}

enum ChartSeries {
    static let day: Double = 86_400_000

    /// A child's height is only trusted this far from the weighing when it cannot be interpolated.
    private static let childHeightDays: Double = 90

    /// When an entry happened, in ms; nil when its date or time does not read as one.
    static func pointTime(_ date: String, _ time: String, calendar: Calendar = .current) -> Double? {
        guard let midnight = HealthLog.parseDate(date, calendar: calendar) else { return nil }
        var hour = 12
        var minute = 0
        if !time.isEmpty {
            let parts = time.split(separator: ":")
            guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]), h < 24, m < 60 else { return nil }
            hour = h
            minute = m
        }
        guard let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: midnight) else { return nil }
        return at.timeIntervalSince1970 * 1000
    }

    private static func presetFor(_ e: HealthEntry) -> HealthPreset? {
        let title = e.title.trimmingCharacters(in: .whitespaces).lowercased()
        return HealthPresets.measurements.first { $0.title.lowercased() == title && ($0.unit ?? "") == e.unit }
    }

    /// The symptom preset an entry names, by its title or a synonym (presets.ts `symptomPreset`).
    private static func symptomPreset(_ title: String) -> HealthPreset? {
        guard let p = HealthPresets.presetOf(kind: .symptom, title: title), HealthPresets.symptoms.contains(p) else { return nil }
        return p
    }

    private static func symptomKey(_ e: HealthEntry) -> String {
        "s:\(symptomPreset(e.title)?.id ?? e.title.trimmingCharacters(in: .whitespaces).lowercased()):severity"
    }

    /// Every chartable number in an entry: none, one, or two (a blood pressure pair).
    static func readings(_ e: HealthEntry, calendar: Calendar = .current) -> [ChartReading] {
        guard let t = pointTime(e.date, e.time, calendar: calendar) else { return [] }
        if e.kind == .symptom {
            guard let severity = e.severity else { return [] }
            let source = MetricSource.symptom(preset: symptomPreset(e.title)?.id, title: e.title.trimmingCharacters(in: .whitespaces))
            return [ChartReading(key: symptomKey(e), source: source, unit: "/10", group: .symptom, value: Double(severity), entry: e, t: t)]
        }
        guard let value = e.value, value.isFinite else { return [] }
        if e.kind == .measurement, let preset = presetFor(e) {
            let paired = preset.pair != nil
            func one(_ part: Int, _ v: Double) -> ChartReading {
                ChartReading(
                    key: paired ? "m:\(preset.id):\(part)" : "m:\(preset.id)",
                    source: .preset(preset.id, part: paired ? part : nil),
                    unit: e.unit, group: .measurement, value: v, entry: e, t: t
                )
            }
            if paired, let second = e.value2 { return [one(0, value), one(1, second)] }
            return [one(0, value)]
        }
        let title = e.title.trimmingCharacters(in: .whitespaces)
        let group: MetricGroup = e.kind == .measurement ? .measurement : e.kind == .lab ? .lab : .other
        return [ChartReading(key: "t:\(title.lowercased())|\(e.unit)", source: .custom(title), unit: e.unit, group: group, value: value, entry: e, t: t)]
    }

    /// The metrics a log entry's "Chart over time" opens: its own readings', and for a symptom its
    /// severity even when this one was not rated, so it still leads to the ones that were.
    static func entryMetricKeys(_ e: HealthEntry, calendar: Calendar = .current) -> [String] {
        let keys = readings(e, calendar: calendar).map(\.key)
        return e.kind == .symptom && keys.isEmpty ? [symptomKey(e)] : keys
    }

    /// BMI for every weighing that has a height to go with it: interpolated between the person's
    /// heights before and after, else the nearest height (within 90 days for a child; any for an
    /// adult or someone whose age is unknown, whose height does not change). kg and cm only.
    static func bmiReadings(_ entries: [HealthEntry], _ persons: [Person], calendar: Calendar = .current) -> [ChartReading] {
        var order: [String] = []
        var weights: [String: [ChartPoint]] = [:]
        var heights: [String: [ChartPoint]] = [:]
        for e in entries {
            guard e.kind == .measurement, let value = e.value, value > 0, let id = presetFor(e)?.id,
                  let t = pointTime(e.date, e.time, calendar: calendar)
            else { continue }
            let point = ChartPoint(t: t, value: value, entry: e)
            if id == "weight" && e.unit == "kg" {
                weights[e.personId, default: []].append(point)
            } else if id == "height" && e.unit == "cm" {
                heights[e.personId, default: []].append(point)
            } else {
                continue
            }
            if !order.contains(e.personId) { order.append(e.personId) }
        }
        var out: [ChartReading] = []
        for personId in order {
            let h = (heights[personId] ?? []).sorted { $0.t < $1.t }
            if h.isEmpty { continue }
            let person = persons.first { $0.id == personId }
            for wt in weights[personId] ?? [] {
                let age = person.flatMap { ChartRef.ageYears($0, wt.t, calendar: calendar) }
                let before = h.last { $0.t <= wt.t }
                let after = h.first { $0.t >= wt.t }
                var cm: Double?
                if let before, let after {
                    cm = after.t == before.t
                        ? before.value
                        : before.value + (after.value - before.value) * (wt.t - before.t) / (after.t - before.t)
                } else if let near = before ?? after {
                    if age == nil || (age ?? 0) >= 20 || abs(near.t - wt.t) <= childHeightDays * day { cm = near.value }
                }
                guard let cm, cm > 0 else { continue }
                let metres = cm / 100
                let bmi = (wt.value / (metres * metres) * 10).rounded() / 10
                out.append(ChartReading(key: "d:bmi", source: .bmi, unit: "kg/m²", group: .measurement, value: bmi, entry: wt.entry, t: wt.t))
            }
        }
        return out
    }

    /// Every reading the charts know: each entry's own, then the derived ones (BMI).
    private static func allReadings(_ entries: [HealthEntry], _ persons: [Person], _ calendar: Calendar) -> [ChartReading] {
        entries.flatMap { readings($0, calendar: calendar) } + bmiReadings(entries, persons, calendar: calendar)
    }

    /// Readings by metric key, keys in the order first seen.
    private static func grouped(_ readings: [ChartReading]) -> (keys: [String], by: [String: [ChartReading]]) {
        var keys: [String] = []
        var by: [String: [ChartReading]] = [:]
        for r in readings {
            if by[r.key] == nil { keys.append(r.key) }
            by[r.key, default: []].append(r)
        }
        return (keys, by)
    }

    /// The metrics that have readings, most-recorded first.
    static func availableMetrics(_ entries: [HealthEntry], _ persons: [Person] = [], calendar: Calendar = .current) -> [ChartMetric] {
        let (keys, by) = grouped(allReadings(entries, persons, calendar))
        let metrics: [ChartMetric] = keys.compactMap { key in
            guard let rs = by[key], let first = rs.first else { return nil }
            var people: [String] = []
            for r in rs where !people.contains(r.entry.personId) { people.append(r.entry.personId) }
            return ChartMetric(key: key, source: first.source, unit: first.unit, group: first.group, count: rs.count, personIds: people)
        }
        return metrics.sorted { a, b in a.count != b.count ? a.count > b.count : a.key < b.key }
    }

    /// The panels for the chosen metrics and people, in the order chosen, points oldest first.
    /// `from`/`to` are ms bounds (inclusive); nil is open-ended.
    static func buildPanels(
        _ entries: [HealthEntry], metrics: [String], people: [String], from: Double? = nil, to: Double? = nil,
        persons: [Person] = [], calendar: Calendar = .current
    ) -> [ChartPanel] {
        // BMI pairs a weighing with heights outside the range too, so derive before cutting.
        let mine = entries.filter { people.contains($0.personId) }
        let cut = allReadings(mine, persons, calendar).filter { r in
            (from == nil || r.t >= (from ?? 0)) && (to == nil || r.t <= (to ?? 0)) && metrics.contains(r.key)
        }
        let by = grouped(cut).by
        return metrics.compactMap { key in
            guard let rs = by[key], let first = rs.first else { return nil }
            let series: [PersonSeries] = people.compactMap { id in
                let points = rs.filter { $0.entry.personId == id }
                    .map { ChartPoint(t: $0.t, value: $0.value, entry: $0.entry) }
                    .sorted { $0.t < $1.t }
                return points.isEmpty ? nil : PersonSeries(personId: id, points: points)
            }
            return ChartPanel(key: key, source: first.source, unit: first.unit, series: series)
        }
    }

    /// A person's colour slot (1–8): their place among everyone, by creation order, so the colour
    /// never changes when others are hidden. Past eight, slots repeat and the names carry identity.
    static func colourSlot(_ persons: [Person], _ personId: String) -> Int {
        (max(0, persons.firstIndex { $0.id == personId } ?? 0) % 8) + 1
    }

    /// Round, readable axis ticks between lo and hi: 1, 2 or 5 × 10ⁿ steps, about `n` of them.
    static func niceTicks(_ lo: Double, _ hi: Double, _ n: Int = 4) -> [Double] {
        guard hi > lo else { return [lo] }
        let raw = (hi - lo) / Double(n)
        let mag = pow(10, floor(log10(raw)))
        var step = mag
        for m in [2.0, 5.0, 10.0] where abs(m * mag - raw) < abs(step - raw) { step = m * mag }
        var out: [Double] = []
        var v = (lo / step).rounded(.up) * step
        while v <= hi + step * 1e-9 {
            out.append(Double(String(format: "%.11e", v)) ?? v)
            v += step
        }
        return out
    }

    /// Date ticks at day or month boundaries, about `n` across the domain (TimeChart.tsx `dateTicks`).
    static func dateTicks(_ from: Double, _ to: Double, _ n: Int = 4, calendar: Calendar = .current) -> [Double] {
        let days = (to - from) / day
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: from / 1000))
        var out: [Double] = []
        let monthly = days > 62
        let step = max(1, Int((monthly ? days / 30.4 / Double(n) : days / Double(n)).rounded(.up)))
        var first: Date?
        if monthly {
            let month = calendar.date(from: calendar.dateComponents([.year, .month], from: start))
            first = month.flatMap { calendar.date(byAdding: .month, value: 1, to: $0) }
        } else {
            first = calendar.date(byAdding: .day, value: 1, to: start)
        }
        guard let first else { return [] }
        var i = 0
        while let d = calendar.date(byAdding: monthly ? .month : .day, value: i * step, to: first),
              d.timeIntervalSince1970 * 1000 <= to {
            out.append(d.timeIntervalSince1970 * 1000)
            i += 1
        }
        return out
    }

    /// The value axis for what a chart draws: the extent, padded so nothing sits on the frame.
    static func valueRange(_ values: [Double]) -> (lo: Double, hi: Double) {
        let lo = values.min() ?? 0
        let hi = values.max() ?? 0
        let pad = hi > lo ? (hi - lo) * 0.08 : (abs(hi) * 0.1 != 0 ? abs(hi) * 0.1 : 1)
        return (lo - pad, hi + pad)
    }
}
