import XCTest
@testable import Hearth

/// The presets are a hand-kept copy of frontend/src/health/presets.ts; this keeps them in step, and
/// checks the naming of saved entries (`presetOf`, `entryTitle`) like the Android PresetsTest.
final class PresetsTests: XCTestCase {
    private static let healthDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // HearthTests
        .deletingLastPathComponent() // ios
        .deletingLastPathComponent() // mobile
        .deletingLastPathComponent() // repository root
        .appendingPathComponent("frontend/src/health")

    private func webIds(_ call: String) throws -> [String] {
        let web = try String(contentsOf: PresetsTests.healthDir.appendingPathComponent("presets.ts"))
        let re = try NSRegularExpression(pattern: "\\b\(call)\\(\\s*'([a-z0-9-]+)'")
        let range = NSRange(web.startIndex..., in: web)
        return re.matches(in: web, range: range).map { String(web[Range($0.range(at: 1), in: web)!]) }
    }

    func testHasTheWebsMeasurementSymptomAndProcedurePresetsInTheWebsOrder() throws {
        XCTAssertEqual(HealthPresets.measurements.map(\.id), try webIds("m"))
        XCTAssertEqual(HealthPresets.symptoms.map(\.id), try webIds("s"))
        XCTAssertEqual(HealthPresets.procedures.map(\.id), try webIds("proc"))
        XCTAssertEqual(HealthPresets.illnesses.map(\.id), try webIds("ill"))
        XCTAssertEqual(HealthPresets.medications.map(\.id), try webIds("med"))
    }

    func testAnIllnessRefinesTheWiderOneItDoesOnTheWeb() throws {
        let web = try String(contentsOf: PresetsTests.healthDir.appendingPathComponent("presets.ts"))
        for p in HealthPresets.illnesses {
            let call = "ill('\(p.id)', '\(p.title)'" + (p.broader.map { ", '\($0)'" } ?? "") + ")"
            XCTAssertTrue(web.contains(call), call)
        }
    }

