import XCTest
@testable import Hearth

/// Mirrors frontend/src/charts/series.test.ts and the BMI cases of reference.test.ts (through the
/// Android SeriesTest), for what the phones chart.
final class ChartSeriesTests: XCTestCase {
    private var n = 0

    private func e(
        _ date: String, _ kind: HealthKind, _ title: String, value: Double? = nil, unit: String = "",
        value2: Double? = nil, severity: Int? = nil, personId: String = "mum", time: String = ""
    ) -> HealthEntry {
        n += 1
        return HealthEntry(
            id: "e\(n)", personId: personId, date: date, time: time, kind: kind, title: title, body: "",
            source: "", bodyPart: "", severity: severity, tags: [], value: value, value2: value2, unit: unit,
            createdAt: "t"
        )
    }

    private func person(_ id: String = "kid", birthDate: String = "2020-01-01", birthYear: Int? = 2020) -> Person {
        Person(id: id, label: id, displayName: id, sex: "male", birthYear: birthYear, notes: "", createdAt: "", birthDate: birthDate)
    }

    private func log() -> [HealthEntry] {
        [
            e("2026-01-10", .lab, "Ferritin", value: 40, unit: "ng/mL"),
            e("2026-03-10", .lab, "Ferritin", value: 55, unit: "ng/mL"),
            e("2026-02-10", .lab, "Ferritin", value: 61, unit: "ng/mL", personId: "dad"),
            e("2026-02-01", .measurement, "Blood pressure", value: 132, unit: "mmHg", value2: 84),
            e("2026-02-03", .measurement, "Weight", value: 71.5, unit: "kg"),
            e("2026-02-04", .measurement, "Weight", value: 71.1, unit: "kg", personId: "dad"),
            e("2026-02-05", .measurement, "Grip strength", value: 30, unit: "kg"),
            e("2026-02-07", .symptom, "Headache", severity: 5),
            e("2026-02-08", .diagnosis, "Asthma"),
        ]
    }

    func testGroupsReadingsIntoPresetsSymptomsAndTitlesMostRecordedFirst() {
        let ms = ChartSeries.availableMetrics(log())
        XCTAssertEqual(ms.map(\.key), [
            "t:ferritin|ng/mL", "m:weight", "m:blood-pressure:0", "m:blood-pressure:1", "s:headache:severity",
            "t:grip strength|kg",
        ])
        XCTAssertEqual(ms[0], ChartMetric(
            key: "t:ferritin|ng/mL", source: .custom("Ferritin"), unit: "ng/mL", group: .lab, count: 3,
            personIds: ["mum", "dad"]
        ))
        XCTAssertEqual(ms[1].source, .preset("weight", part: nil))
        XCTAssertEqual(ms[3].source, .preset("blood-pressure", part: 1))
        XCTAssertEqual(ms[4].source, .symptom(preset: "headache", title: "Headache"))
        XCTAssertEqual(ms[4].unit, "/10")
    }

    func testNamesWhatAnEntryIsChartedAs() {
        let l = log()
        XCTAssertEqual(ChartSeries.entryMetricKeys(l[4]), ["m:weight"])
        XCTAssertEqual(ChartSeries.entryMetricKeys(l[3]), ["m:blood-pressure:0", "m:blood-pressure:1"])
        XCTAssertEqual(ChartSeries.entryMetricKeys(l[8]), [])
        // An unrated symptom leads to the ratings of the same symptom, under any name it has.
        XCTAssertEqual(ChartSeries.entryMetricKeys(e("2026-02-09", .symptom, "головная боль")), ["s:headache:severity"])
        XCTAssertEqual(ChartSeries.entryMetricKeys(l[7]), ["s:headache:severity"])
    }

    func testSplitsBloodPressureIntoSystolicAndDiastolic() {
        let ps = ChartSeries.buildPanels(log(), metrics: ["m:blood-pressure:0", "m:blood-pressure:1"], people: ["mum", "dad"])
        XCTAssertEqual(ps.map { $0.series[0].points[0].value }, [132, 84])
    }

    func testKeepsTheChosenOrderTheChosenPeopleAndTheTimeRange() {
        let l = log()
        let all = ["mum", "dad"]
        let ps = ChartSeries.buildPanels(l, metrics: ["m:weight", "t:ferritin|ng/mL"], people: ["dad"])
        XCTAssertEqual(ps.map(\.key), ["m:weight", "t:ferritin|ng/mL"])
        XCTAssertTrue(ps.allSatisfy { p in p.series.allSatisfy { $0.personId == "dad" } })
        let mum = ChartSeries.buildPanels(l, metrics: ["t:ferritin|ng/mL"], people: all)[0]
        XCTAssertEqual(mum.series.map(\.personId), ["mum", "dad"])
        XCTAssertEqual(mum.series[0].points.map(\.entry.date), ["2026-01-10", "2026-03-10"])
        let feb = ChartSeries.buildPanels(
            l, metrics: ["t:ferritin|ng/mL"], people: all,
            from: ChartSeries.pointTime("2026-02-01", "00:00"), to: ChartSeries.pointTime("2026-02-28", "23:59")
        )
        XCTAssertEqual(feb[0].series.map(\.personId), ["dad"])
        XCTAssertEqual(ChartSeries.buildPanels(l, metrics: ["m:weight"], people: all, from: ChartSeries.pointTime("2027-01-01", "")), [])
    }

