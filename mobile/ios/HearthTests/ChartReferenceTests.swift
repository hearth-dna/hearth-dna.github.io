import XCTest
@testable import Hearth

/// Mirrors frontend/src/charts/reference.test.ts (through the Android ReferenceTest), against the
/// real kb.json, read from the repository through `#filePath` like KbTests.
final class ChartReferenceTests: XCTestCase {
    private let kbFile = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // HearthTests
        .deletingLastPathComponent() // ios
        .deletingLastPathComponent() // mobile
        .deletingLastPathComponent() // repository root
        .appendingPathComponent("frontend/public/kb.json")

    private func loadKb() throws -> Kb {
        try Kb.parse(Data(contentsOf: kbFile))
    }

    private func at(_ date: String, _ time: String = "12:00") throws -> Double {
        try XCTUnwrap(ChartSeries.pointTime(date, time))
    }

    private func person(birthDate: String = "2020-01-01", birthYear: Int? = 2020, sex: String = "male") -> Person {
        Person(id: "kid", label: "kid", displayName: "Kid", sex: sex, birthYear: birthYear, notes: "", createdAt: "", birthDate: birthDate)
    }

    func testGivesThePublishedPercentiles() throws {
        let kb = try loadKb()
        // WHO weight-for-age, boys, 12 months: P3 7.8, P50 9.6, P97 11.8 kg.
        let w = try XCTUnwrap(kb.growth["wfa"]).boys[12]
        XCTAssertEqual(ChartRef.lmsValue(w, -1.880794), 7.8, accuracy: 0.05)
        XCTAssertEqual(ChartRef.lmsValue(w, 0), 9.6, accuracy: 0.05)
        XCTAssertEqual(ChartRef.lmsValue(w, 1.880794), 11.8, accuracy: 0.05)
        // WHO height-for-age, girls, 10 years: P50 138.6 cm.
        let girls = try XCTUnwrap(kb.growth["lhfa"]).girls
        XCTAssertEqual(ChartRef.lmsValue(girls[120], 0), 138.6, accuracy: 0.05)
    }

    func testPlacesAChildsReadingOnItsPercentile() throws {
        let kb = try loadKb()
        let t = try at("2021-01-01", "00:00")
        let median = try XCTUnwrap(kb.growth["wfa"]).boys[12].m
        let onMedian = try XCTUnwrap(ChartRef.percentileOf(kb, "m:weight", person(), t, median))
        XCTAssertEqual(onMedian, 50, accuracy: 0.5)
        let heavy = try XCTUnwrap(ChartRef.percentileOf(kb, "m:weight", person(), t, 12))
        XCTAssertGreaterThan(heavy, 97)
        XCTAssertNil(ChartRef.percentileOf(kb, "m:heart-rate", person(), t, 100))
        XCTAssertNil(ChartRef.percentileOf(kb, "m:weight", person(birthDate: ""), t, 9))
    }

    func testDrawsTheBandsAndTheMedianForAChild() throws {
        let kb = try loadKb()
        let t0 = try at("2021-01-01")
        let t1 = try at("2023-01-01")
        let r = ChartRef.referenceFor(kb, "m:height", person(), t0, t1)
        XCTAssertNil(r.missing)
        let reference = try XCTUnwrap(r.reference)
        XCTAssertTrue(reference.growth)
        XCTAssertEqual(reference.bands.map(\.labels), [["P3", "P97"], ["P15", "P85"]])
        XCTAssertEqual(reference.lines.map(\.label), ["P50"])
        // A domain that runs past the last WHO month still ends on the last row.
        let from = try at("2029-01-01")
        let to = try at("2031-01-01")
        let late = try XCTUnwrap(ChartRef.referenceFor(kb, "m:weight", person(), from, to).reference)
        XCTAssertFalse(late.lines[0].points.isEmpty)
        XCTAssertTrue(late.lines[0].points.allSatisfy { $0.v.isFinite })
    }

    func testSaysWhatIsMissingBeforeAChildsCurvesCanBeDrawn() throws {
        let kb = try loadKb()
        let t0 = try at("2021-01-01")
        let t1 = try at("2023-01-01")
        XCTAssertEqual(ChartRef.referenceFor(kb, "m:weight", person(birthDate: ""), t0, t1).missing, .birthDate)
        XCTAssertEqual(ChartRef.referenceFor(kb, "m:weight", person(sex: "unknown"), t0, t1).missing, .sex)
        // Nothing known about the age: weight has only curves, so ask; BMI falls back to adults.
        let nobody = person(birthDate: "", birthYear: nil)
        XCTAssertEqual(ChartRef.referenceFor(kb, "m:weight", nobody, t0, t1).missing, .birthDate)
        XCTAssertEqual(
            ChartRef.referenceFor(kb, "d:bmi", nobody, t0, t1).reference?.lines.map(\.label),
            ["underweight", "overweight", "obese"]
        )
    }

    func testGivesAdultsTheirRangesAndNoGrowthCurve() throws {
        let kb = try loadKb()
        let t0 = try at("2021-01-01")
        let t1 = try at("2023-01-01")
        let adult = person(birthDate: "1980-05-01", birthYear: 1980)
        XCTAssertNil(ChartRef.referenceFor(kb, "m:weight", adult, t0, t1).reference)
        let bp = try XCTUnwrap(ChartRef.referenceFor(kb, "m:blood-pressure:0", adult, t0, t1).reference)
        XCTAssertEqual(bp.bands[0].lower[0].v, 90)
        XCTAssertEqual(bp.bands[0].upper[0].v, 120)
        // The phones often know the year only: the adult range still applies.
        let yearOnly = person(birthDate: "", birthYear: 1980)
        XCTAssertEqual(ChartRef.referenceFor(kb, "m:blood-pressure:0", yearOnly, t0, t1).reference?.bands[0].upper[0].v, 120)
    }

    func testCutsAgeBandedRangesWhereABirthdayMovesTheBand() throws {
        let kb = try loadKb()
        // Pulse: 60–140 until 10 years, 60–100 after; the domain spans the 10th birthday.
        let t0 = try at("2029-06-01")
        let t1 = try at("2030-06-01")
        let birthday = try at("2030-01-01", "00:00")
        let r = try XCTUnwrap(ChartRef.referenceFor(kb, "m:heart-rate", person(), t0, t1).reference)
        XCTAssertEqual(r.bands.map { [$0.lower[0].v, $0.upper[0].v] }, [[60, 140], [60, 100]])
        XCTAssertLessThan(abs(r.bands[0].upper[1].t - birthday), ChartSeries.day)
    }
}
