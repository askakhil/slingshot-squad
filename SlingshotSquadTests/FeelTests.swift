import XCTest
@testable import SlingshotSquad

final class FeelTests: XCTestCase {
    private let all: [Feel] = [.step(1), .jump, .puff, .land, .spring, .spark, .ember, .stomp, .hurt, .splash, .lamp, .crumble, .bump, .won, .stretch(1), .snap(1), .hit, .boom]
    func testOffMeansNothingPlays() { for f in all { XCTAssertTrue(f.scaled(by: 0).isEmpty) } }
    func testHalfStrengthIsHalfAsStrong() { for f in all { for (a, b) in zip(f.recipe, f.scaled(by: 0.5)) { XCTAssertEqual(b.strength, a.strength / 2, accuracy: 0.001); XCTAssertEqual(b.at, a.at) } } }
    func testNothingIsOutOfRange() { for f in all { XCTAssertFalse(f.recipe.isEmpty); for p in f.scaled(by: 7) { XCTAssertTrue((0...1).contains(p.strength) && (0...1).contains(p.sharpness), "\(f)") } } }
    func testPullingHarderFeelsStronger() { XCTAssertGreaterThan(Feel.stretch(1).recipe[0].strength, Feel.stretch(0.2).recipe[0].strength) }
}
