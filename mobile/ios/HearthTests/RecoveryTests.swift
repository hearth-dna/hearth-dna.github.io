import XCTest
@testable import Hearth

/// A port of `frontend/src/health/recovery.test.ts`: the same logs, the same answers.
final class RecoveryTests: XCTestCase {
    private var n = 0

    private func entry(_ date: String, _ kind: HealthKind, _ title: String, _ personId: String = "p1") -> HealthEntry {
        n += 1
        return HealthEntry(
            id: "e\(n)", personId: personId, date: date, time: "", kind: kind, title: title, body: "", source: "",
            bodyPart: "", severity: nil, tags: [], value: nil, value2: nil, unit: "",
            createdAt: "\(date)T00:00:\(n < 10 ? "0" : "")\(n)Z"
        )
    }

    private func ongoing(_ log: [HealthEntry]) -> [Ongoing] { Recovery.courses(log, today: "2026-12-11").ongoing }
    private func lasted(_ e: HealthEntry, _ log: [HealthEntry]) -> Int? { Recovery.courses(log, today: "2026-12-11").lasted[e.id] }

    func testListsRecentSymptomsWithTheDayEachRunBeganLatestFirst() {
        let log = [
            entry("2026-12-01", .symptom, "Cough"), entry("2026-12-04", .symptom, "cough"),
            entry("2026-12-06", .symptom, "Headache"), entry("2026-12-05", .measurement, "Cough"),
        ]
        XCTAssertEqual(ongoing(log).map { [$0.last.title, $0.since] }, [["Headache", "2026-12-06"], ["cough", "2026-12-01"]])
    }

    func testDropsASymptomOnceItHasARecoveryUntilItComesBack() {
        let log = [entry("2026-12-01", .symptom, "Cough"), entry("2026-12-05", .recovery, "кашель")]
        XCTAssertEqual(ongoing(log), [])
        XCTAssertEqual(ongoing(log + [entry("2026-12-09", .symptom, "Cough")]).map(\.since), ["2026-12-09"])
    }

    func testForgetsASymptomAfterAMonthAndStartsANewRunAfterSuchAGap() {
        XCTAssertEqual(ongoing([entry("2026-11-01", .symptom, "Cough")]), [])
        let log = [entry("2026-09-01", .symptom, "Cough"), entry("2026-12-10", .symptom, "Cough")]
        XCTAssertEqual(ongoing(log).map(\.since), ["2026-12-10"])
    }

    func testKeepsPeopleApartAndSkipsWhatIsAMoment() {
        let log = [
            entry("2026-12-01", .symptom, "Cough", "p1"), entry("2026-12-02", .symptom, "Cough", "p2"),
            entry("2026-12-03", .recovery, "Cough", "p1"), entry("2026-12-04", .symptom, "Stool", "p2"),
        ]
        XCTAssertEqual(ongoing(log).map(\.last.personId), ["p2"])
    }

    private lazy var ill = [
        entry("2026-11-20", .symptom, "Back pain"), entry("2026-12-01", .illness, "Feeling unwell"),
        entry("2026-12-01", .symptom, "Headache"), entry("2026-12-03", .illness, "грипп"),
        entry("2026-12-04", .symptom, "Nausea"),
    ]

    func testIsOneIllnessUnderTheNameItHasByNowWithItsSymptoms() {
        let list = ongoing(ill)
        XCTAssertEqual(list.map(\.last.title), ["грипп", "Back pain"])
        XCTAssertEqual(list.map(\.since), ["2026-12-01", "2026-11-20"])
        XCTAssertEqual(list.map { $0.symptoms.map(\.last.title) }, [["Nausea", "Headache"], []])
        let two = ill + [entry("2026-12-05", .illness, "Urinary tract infection")]
        XCTAssertEqual(ongoing(two).map(\.last.title), ["Urinary tract infection", "грипп", "Back pain"])
    }

    func testAnIllnessEndsWithItsSymptomsUnderAnyOfItsNames() {
        for name in ["Flu", "Cold or flu", "Feeling unwell", "influenza"] {
            let log = ill
            let well = entry("2026-12-08", .recovery, name)
            XCTAssertEqual(ongoing(log + [well]).map(\.last.title), ["Back pain"], name)
            XCTAssertEqual(lasted(well, log + [well]), 7, name)
        }
    }

    func testAnIllnessIsNotEndedByTheRecoveryFromSomethingElse() {
        let log = ill
        let cough = entry("2026-12-08", .recovery, "Cough")
        let other = entry("2026-12-08", .recovery, "Food poisoning")
        let one = entry("2026-12-08", .recovery, "Headache")
        XCTAssertEqual(ongoing(log + [cough, other]).map(\.last.title), ["грипп", "Back pain"])
        XCTAssertNil(lasted(cough, log + [cough]))
        XCTAssertEqual(ongoing(log + [one])[0].symptoms.map(\.last.title), ["Nausea"])
    }

    func testGoesByANameOfThePersonsOwnToo() {
        let mine = [entry("2026-12-01", .illness, "Feeling unwell"), entry("2026-12-02", .illness, "Mono"), entry("2026-12-09", .recovery, "mono")]
        XCTAssertEqual(ongoing(mine), [])
        XCTAssertEqual(lasted(mine[2], mine), 8)
    }

    func testCountsTheDaysFromTheStartOfTheRunTheRecoveryEnds() {
        let gone = entry("2026-11-03", .recovery, "Cough")
        let well = entry("2026-12-07", .recovery, "Cough")
        let log = [
            entry("2026-11-01", .symptom, "Cough"), gone, entry("2026-12-01", .symptom, "Cough"),
            entry("2026-12-04", .symptom, "Cough"), well,
        ]
        XCTAssertEqual(lasted(gone, log), 2)
        XCTAssertEqual(lasted(well, log), 6)
    }

    func testIsUnknownWithoutSomethingToEnd() {
        let alone = entry("2026-12-07", .recovery, "Flu"), twice = entry("2026-12-08", .recovery, "Flu")
        XCTAssertNil(lasted(alone, [alone, twice]))
        XCTAssertNil(lasted(twice, [alone, twice]))
    }
}
