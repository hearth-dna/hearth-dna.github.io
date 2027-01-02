import XCTest
@testable import Hearth

/// Genotypes in the small tables (ADR 0012): converting a database written before them, working on
/// one that is not converted yet, and giving deleted rows' space back.
final class CompactGenotypesTests: XCTestCase {
    private var folder: URL!
    private var path: String { folder.appendingPathComponent("user.db").path }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("compact-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    private func open() throws -> Repo {
        try Repo(db: Db(path: path), blobs: Blobs(folder: folder.appendingPathComponent("blobs")))
    }

    /// The fixture's family in a file with the schema of the app's first versions.
    private func older() throws -> Repo {
        let old = try Db(path: path, prepare: false)
        try old.execScript(SCHEMA_SQL)
        old.close()
        let repo = try open()
        _ = try Restore.bytes(SnapshotTests.fixture("genomes.hearth"), passphrase: nil, into: repo)
        return repo
    }

    private func genotypes(_ repo: Repo) throws -> [Row] {
        try repo.db.query("SELECT * FROM genotype ORDER BY person_id, rsid")
    }

    private func isTable(_ repo: Repo) throws -> Bool {
        try repo.db.query("SELECT type FROM sqlite_master WHERE name = 'genotype'").first?.text("type") == "table"
    }

    private func calls(_ n: Int) -> [Call] {
        (0..<n).map { Call(rsid: "rs\($0)", chromosome: "1", position: $0, a1: "A", a2: "G") }
    }

    private func size() throws -> Int {
        try XCTUnwrap(FileManager.default.attributesOfItem(atPath: path)[.size] as? Int)
    }

    func testAnOlderDatabaseWorksAsItIsAndConvertsWithoutLosingARow() throws {
        let repo = try older()
        XCTAssertFalse(repo.db.compact)
        XCTAssertTrue(try isTable(repo))
        let before = try genotypes(repo)
        XCTAssertFalse(before.isEmpty)
        let counts = try repo.genotypeCounts()
        let generation = try repo.getMeta("generation")
        XCTAssertTrue(Db.needsCompacting(path: path))

        try repo.db.compactGenotypes()
        XCTAssertTrue(repo.db.compact)
        XCTAssertFalse(try isTable(repo))
        XCTAssertEqual(try genotypes(repo), before)
        XCTAssertEqual(try repo.genotypeCounts(), counts)
        // Not a change the user made: nothing to back up.
        XCTAssertEqual(try repo.getMeta("generation"), generation)
        XCTAssertTrue(repo.db.check())
        repo.db.close()

        XCTAssertFalse(Db.needsCompacting(path: path))
        let again = try open()
        XCTAssertTrue(again.db.compact)
        XCTAssertEqual(try genotypes(again), before)
        XCTAssertEqual(try again.db.query("SELECT tbl_name FROM sqlite_master WHERE name = 'genotype_rsid'").first?.text("tbl_name"), "genotype_row")
        again.db.close()
    }

    func testDeletingReachesGenotypesInBothLayouts() throws {
        for convert in [false, true] {
            let repo = try older()
            if convert { try repo.db.compactGenotypes() }
            try repo.deletePerson(id: "p-alex")
            XCTAssertEqual(try repo.genotypeCounts(), ["p-sam": 7])
            try repo.revokeConsent(kind: ConsentKind.importGenome.rawValue, subject: "p-sam")
            XCTAssertEqual(try repo.genotypeCounts(), [:])
            XCTAssertEqual(try genotypes(repo), [])
            try repo.eraseEverything()
            repo.db.close()
            for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
        }
    }

    func testAFailedConversionLeavesTheDatabaseAsItWas() throws {
        let repo = try older()
        let before = try genotypes(repo)
        // Something in the way, half way through: this person already has a key.
        try repo.db.execScript("INSERT INTO genotype_person(person_id) VALUES ('p-alex')")
        XCTAssertThrowsError(try repo.db.compactGenotypes())
        XCTAssertFalse(repo.db.compact)
        XCTAssertEqual(try genotypes(repo), before)
        XCTAssertEqual(try repo.db.query("SELECT tbl_name FROM sqlite_master WHERE name = 'genotype_rsid'").first?.text("tbl_name"), "genotype")
        repo.db.close()
    }

    func testDeletingAGenomeShrinksTheFile() throws {
        let repo = try open()
        _ = try Restore.bytes(SnapshotTests.fixture("genomes.hearth"), passphrase: nil, into: repo)
        try repo.importCalls(
            personId: "p-alex", provider: .generic, build: "", sha256: "x", originalName: "x", calls: calls(650_000)
        )
        repo.db.reclaimSpace()
        let full = try size()
        XCTAssertGreaterThan(full, 16 << 20)
        // Never inside a transaction, where SQLite refuses to rewrite the file.
        try repo.db.transaction { repo.db.reclaimSpace(over: -1) }
        try repo.deletePerson(id: "p-alex")
        XCTAssertLessThan(try size(), full / 10)
        XCTAssertEqual(try repo.genotypeCounts(), ["p-sam": 7])
        XCTAssertTrue(repo.db.check())
        repo.db.close()
    }
}
