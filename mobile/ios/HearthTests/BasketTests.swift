import XCTest
@testable import Hearth

/// Mirrors frontend/src/ask/basket.test.ts.
final class BasketTests: XCTestCase {
    func testAddsRecordsOnceInTheOrderTheyCame() {
        XCTAssertEqual(AskBasket.merge(["h:a:1", "f:a:rs1"], ["f:a:rs1", "h:a:2", "h:a:2"]), ["h:a:1", "f:a:rs1", "h:a:2"])
    }

    func testCountsWhatIsTickedWithWhatIsAlreadyInThePack() {
        let b = AskBasket()
        b.keys = ["h:a:1"]
        b.offer("health", ["h:a:1", "h:a:2"])
        b.offer("dna", ["f:a:rs1"])
        XCTAssertEqual(b.pending, ["h:a:1", "f:a:rs1", "h:a:2"])
        XCTAssertEqual(b.keys, ["h:a:1"])
    }

    func testReplacesAListsTicksAndForgetsAListWithNone() {
        let b = AskBasket()
        b.offer("health", ["h:a:1"])
        b.offer("health", ["h:a:2"])
        XCTAssertEqual(b.offered, ["health": ["h:a:2"]])
        b.offer("health", [])
        XCTAssertEqual(b.offered, [:])
    }

    func testTakesTheTickedRecordsIntoThePackWhenAskOpens() {
        let b = AskBasket()
        b.keys = ["h:a:1"]
        b.offer("health", ["h:a:2"])
        b.take()
        b.offer("health", [])
        XCTAssertEqual(b.keys, ["h:a:1", "h:a:2"])
    }
}
