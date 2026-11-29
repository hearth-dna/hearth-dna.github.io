import Foundation

// A port of `frontend/src/charts/reference.ts`: reference values in a chart's own coordinates
// (time, value) for one person: the WHO growth curves for a child's weight, height, BMI and head
// circumference, and the curated normal ranges for adult BMI and vital signs
// (kb/reviewed/ranges.json). Pure; ChartReferenceTests mirrors reference.test.ts.

/// A point of a reference curve: ms since the epoch and the value there.
struct RefPoint: Equatable {
    let t: Double
    let v: Double
}

/// A shaded area; `labels` name its lower and upper edge ("P3", "P97").
struct RefBand: Equatable {
    let lower: [RefPoint]
    let upper: [RefPoint]
    var labels: [String]?
}

/// A dashed line: the median ("P50") or a threshold ("overweight"), named by `charts.ref.<label>`.
struct RefLine: Equatable {
    let label: String
    let points: [RefPoint]
}

struct ChartReference: Equatable {
    /// WHO growth curves rather than a flat range.
    let growth: Bool
    /// The range's own label ("fasting"), or "".
    let label: String
    /// The first drawn lightest: P3–P97 then P15–P85, or one normal range.
    let bands: [RefBand]
    let lines: [RefLine]
}

/// Why a metric with a reference has none drawn for this person.
enum ReferenceMissing: Equatable {
    case birthDate, sex
}

enum ChartRef {
    private static let month = 30.4375 * ChartSeries.day
    private static let year = 365.25 * ChartSeries.day

    /// Which WHO indicator a chart metric is compared with.
    private static let growthIndicator = [
        "m:weight": "wfa", "m:height": "lhfa", "d:bmi": "bfa", "m:head-circumference": "hcfa",
    ]

    /// The percentiles drawn, as normal quantiles: P3, P15, P50, P85, P97.
    private static let curves = [-1.880794, -1.036433, 0, 1.036433, 1.880794]

    private static func birth(_ p: Person, _ calendar: Calendar) -> Double? {
        HealthLog.parseDate(p.birthDate, calendar: calendar).map { $0.timeIntervalSince1970 * 1000 }
    }

    private static func midYear(_ p: Person, _ calendar: Calendar) -> Double? {
        guard let y = p.birthYear, y != 0 else { return nil }
        return calendar.date(from: DateComponents(year: y, month: 7, day: 1)).map { $0.timeIntervalSince1970 * 1000 }
    }

    /// Age in years at `t`: exact from the birth date, else from the year (mid-year), else nil.
    static func ageYears(_ p: Person, _ t: Double, calendar: Calendar = .current) -> Double? {
        (birth(p, calendar) ?? midYear(p, calendar)).map { (t - $0) / year }
    }

    /// L, M, S at a fractional month, interpolated between the monthly rows; nil outside them.
    private static func lmsAt(_ rows: [Lms], _ at: Double) -> Lms? {
        guard rows.count >= 2, at >= 0, at <= Double(rows.count - 1) else { return nil }
        let i = min(rows.count - 2, Int(at.rounded(.down)))
        let f = at - Double(i)
        let a = rows[i]
        let b = rows[i + 1]
        return Lms(l: a.l + (b.l - a.l) * f, m: a.m + (b.m - a.m) * f, s: a.s + (b.s - a.s) * f)
    }

    /// The value at normal quantile z (LMS method).
    static func lmsValue(_ x: Lms, _ z: Double) -> Double {
        x.l == 0 ? x.m * exp(x.s * z) : x.m * pow(1 + x.l * x.s * z, 1 / x.l)
    }

    /// The normal quantile of a value.
    static func lmsZ(_ x: Lms, _ value: Double) -> Double {
        x.l == 0 ? log(value / x.m) / x.s : (pow(value / x.m, x.l) - 1) / (x.l * x.s)
    }

    /// Standard normal CDF (Abramowitz–Stegun 7.1.26 erf, |error| < 1.5e-7).
    private static func phi(_ z: Double) -> Double {
        let x = abs(z) / 2.0.squareRoot()
        let t = 1 / (1 + 0.3275911 * x)
        let poly = ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t
        let erf = 1 - poly * exp(-x * x)
        return z >= 0 ? (1 + erf) / 2 : (1 - erf) / 2
    }

    private static func rows(_ kb: Kb, _ indicator: String, _ p: Person) -> [Lms]? {
        switch p.sex {
        case "male": return kb.growth[indicator]?.boys
        case "female": return kb.growth[indicator]?.girls
        default: return nil
        }
    }

