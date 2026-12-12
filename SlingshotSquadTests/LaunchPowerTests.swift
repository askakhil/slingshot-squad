import XCTest
@testable import SlingshotSquad

final class LaunchPowerTests: XCTestCase {
    func testMapsTriggerToSpeedRange() {
        let power = LaunchPower(minSpeed: 4, maxSpeed: 24)
        XCTAssertEqual(power.speed(trigger: 0), 4)
        XCTAssertEqual(power.speed(trigger: 0.5), 14)
        XCTAssertEqual(power.speed(trigger: 1), 24)
    }

    func testClampsOutOfRangeTrigger() {
        let power = LaunchPower(minSpeed: 4, maxSpeed: 24)
        XCTAssertEqual(power.speed(trigger: -1), 4)
        XCTAssertEqual(power.speed(trigger: 2), 24)
    }
}
