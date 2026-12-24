import simd
import XCTest
@testable import SlingshotSquad

/// Plays the lighthouse the way a careful person would: walk to the next place, jump the gaps, wait for the lifts.
struct Guide {
    private var stop = 0, jumpFor: Float = 0
    private let stops: [Int]
    init(_ level: Level) { stops = level.solids.indices.filter { ![.ground, .tower, .lampRoom, .crate].contains(level.solids[$0].kind) && simd_length(SIMD2(level.solids[$0].center.x, level.solids[$0].center.z)) < 6 } }

    mutating func next(_ c: Climb) -> Climb.Input {
        var input = Climb.Input()
        if let s = c.standing, let k = stops.firstIndex(of: s) { stop = k + 1 } else if c.standing == 0 { stop = 0 }
        if c.velocity.y > 12, let k = stops.firstIndex(where: { c.level.solids[$0].kind == .spring }) { stop = k + 1 } // a spring throws you straight off
        let target = stop < stops.count ? stops[stop] : stops.count - 1, solid = c.level.solids[target]; var aim = stop < stops.count ? solid.position(at: c.time + 0.25) : c.level.goal
        if stop < stops.count, solid.kind == .deck { aim = [c.place.x * 0.5, aim.y, c.place.z * 0.5] }
        let top = stop < stops.count ? aim.y + solid.half : aim.y, d = SIMD2(aim.x - c.place.x, aim.z - c.place.z), l = simd_length(d), dir = l > 0.01 ? d / l : .zero
        jumpFor -= Climb.tick
        if let s = c.standing {
            let here = c.level.solids[s], edge = -here.side(of: c.place + SIMD3(dir.x, 0, dir.y) * 0.16, from: here.position(at: c.time)).gap
            let reach: Float = solid.kind == .lift || here.kind == .lift ? 2.7 : 3.3, ready = l < reach && top - c.place.y < 1.5
            if s == 0 && l > 2.4 { input.move = dir }                                   // on the beach: just walk over
            else if ready && (edge < 0.25 || top - c.place.y > 0.5 && l < 2.3) { input.move = dir; jumpFor = top - c.place.y > 0.2 || l > 2 ? 0.3 : 0.12 }
            else if edge > 0.3 { input.move = dir }                                    // go to the edge and wait there
        } else { input.move = l > 0.25 ? dir * min(l * 1.6, 1) : .zero; if c.velocity.y < -2 && top > c.place.y - 0.1 && l > 0.5 && jumpFor < -0.1 { jumpFor = 0.25 } }
        input.jump = jumpFor > 0; return input
    }
}

final class ClimbTests: XCTestCase {
    let level = Level.lighthouse
    func run(_ c: inout Climb, _ seconds: Float, _ input: Climb.Input = .init()) { for _ in 0..<Int(seconds / Climb.tick) { c.step(input) } }
    var flat: Level { var l = Level(); l.solids = [Solid(kind: .ground, shape: .box([20, 1, 20]), center: [0, -1, 0])]; l.lamps = [.zero]; l.goal = [0, 99, 0]; return l }

    func testStandsStill() { var c = Climb(level); let p = c.place; run(&c, 2); XCTAssertEqual(simd_distance(p, c.place), 0, accuracy: 0.01); XCTAssertNotNil(c.standing) }

    func testHoldingJumpGoesHigher() {
        func height(_ hold: Float) -> Float { var c = Climb(flat); run(&c, 0.1); var top: Float = 0; for i in 0..<120 { c.step(.init(jump: Float(i) * Climb.tick < hold)); top = max(top, c.place.y) }; return top }
        XCTAssertGreaterThan(height(0.5), 1.6); XCTAssertLessThan(height(0.03), 1.0)
    }

    func testOnlyOnePuffInTheAir() {
        var c = Climb(flat); run(&c, 0.1); var kinds: [Climb.Event] = []
        for i in 0..<100 { c.step(.init(jump: i % 20 < 10)); kinds += c.drainEvents() }
        XCTAssertEqual(kinds.filter { $0 == .puff }.count, 1)
    }

