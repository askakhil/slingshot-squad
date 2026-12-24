import XCTest
@testable import SlingshotSquad

@MainActor
final class ProgressTests: XCTestCase {
    func testFinishingOpensTheNextLevel() {
        let p = Progress(nil); XCTAssertTrue(p.isOpen(.wick, 0)); XCTAssertFalse(p.isOpen(.wick, 1)); p.finished(.wick, 0, marks: 0, seconds: 40)
        XCTAssertTrue(p.isOpen(.wick, 1)); XCTAssertFalse(p.isOpen(.wick, 2)); XCTAssertFalse(p.isOpen(.siege, 1)); XCTAssertEqual(p.upNext(.wick, of: 4), 1)
    }

    func testOnlyTheBestIsKept() {
        let p = Progress(nil); p.finished(.wick, 0, marks: 3, seconds: 60); p.finished(.wick, 0, marks: 1, seconds: 30); XCTAssertEqual(p.best(.wick, 0), .init(marks: 3, seconds: 30)); XCTAssertEqual(p.marks(.wick, of: 4), 3)
    }

    func testResultsSurviveClosingTheApp() throws {
        let name = "progress-test", store = try XCTUnwrap(UserDefaults(suiteName: name)); defer { store.removePersistentDomain(forName: name) }
        Progress(store).finished(.siege, 0, marks: 2); XCTAssertEqual(Progress(store).best(.siege, 0), .init(marks: 2, seconds: nil))
    }

    func testTowersAreWellFormed() {
        for t in Tower.all { XCTAssertLessThanOrEqual(t.goal, t.parts.count); XCTAssertLessThan(t.par, t.shots.count, t.name); XCTAssertTrue(t.parts.contains { if case .fuel = $0.piece { true } else { false } }, t.name) }
    }
}
