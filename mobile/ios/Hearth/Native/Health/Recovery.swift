import Foundation

/// A symptom or illness still going on.
struct Ongoing: Identifiable, Equatable {
    /// Its latest entry; a recovery takes its person and title.
    let last: HealthEntry
    /// YYYY-MM-DD it began.
    let since: String
    /// An illness's symptoms: the ongoing ones that began during it. [] for a symptom.
    var symptoms: [Ongoing] = []

    var id: String { last.id }
}

/// A port of `frontend/src/health/recovery.ts`: what a person is going through and when it ended,
/// read off the log. A symptom or an illness runs from its first entry, an illness under whatever
/// name it has by now, and the symptoms that began during it are its symptoms. A `recovery` entry is
/// the day one of them was over, titled with what it ends; the recovery from an illness ends its
/// symptoms with it. Nothing links these entries but the person, the names and the dates. Pure.
enum Recovery {
    /// With no new entry for this many days it is no longer offered as ongoing, and starts anew.
    static let ongoingDays = 30

    /// Presets that are one moment, not something that lasts: there is nothing to recover from.
    private static let moments: Set<String> = ["stool", "tooth-came-out"]

    private struct Run {
        let since: String
        var last: HealthEntry
    }

    private struct Course {
        var symptoms: [String: Run] = [:]
        var illnesses: [Run] = []
    }

    /// Whether the run had gone quiet by `date`: a later entry of it is a new run.
    private static func quiet(_ r: Run, _ date: String) -> Bool {
        r.last.date < HealthLog.daysBefore(date, ongoingDays)
    }

    private static func before(_ a: HealthEntry, _ b: HealthEntry) -> Bool {
        (HealthLog.when(a), a.createdAt, a.id) < (HealthLog.when(b), b.createdAt, b.id)
    }

    /// Whole days from one YYYY-MM-DD to a later one, on a calendar without clock changes.
    private static func days(_ from: String, _ to: String) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        guard let a = HealthLog.parseDate(from, calendar: utc), let b = HealthLog.parseDate(to, calendar: utc) else { return 0 }
        return Int((b.timeIntervalSince(a) / 86_400).rounded())
    }

    /// The log walked oldest first, person by person: what is still open as of `today` (illnesses
    /// with their symptoms, and the symptoms of no illness; latest first), and by recovery id how
    /// many days what it ended had lasted, absent when it ended nothing on record.
    static func courses(_ entries: [HealthEntry], today: String) -> (ongoing: [Ongoing], lasted: [String: Int]) {
        var people: [String: Course] = [:]
        var lasted: [String: Int] = [:]
        for e in entries.sorted(by: before) {
            var p = people[e.personId] ?? Course()
            defer { people[e.personId] = p }
            let key = HealthPresets.symptomKey(e.title)
            switch e.kind {
            case .symptom:
                if moments.contains(key) { continue }
                if let run = p.symptoms[key], !quiet(run, e.date) {
                    p.symptoms[key]?.last = e
                } else {
                    p.symptoms[key] = Run(since: e.date, last: e)
                }
            case .illness:
                if let i = p.illnesses.lastIndex(where: { !quiet($0, e.date) && HealthPresets.sameIllness(e.title, $0.last.title) }) {
                    p.illnesses[i].last = e
                } else {
                    p.illnesses.append(Run(since: e.date, last: e))
                }
            case .recovery:
                if let run = p.symptoms.removeValue(forKey: key) {
                    lasted[e.id] = days(run.since, e.date)
                    continue
                }
                // A wider or narrower name ends the illness too ("Flu" for "Cold or flu"), but only a
                // known one: any other text ("Cough") would pass for a narrower name of "Feeling unwell".
                let known = HealthPresets.presetOf(kind: .illness, title: e.title) != nil
                let name = HealthPresets.illnessNames(e.title)[0]
                guard let i = p.illnesses.lastIndex(where: {
                    HealthPresets.illnessNames($0.last.title).contains(name)
                        || (known && HealthPresets.sameIllness(e.title, $0.last.title))
                }) else { continue }
                let run = p.illnesses.remove(at: i)
                lasted[e.id] = days(run.since, e.date)
                p.symptoms = p.symptoms.filter { $0.value.since < run.since }
            default:
                continue
            }
        }
        let latestFirst = { (a: Ongoing, b: Ongoing) in before(b.last, a.last) }
        var ongoing: [Ongoing] = []
        for p in people.values {
            var illnesses = p.illnesses.filter { !quiet($0, today) }.map { Ongoing(last: $0.last, since: $0.since) }
            for s in p.symptoms.values where !quiet(s, today) {
                let item = Ongoing(last: s.last, since: s.since)
                // The illness it began during; the one that started last when two overlap.
                let during = illnesses.indices.filter { s.since >= illnesses[$0].since }
                if let i = during.max(by: { illnesses[$0].since < illnesses[$1].since }) {
                    illnesses[i].symptoms.append(item)
                } else {
                    ongoing.append(item)
                }
            }
            for i in illnesses.indices { illnesses[i].symptoms.sort(by: latestFirst) }
            ongoing += illnesses
        }
        return (ongoing.sorted(by: latestFirst), lasted)
    }
}
