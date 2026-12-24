import simd
import XCTest
@testable import SlingshotSquad

final class SlingshotTests: XCTestCase {
    let sling = Slingshot()

    func testTinyPullDoesNotFire() { XCTAssertNil(sling.velocity(yaw: 0, pitch: 0, drag: [0, 0.03])) }

    func testFullPullGoesForwardAtTopSpeed() throws {
        let v = try XCTUnwrap(sling.velocity(yaw: 0, pitch: 0, drag: [0, 3]))
        XCTAssertEqual(simd_length(v), 26, accuracy: 0.01); XCTAssertLessThan(v.z, 0); XCTAssertGreaterThan(v.y, 0); XCTAssertEqual(v.x, 0, accuracy: 0.001)
    }

    func testPullingRightFiresLeft() throws { XCTAssertLessThan(try XCTUnwrap(sling.velocity(yaw: 0, pitch: 0, drag: [0.5, 0.5])).x, 0) }

    func testPushingForwardIsNotAPull() { XCTAssertEqual(sling.pull([0, -1]), 0) }

    func testPathFallsUnderGravity() {
        let p = Slingshot.path(from: [0, 2, 0], velocity: [0, 0, -10], step: 0.5, count: 2)
        XCTAssertEqual(p[1].z, -10, accuracy: 0.001); XCTAssertEqual(p[1].y, 2 - 4.905, accuracy: 0.001)
    }

    func testRoundWinsWhenAllDown() {
        var r = Round(shots: 3, pieces: 4); XCTAssertTrue(r.fire()); r.update(down: 4, settled: false)
        XCTAssertEqual(r.state, .won); XCTAssertEqual(r.stars, 3); XCTAssertFalse(r.fire())
    }

    func testRoundLosesOnlyOnceSettled() {
        var r = Round(shots: 1, pieces: 4); _ = r.fire(); r.update(down: 2, settled: false); XCTAssertEqual(r.state, .playing)
        r.update(down: 1, settled: true); XCTAssertEqual(r.state, .lost); XCTAssertEqual(r.down, 2)
    }

    func testPieceDown() {
        XCTAssertFalse(Round.isDown(start: [0, 1, 0], now: [0.1, 0.95, 0])); XCTAssertTrue(Round.isDown(start: [0, 1, 0], now: [0, 0.4, 0])); XCTAssertTrue(Round.isDown(start: [0, 1, 0], now: [0.7, 1, 0]))
    }
}