    /// The WHO percentile (0–100) of a child's reading, or nil when there is no curve for it.
    static func percentileOf(_ kb: Kb, _ metric: String, _ p: Person, _ t: Double, _ value: Double, calendar: Calendar = .current) -> Double? {
        guard let indicator = growthIndicator[metric], let rows = rows(kb, indicator, p),
              let b = birth(p, calendar), value > 0, let lms = lmsAt(rows, (t - b) / month)
        else { return nil }
        return phi(lmsZ(lms, value)) * 100
    }

    /// Time samples across [from, to]: about one per month, never fewer than two.
    private static func samples(_ from: Double, _ to: Double) -> [Double] {
        let n = max(2, min(240, Int(((to - from) / month).rounded(.up)) + 1))
        return (0..<n).map { from + (to - from) * Double($0) / Double(n - 1) }
    }

    private static func growth(_ kb: Kb, _ indicator: String, _ p: Person, _ t0: Double, _ t1: Double, _ calendar: Calendar) -> ChartReference? {
        guard let b = birth(p, calendar), let rows = rows(kb, indicator, p), rows.count >= 2 else { return nil }
        let last = Double(rows.count - 1)
        let from = max(t0, b)
        let to = min(t1, b + last * month)
        guard to > from else { return nil }
        let ts = samples(from, to)
        // The last sample can land a rounding error past the last row.
        func curve(_ z: Double) -> [RefPoint] {
            ts.compactMap { t in lmsAt(rows, min((t - b) / month, last)).map { RefPoint(t: t, v: lmsValue($0, z)) } }
        }
        let c = curves.map(curve)
        return ChartReference(
            growth: true,
            label: "WHO",
            bands: [RefBand(lower: c[0], upper: c[4], labels: ["P3", "P97"]), RefBand(lower: c[1], upper: c[3], labels: ["P15", "P85"])],
            lines: [RefLine(label: "P50", points: c[2])]
        )
    }

    /// The ranges that apply to this person across the domain, cut where an age band starts or
    /// ends. Without any age, only adult ranges (no upper age) are drawn.
    private static func ranges(_ kb: Kb, _ metric: String, _ p: Person, _ t0: Double, _ t1: Double, _ calendar: Calendar) -> ChartReference? {
        let born = birth(p, calendar) ?? midYear(p, calendar)
        var bands: [RefBand] = []
        var lines: [RefLine] = []
        var label = ""
        for r in kb.ranges where r.metric == metric {
            var from = t0
            var to = t1
            if let born {
                if let least = r.ageMin { from = max(from, born + least * year) }
                if let most = r.ageMax { to = min(to, born + most * year) }
            } else if r.ageMax != nil {
                continue
            }
            guard to > from else { continue }
            func flat(_ v: Double) -> [RefPoint] { [RefPoint(t: from, v: v), RefPoint(t: to, v: v)] }
            bands.append(RefBand(lower: flat(r.low), upper: flat(r.high)))
            for l in r.lines { lines.append(RefLine(label: l.label, points: flat(l.value))) }
            if label.isEmpty { label = r.label }
        }
        return bands.isEmpty ? nil : ChartReference(growth: false, label: label, bands: bands, lines: lines)
    }

    /// Whether a metric has any reference at all.
    static func hasReference(_ kb: Kb, _ metric: String) -> Bool {
        growthIndicator[metric] != nil || kb.ranges.contains { $0.metric == metric }
    }

    /// The reference for one metric and person over the chart's time domain: the WHO curves while
    /// the person is a child, the adult or age-banded range otherwise (BMI switches at 19).
    /// `missing` says what the person needs before growth curves can be drawn.
    static func referenceFor(
        _ kb: Kb, _ metric: String, _ p: Person, _ t0: Double, _ t1: Double, calendar: Calendar = .current
    ) -> (reference: ChartReference?, missing: ReferenceMissing?) {
        guard let indicator = growthIndicator[metric] else { return (ranges(kb, metric, p, t0, t1, calendar), nil) }
        // A grown-up's weight or height has no curve; their BMI has the adult categories. With no
        // age at all, a metric that has an adult range gets it; one that has only curves asks for
        // the date.
        let child: Bool
        if let age = ageYears(p, t0, calendar: calendar) {
            child = age < 19
        } else {
            child = !kb.ranges.contains { $0.metric == metric }
        }
        if !child { return (ranges(kb, metric, p, t0, t1, calendar), nil) }
        if birth(p, calendar) == nil { return (nil, .birthDate) }
        if p.sex != "male" && p.sex != "female" { return (nil, .sex) }
        let r = ranges(kb, metric, p, t0, t1, calendar)
        guard let g = growth(kb, indicator, p, t0, t1, calendar) else { return (r, nil) }
        guard let r else { return (g, nil) }
        return (ChartReference(growth: true, label: g.label, bands: g.bands + r.bands, lines: g.lines + r.lines), nil)
    }
}
