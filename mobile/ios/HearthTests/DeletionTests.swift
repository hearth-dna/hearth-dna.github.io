import XCTest
@testable import Hearth

/// Deleting a person reaches the other devices (db/deletions.ts; the web's deletions.test.ts).
final class DeletionTests: XCTestCase {
    private func fixture() throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // HearthTests
            .deletingLastPathComponent() // ios
            .deletingLastPathComponent() // mobile
            .appendingPathComponent("fixtures/genomes.hearth"))
    }

    private func family() throws -> Repo {
        let repo = try makeTestRepo()
        _ = try Restore.bytes(fixture(), passphrase: nil, into: repo)
        return repo
    }

    private func people(_ repo: Repo) throws -> [String] {
        try repo.persons().map(\.id).sorted()
    }

    private func load(_ from: Repo, _ to: Repo) throws -> RestoreResult {
        try Restore.bytes(SnapshotWriter.bytes(from, appVersion: "test"), passphrase: nil, into: to)
    }

    private let alex = PersonRef(id: "p-alex", name: "Alex")

    func testTakesEverythingAboutThemAndNothingAboutAnyoneElse() throws {
        let a = try family()
        try a.recordCopyOut(destination: "clipboard", personIds: ["p-alex", "p-sam"], question: "q", pack: "pack")
        try a.recordCopyOut(destination: "clipboard", personIds: ["p-sam"], question: "q", pack: "pack")
        try a.deletePerson(id: "p-alex")
        XCTAssertEqual(try people(a), ["p-sam"])
        XCTAssertEqual(try a.genotypeCounts(), ["p-sam": 7])
        XCTAssertEqual(a.blobs.list().count, 1)
        XCTAssertEqual(try a.db.query("SELECT id FROM chat").count, 1)
        XCTAssertEqual(try a.relationships().count, 0)
        for (table, column) in [("health_log", "person_id"), ("attachment", "person_id"), ("note", "person_id"), ("consent", "subject")] {
            let left = try a.db.query("SELECT 1 AS x FROM \(table) WHERE \(column) = 'p-alex'")
            XCTAssertTrue(left.isEmpty, table)
        }
        XCTAssertEqual(try a.db.query("SELECT 1 AS x FROM sqlite_master WHERE name = 'genotype_rsid'").count, 1)
    }

    func testSurvivesABackupThatStillHasThemAndReachesTheDeviceThatWroteIt() throws {
        let a = try family()
        let b = try family()
        try a.deletePerson(id: "p-alex")
        XCTAssertEqual(try load(b, a).deleted, [alex])
        XCTAssertEqual(try people(a), ["p-sam"])
        XCTAssertEqual(try load(a, b).deleted, [])
        XCTAssertEqual(try people(b), ["p-sam"])
        XCTAssertEqual(try b.genotypeCounts(), ["p-sam": 7])
        XCTAssertEqual(b.blobs.list().count, 1)
    }

    func testIsUndoneOnlyByAskingAndThatTravelsToo() throws {
        let a = try family()
        let b = try family()
        try a.deletePerson(id: "p-alex")
        _ = try load(a, b)
        let file = [NamedFile(name: "old.hearth", data: try fixture())]
        let left = try Loader.load(a, file, passphrase: nil)
        XCTAssertEqual(left.deleted, [alex])
        try a.bringBack(left.deleted.map(\.id))
        let back = try Loader.load(a, file, passphrase: nil)
        XCTAssertEqual(back.people, 1)
        XCTAssertEqual(back.genomes, 1)
        XCTAssertEqual(back.deleted, [])
        _ = try load(b, a)
        XCTAssertEqual(try people(a), ["p-alex", "p-sam"])
        _ = try load(a, b)
        XCTAssertEqual(try people(b), ["p-alex", "p-sam"])
        // And deleting them again wins over the earlier return.
        try b.deletePerson(id: "p-alex")
        _ = try load(b, a)
        XCTAssertEqual(try people(a), ["p-sam"])
    }

    func testErasingEverythingForgetsTheDeletions() throws {
        let a = try family()
        try a.deletePerson(id: "p-alex")
        try a.eraseEverything()
        _ = try Restore.bytes(fixture(), passphrase: nil, into: a)
        XCTAssertEqual(try people(a).count, 2)
    }
}