    func testReadsNoonWhenNoTimeWasRecordedAndSkipsADateThatIsNotOne() {
        XCTAssertEqual(ChartSeries.pointTime("2026-02-01", ""), ChartSeries.pointTime("2026-02-01", "12:00"))
        XCTAssertNotNil(ChartSeries.pointTime("2026-02-01", ""))
        XCTAssertEqual(ChartSeries.readings(e("soon", .measurement, "Weight", value: 70, unit: "kg")), [])
    }

    func testInterpolatesTheHeightBetweenTheMeasurementsAroundAWeighing() {
        let es = [
            e("2024-01-01", .measurement, "Height", value: 100, unit: "cm", personId: "kid"),
            e("2024-03-01", .measurement, "Weight", value: 20, unit: "kg", personId: "kid"),
            e("2024-05-01", .measurement, "Height", value: 110, unit: "cm", personId: "kid"),
        ]
        // 2024-03-01 is 60 of 121 days in: 104.96 cm.
        let r = ChartSeries.bmiReadings(es, [person()])
        XCTAssertEqual(r.map(\.value), [18.2])
        XCTAssertEqual(r.first?.key, "d:bmi")
        XCTAssertTrue(ChartSeries.availableMetrics(es, [person()]).contains { $0.key == "d:bmi" })
    }

    func testDoesNotTrustAChildsHeightFromLongBeforeButDoesAnAdults() {
        let es = [
            e("2023-01-01", .measurement, "Height", value: 100, unit: "cm", personId: "kid"),
            e("2024-01-01", .measurement, "Weight", value: 20, unit: "kg", personId: "kid"),
        ]
        XCTAssertEqual(ChartSeries.bmiReadings(es, [person()]), [])
        let adult = [
            e("2020-01-01", .measurement, "Height", value: 180, unit: "cm", personId: "dad"),
            e("2024-01-01", .measurement, "Weight", value: 81, unit: "kg", personId: "dad"),
        ]
        XCTAssertEqual(ChartSeries.bmiReadings(adult, [person("dad", birthDate: "1980-01-01", birthYear: 1980)]).map(\.value), [25])
    }

    func testGivesAPersonTheSameColourWhoeverElseIsShown() {
        let ps = (1...9).map { person("p\($0)") }
        XCTAssertEqual(ChartSeries.colourSlot(ps, "p1"), 1)
        XCTAssertEqual(ChartSeries.colourSlot(ps, "p8"), 8)
        XCTAssertEqual(ChartSeries.colourSlot(ps, "p9"), 1)
    }

    func testPicksRoundTicksAndPadsTheValueAxis() {
        XCTAssertEqual(ChartSeries.niceTicks(0, 20), [0, 5, 10, 15, 20])
        XCTAssertEqual(ChartSeries.niceTicks(36.4, 38.2), [36.5, 37, 37.5, 38])
        XCTAssertEqual(ChartSeries.niceTicks(5, 5), [5])
        let padded = ChartSeries.valueRange([70, 76])
        XCTAssertEqual(padded.lo, 69.52, accuracy: 1e-9)
        XCTAssertEqual(padded.hi, 76.48, accuracy: 1e-9)
        let one = ChartSeries.valueRange([70])
        XCTAssertEqual(one.lo, 63, accuracy: 1e-9)
        XCTAssertEqual(one.hi, 77, accuracy: 1e-9)
    }

    func testPutsDateTicksOnDayAndMonthStarts() throws {
        let feb1 = try XCTUnwrap(ChartSeries.pointTime("2026-02-01", ""))
        let feb8 = try XCTUnwrap(ChartSeries.pointTime("2026-02-08", ""))
        let week = ChartSeries.dateTicks(feb1, feb8)
        XCTAssertEqual(week.first, ChartSeries.pointTime("2026-02-02", "00:00"))
        XCTAssertTrue((3...7).contains(week.count))
        let start = try XCTUnwrap(ChartSeries.pointTime("2024-01-15", ""))
        let end = try XCTUnwrap(ChartSeries.pointTime("2026-01-15", ""))
        let years = ChartSeries.dateTicks(start, end)
        XCTAssertEqual(years.first, ChartSeries.pointTime("2024-02-01", "00:00"))
        XCTAssertTrue((3...5).contains(years.count))
    }
}