    func testWallsStopYou() { var l = flat; l.solids.append(Solid(kind: .step, shape: .box([1, 2, 1]), center: [3, 1, 0], yaw: 0.4)); var c = Climb(l); run(&c, 2, .init(move: [1, 0])); XCTAssertLessThan(c.place.y, 0.1); XCTAssertGreaterThan(l.solids[1].side(of: c.place, from: l.solids[1].center).gap, Climb.radius - 0.02) }

    func testCratesGiveSparksOnceFromBelow() {
        var l = flat; l.solids.append(Solid(kind: .crate, shape: .box([0.34, 0.34, 0.34]), center: [0, 1.9, 0])); var c = Climb(l); run(&c, 0.1)
        for i in 0..<300 { c.step(.init(jump: i % 100 < 40)) }; XCTAssertEqual(c.sparkCount, Climb.crateSparks); XCTAssertEqual(c.drainEvents().filter { $0 == .bump(1) }.count, 1)
    }

    func testLiftCarriesYou() { var l = flat; l.solids = [Solid(kind: .lift, shape: .box([1, 0.2, 1]), center: [0, -0.2, 0], travel: [4, 2, 0], period: 4)]; var c = Climb(l); run(&c, 2); XCTAssertEqual(c.place.x, 4, accuracy: 0.05); XCTAssertEqual(c.place.y, 2, accuracy: 0.05) }

    func testCrumblingStepGivesWayAndComesBack() { var l = flat; l.solids[0].kind = .crumble; l.sea = -900; var c = Climb(l); run(&c, 0.3); XCTAssertTrue(c.isThere(0)); run(&c, 0.6); XCTAssertFalse(c.isThere(0)); XCTAssertLessThan(c.place.y, -0.1); run(&c, 2.5); XCTAssertTrue(c.isThere(0)) }

    func testStompingBeatsASnufferAndTouchingHurts() {
        var l = flat; l.snuffers = [.init(a: [0, 0, 0], b: [0.01, 0, 0])]; l.lamps = [[0, 3, 0]]; var c = Climb(l); run(&c, 1); XCTAssertFalse(c.snuffers[0].alive); XCTAssertEqual(c.hearts, 3)
        l.snuffers = [.init(a: [2, 0, 0], b: [2.01, 0, 0])]; l.lamps = [.zero]; c = Climb(l); run(&c, 0.6, .init(move: [1, 0])); XCTAssertEqual(c.hearts, 2); XCTAssertTrue(c.snuffers[0].alive)
    }

    func testTheSeaSendsYouHome() { var c = Climb(level); run(&c, 3, .init(move: [0, 1])); XCTAssertTrue(c.drainEvents().contains(.splash)); XCTAssertLessThan(c.hearts, 3) }

    func testTheLighthouseCanBeClimbed() {
        var c = Climb(level), g = Guide(level), far = 0; let limit = Int(150 / Climb.tick); var n = 0
        while !c.won && n < limit { c.step(g.next(c)); if let s = c.standing { far = max(far, s) }; n += 1 }
        XCTAssertTrue(c.won, "stuck: furthest solid \(far) \(level.solids[far].kind), now at \(c.place), lamp \(c.lamp)"); print("climbed in \(c.finishTime) s, sparks \(c.sparkCount)/\(level.sparks.count), hearts \(c.hearts)")
    }

    func testEverythingToCollectIsWithinReach() {
        for p in level.sparks + level.embers { let below = level.solids.filter { $0.kind != .lampRoom }.contains { s in ([0, 0.25, 0.5] as [Float]).contains { (t: Float) -> Bool in let c = s.position(at: t * s.period); return s.side(of: p, from: c).gap < 1.2 && p.y - (c.y + s.half) < 6 && p.y > c.y } }; XCTAssertTrue(below, "\(p)") }
    }
}