    func testHasTheWebsSymptomAndProcedureSynonyms() throws {
        let data = try Data(contentsOf: PresetsTests.healthDir.appendingPathComponent("synonyms.json"))
        let web = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String]])
        for p in HealthPresets.symptoms + HealthPresets.illnesses + HealthPresets.procedures + HealthPresets.medications + HealthPresets.events.filter({ $0.kind == .symptom }) {
            XCTAssertEqual(p.synonyms, web[p.id] ?? [], p.id)
        }
    }

    private func entry(_ kind: HealthKind, _ title: String) -> HealthEntry {
        HealthEntry(
            id: "x", personId: "p", date: "2026-09-14", time: "", kind: kind, title: title, body: "", source: "",
            bodyPart: "", severity: nil, tags: [], value: nil, value2: nil, unit: "", createdAt: ""
        )
    }

    private let translated = { (key: String) in "T(\(key))" }

    func testNamesAnEntryByItsPresetInTheUILanguageWhateverNameItWasSavedUnder() {
        XCTAssertEqual(HealthPresets.entryTitle(entry(.symptom, "Headache"), translated), "T(preset.headache)")
        XCTAssertEqual(HealthPresets.entryTitle(entry(.symptom, "  ГОЛОВНАЯ боль "), translated), "T(preset.headache)")
        XCTAssertEqual(HealthPresets.entryTitle(entry(.symptom, "Eye irritation"), translated), "T(preset.eye-irritation)")
        XCTAssertEqual(HealthPresets.entryTitle(entry(.measurement, "вес"), translated), "T(preset.weight)")
        XCTAssertEqual(HealthPresets.entryTitle(entry(.symptom, "Injury"), translated), "T(preset.injury)")
        // A medicine is its ingredient, whichever brand it was typed as.
        XCTAssertEqual(HealthPresets.entryTitle(entry(.medication, "Нурофен"), translated), "T(preset.ibuprofen)")
        XCTAssertEqual(HealthPresets.presetOf(kind: .medication, title: "Tylenol")?.title, "Paracetamol")
        // Another kind's preset does not claim the entry, and an unknown title stays as typed.
        XCTAssertEqual(HealthPresets.entryTitle(entry(.other, "Headache"), translated), "Headache")
        XCTAssertEqual(HealthPresets.entryTitle(entry(.symptom, "Knee clicks"), translated), "Knee clicks")
        XCTAssertNil(HealthPresets.presetOf(kind: .symptom, title: ""))
    }

    func testSearchesAndSortsByTheShownName() {
        var a = entry(.symptom, "Headache")
        a.id = "a"
        var b = entry(.symptom, "Fever")
        b.id = "b"
        let shown = { (e: HealthEntry) in e.id == "a" ? "Zzz" : "Aaa" }
        XCTAssertEqual(HealthLog.filter([a, b], HealthFilter(text: "zz"), title: shown).map(\.id), ["a"])
        XCTAssertEqual(HealthLog.filter([a, b], HealthFilter(text: "headache"), title: shown).map(\.id), ["a"])
        XCTAssertEqual(HealthLog.sort([a, b], .title, .asc, title: shown).map(\.id), ["b", "a"])
    }

    func testFindsAPresetByAnyOfItsNamesAndSaysWhichOneFoundIt() {
        let bar = HealthPresets.presetOrder([.symptom, .illness, .medication, .procedure], [])
        let shown = { (p: HealthPreset) in p.id == "cough" ? "Кашель" : p.title }
        XCTAssertEqual(HealthPresets.search(bar, "pana", shown).map(\.id), ["paracetamol"])
        XCTAssertEqual(HealthPresets.search(bar, "каш", shown).map(\.id), ["cough"])
        XCTAssertEqual(HealthPresets.search(bar, "flu", shown).first?.id, "flu")
        XCTAssertEqual(HealthPresets.search(bar, " ", shown), bar)
        XCTAssertEqual(HealthPresets.search(bar, "zzzz", shown), [])
        XCTAssertEqual(HealthPresets.named(bar, " Nurofen ", shown)?.id, "ibuprofen")
        XCTAssertEqual(HealthPresets.named(bar, "кашель", shown)?.id, "cough")
        XCTAssertNil(HealthPresets.named(bar, "Nurofen Plus", shown))
        XCTAssertNil(HealthPresets.named(bar, "", shown))
        let ibuprofen = HealthPresets.medications[1]
        XCTAssertEqual(HealthPresets.foundBy(ibuprofen, "nuro", shown), "nurofen")
        XCTAssertEqual(HealthPresets.foundBy(ibuprofen, "ibu", shown), "")
        XCTAssertEqual(HealthPresets.foundBy(ibuprofen, "", shown), "")
    }

    func testRatesSleepMoodStressAndEnergyFrom1To10WithTheEndsInWords() throws {
        let rated = HealthPresets.measurements.filter { $0.scale != nil }
        XCTAssertEqual(rated.map(\.id), ["mood", "stress", "sleep-quality", "energy"])
        XCTAssertTrue(rated.allSatisfy { $0.unit == "/10" })
        let scale = try XCTUnwrap(HealthPresets.find("sleep-quality")?.scale)
        let step = { (n: Int) in HealthPresets.scaleStep(scale, n, outOfTen: { "\($0)/10" }, self.translated) }
        XCTAssertEqual([step(1), step(7), step(10)], ["1/10 · T(scale.bad)", "7/10", "10/10 · T(scale.good)"])
        XCTAssertEqual(HealthPresets.entryTitle(entry(.measurement, "Качество сна"), translated), "T(preset.sleep-quality)")
    }

    func testOffersTheRatingsInTheQuickSymptomRowAndPicksARangeOfEntries() {
        let kinds: [HealthKind] = [.symptom, .illness, .medication, .procedure]
        let bar = HealthPresets.presetOrder(kinds, [], ratings: true)
        XCTAssertEqual(Array(bar.suffix(HealthPresets.ratings.count)), HealthPresets.ratings)
        XCTAssertEqual(bar.count, HealthPresets.presetOrder(kinds, []).count + HealthPresets.ratings.count)
        for p in HealthPresets.ratings {
            for n in [p.title] + p.synonyms { XCTAssertEqual(HealthPresets.named(bar, n) { $0.title }?.id, p.id, n) }
        }

        let shown = ["a", "b", "c", "d", "e"]
        XCTAssertEqual(HealthLog.pickRange(shown, [], last: nil, "c"), ["c"])
        XCTAssertEqual(HealthLog.pickRange(shown, ["c", "e"], last: nil, "c"), ["e"])
        XCTAssertEqual(HealthLog.pickRange(shown, ["z"], last: "z", "b"), ["b", "z"])
        XCTAssertEqual(HealthLog.pickRange(shown, ["b"], last: "b", "d"), ["b", "c", "d"])
        XCTAssertEqual(HealthLog.pickRange(shown, ["d"], last: "d", "a"), ["a", "b", "c", "d"])
        XCTAssertEqual(HealthLog.pickRange(shown, Set(shown), last: "b", "d"), ["a", "e"])
    }

    func testOrdersTheQuickSymptomListByWhatWasRecordedUnderAnyNameEventsLeftOut() {
        let kinds: [HealthKind] = [.symptom, .procedure]
        let all = (HealthPresets.symptoms + HealthPresets.procedures).map(\.id)
        XCTAssertEqual(HealthPresets.presetOrder(kinds, []).map(\.id), all)
        // Newest first; a Russian title counts as the preset it names.
        let order = HealthPresets.presetOrder(kinds, [
            entry(.procedure, "чистка зубов"), entry(.symptom, "кашель"), entry(.symptom, "Fever"), entry(.symptom, "Cough"),
        ]).map(\.id)
        XCTAssertEqual(Array(order.prefix(3)), ["teeth-cleaning", "cough", "fever"])
        XCTAssertEqual(order.sorted(), all.sorted())
        // Events, other kinds and unknown titles do not reorder it.
        let ignored = [
            entry(.symptom, "Injury"), entry(.symptom, "Fainting"), entry(.measurement, "Weight"),
            entry(.other, "Headache"), entry(.symptom, "Knee clicks"),
        ]
        XCTAssertEqual(HealthPresets.presetOrder(kinds, ignored).map(\.id), all)
    }
}
