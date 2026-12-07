import XCTest
@testable import Hearth

/// Mirrors frontend/src/charts/zoom.test.ts.
final class ChartZoomTests: XCTestCase {
    private let day = ChartSeries.day
    private var full: ChartWindow { w(0, 100) }

    /// A window given in days.
    private func w(_ from: Double, _ to: Double) -> ChartWindow {
        ChartWindow(from: from * day, to: to * day)
    }

    func testZoomingHalvesTheWindowAroundItsMiddle() {
        XCTAssertEqual(ChartZoom.zoom(full, full, 0.5), w(25, 75))
    }

    func testZoomingKeepsTheAnchorWhereItIsOnScreen() {
        XCTAssertEqual(ChartZoom.zoom(w(20, 60), full, 0.5, anchor: 30 * day), w(25, 45))
    }

    func testZoomingOutNearAnEdgeStaysInsideTheFullDomain() {
        XCTAssertEqual(ChartZoom.zoom(w(0, 10), full, 2, anchor: 10 * day), w(0, 20))
        XCTAssertEqual(ChartZoom.zoom(w(90, 100), full, 4), w(60, 100))
    }

    func testTheWindowIsNeverMoreThanTheFullDomainOrLessThanADay() {
        XCTAssertEqual(ChartZoom.zoom(w(10, 90), full, 8), full)
        let tight = ChartZoom.zoom(w(50, 52), full, 0.01)
        XCTAssertEqual(tight.span, day)
        XCTAssertTrue(tight.from >= 50 * day && tight.to <= 52 * day)
    }

    func testADomainShorterThanADayStaysAsItIs() {
        XCTAssertEqual(ChartZoom.zoom(w(0, 0.5), w(0, 0.5), 0.5), w(0, 0.5))
    }

    func testPanningMovesTheWindowAndStopsAtTheEnds() {
        XCTAssertEqual(ChartZoom.pan(w(20, 40), full, 5 * day), w(25, 45))
        XCTAssertEqual(ChartZoom.pan(w(20, 40), full, -50 * day), w(0, 20))
        XCTAssertEqual(ChartZoom.pan(w(20, 40), full, 500 * day), w(80, 100))
    }

    func testAWindowLeftOverFromAnotherDomainIsBroughtBackInside() {
        XCTAssertEqual(ChartZoom.fit(w(-10, 30), full), w(0, 40))
        XCTAssertEqual(ChartZoom.fit(w(-50, 500), full), full)
    }

    func testOnlyTheFullDomainIsNotZoomed() {
        XCTAssertFalse(ChartZoom.isZoomed(full, full))
        XCTAssertTrue(ChartZoom.isZoomed(w(0, 99), full))
        XCTAssertTrue(ChartZoom.isZoomed(w(1, 100), full))
    }

    private func days(_ view: ChartWindow) -> [Double] {
        let entry = HealthEntry(
            id: "e", personId: "mum", date: "2026-01-01", time: "", kind: .measurement, title: "Weight", body: "",
            source: "", bodyPart: "", severity: nil, tags: [], value: 1, value2: nil, unit: "kg", createdAt: "t"
        )
        let points = [1.0, 5, 10, 20, 40].map { ChartPoint(t: $0 * day, value: 1, entry: entry) }
        return ChartZoom.pointsInView(points, view).map { $0.t / day }
    }

    func testThePointsInViewComeWithOneNeighbourOnEachSide() {
        XCTAssertEqual(days(w(8, 25)), [5, 10, 20, 40])
        XCTAssertEqual(days(w(5, 10)), [1, 5, 10, 20])
        XCTAssertEqual(days(w(11, 19)), [10, 20])
        XCTAssertEqual(days(full), [1, 5, 10, 20, 40])
    }

    func testAWindowPastEitherEndKeepsTheNearestPoint() {
        XCTAssertEqual(days(w(50, 60)), [40])
        XCTAssertEqual(days(w(0, 0.5)), [1])
    }
}
