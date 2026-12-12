import XCTest
@testable import SlingshotSquad

final class TiltTests: XCTestCase {
    func testFlatGravityIsLevel() throws {
        let tilt = try XCTUnwrap(Tilt(gravityX: 0, y: 0, z: -1))
        XCTAssertEqual(tilt.pitch, 0, accuracy: 1e-9)
        XCTAssertEqual(tilt.roll, 0, accuracy: 1e-9)
    }

    func testGravityAlongYIsNinetyPitch() throws {
        let tilt = try XCTUnwrap(Tilt(gravityX: 0, y: -1, z: 0))
        XCTAssertEqual(tilt.pitch, 90, accuracy: 1e-9)
        XCTAssertEqual(tilt.roll, 0, accuracy: 1e-9)
    }

    func testGravityAlongXIsNinetyRoll() throws {
        let tilt = try XCTUnwrap(Tilt(gravityX: 1, y: 0, z: 0))
        XCTAssertEqual(tilt.pitch, 0, accuracy: 1e-9)
        XCTAssertEqual(tilt.roll, 90, accuracy: 1e-9)
    }

    func testGravityScaleDoesNotMatter() throws {
        let a = try XCTUnwrap(Tilt(gravityX: 0.3, y: -0.4, z: -0.8))
        let b = try XCTUnwrap(Tilt(gravityX: 0.6, y: -0.8, z: -1.6))
        XCTAssertEqual(a.pitch, b.pitch, accuracy: 1e-9)
        XCTAssertEqual(a.roll, b.roll, accuracy: 1e-9)
    }

    func testZeroGravityIsNil() {
        XCTAssertNil(Tilt(gravityX: 0, y: 0, z: 0))
    }

    func testIdentityQuaternionIsLevel() {
        let tilt = Tilt(quaternionX: 0, y: 0, z: 0, w: 1)
        XCTAssertEqual(tilt, .zero)
    }

    func testQuaternionPitchAboutX() {
        let half = 30.0 * .pi / 180
        let tilt = Tilt(quaternionX: sin(half), y: 0, z: 0, w: cos(half))
        XCTAssertEqual(tilt.pitch, 60, accuracy: 1e-9)
        XCTAssertEqual(tilt.roll, 0, accuracy: 1e-9)
    }

    func testQuaternionRollAboutY() {
        let half = 20.0 * .pi / 180
        let tilt = Tilt(quaternionX: 0, y: sin(half), z: 0, w: cos(half))
        XCTAssertEqual(tilt.pitch, 0, accuracy: 1e-9)
        XCTAssertEqual(tilt.roll, 40, accuracy: 1e-9)
    }
}
