import simd

/// The climbs, in playing order. Angles run round the tower from the front door; every climb is played start to finish in the tests.
extension Level {
    static let all = [firstLight, sunsetCove, frostpoint, stormRock]
    static var lighthouse: Level { firstLight }

    /// Lays a climb out piece by piece. Slabs must be added in the order you climb them.
    private struct Plan {
        var l = Level()
        init(_ name: String, _ hint: String, _ look: Look, height: Float, turn: Float) {
            l.name = name; l.hint = hint; l.look = look; l.height = height; l.turn = turn
            l.solids.append(Solid(kind: .ground, shape: .disc(bottom: 7.9, top: 7.9, half: 1), center: [0, -1, 0]))
            l.solids.append(Solid(kind: .tower, shape: .disc(bottom: 2.4, top: 1.8, half: height / 2), center: [0, height / 2, 0]))
            lamp(0, 6.2, 0); round(5, 12, 38, 6.0, 0)
        }
        func at(_ deg: Float, _ out: Float, _ y: Float) -> SIMD3<Float> { Level.at(deg * l.turn, out, y) }
        mutating func slab(_ k: Solid.Kind, _ deg: Float, _ out: Float, top: Float, _ w: Float, _ d: Float, thick: Float = 0.5, to end: SIMD3<Float>? = nil, period: Float = 1) {
            let c = at(deg, out, top - thick / 2); l.solids.append(Solid(kind: k, shape: .box([w / 2, thick / 2, d / 2]), center: c, yaw: deg * l.turn * .pi / 180, travel: end.map { $0 - [0, thick / 2, 0] - c } ?? .zero, period: period))
        }
        mutating func trail(_ n: Int, _ a: SIMD3<Float>, _ b: SIMD3<Float>, arc: Float = 0) { for i in 0..<n { let t = n == 1 ? 0.5 : Float(i) / Float(n - 1); l.sparks.append(a + (b - a) * t + [0, 0.55 + arc * 4 * t * (1 - t), 0]) } }
        mutating func round(_ n: Int, _ d0: Float, _ d1: Float, _ out: Float, _ y: Float) { for i in 0..<n { l.sparks.append(at(d0 + (d1 - d0) * Float(i) / Float(max(n - 1, 1)), out, y + 0.55)) } }
        mutating func spark(_ deg: Float, _ out: Float, _ y: Float) { l.sparks.append(at(deg, out, y + 0.55)) }
        mutating func lamp(_ deg: Float, _ out: Float, _ y: Float) { l.lamps.append(at(deg, out, y)) }
        mutating func snuffer(_ d0: Float, _ d1: Float, _ out: Float, _ y: Float) { l.snuffers.append(.init(a: at(d0, out, y), b: at(d1, out, y))) }

        // the pieces most climbs are made of; each step carries a spark
        mutating func step(_ deg: Float, _ y: Float, _ k: Solid.Kind = .step, out: Float = 5, size: Float = 1.7) { slab(k, deg, out, top: y, size, size); spark(deg, out, y) }
        mutating func crumble(_ deg: Float, _ y: Float, size: Float = 1.4) { slab(.crumble, deg, 5, top: y, size, size, thick: 0.35); spark(deg, 5, y) }
        mutating func garden(_ deg: Float, _ y: Float, _ w: Float = 3.8, out: Float = 4.3) { slab(.garden, deg, out, top: y, w, 2.5, thick: 0.6) }
        mutating func lift(_ deg: Float, _ y: Float, to d2: Float, _ y2: Float, period: Float = 6) { slab(.lift, deg, 5, top: y, 1.6, 1.6, thick: 0.35, to: at(d2, 5, y2), period: period); trail(3, at(deg + (d2 - deg) * 0.25, 4.85, y + (y2 - y) * 0.4 + 0.1), at(deg + (d2 - deg) * 0.75, 4.85, y2 + (d2 == deg ? 0.7 : 0.1))) }
        mutating func spring(_ deg: Float, _ y: Float) { slab(.spring, deg, 4.7, top: y, 1.3, 1.3); trail(4, at(deg + 1, 4.7, y + 0.7), at(deg + 5, 4.7, y + 3.7)) }

        /// The balcony and the lamp room, then the things to find. Crates hang where a jump from `y` reaches them.
        mutating func finish(crates: [(Float, Float, Float)], embers: [SIMD3<Float>]) -> Level {
            let h = l.height
            l.solids.append(Solid(kind: .deck, shape: .disc(bottom: l.balcony, top: l.balcony + 0.1, half: 0.25), center: [0, h + 0.35, 0])); l.solids.append(Solid(kind: .lampRoom, shape: .disc(bottom: 1.0, top: 1.0, half: 1.1), center: [0, h + 1.7, 0]))
            round(8, 0, 315, l.balcony * 0.8, h + 0.6); for (d, r, y) in crates { slab(.crate, d, r, top: y + 2.5, 0.68, 0.68, thick: 0.68) }
            l.embers = embers; snuffer(166, 194, 6.4, 0); l.goal = [0, h + 0.6, 0]; return l
        }
    }

    /// Once and a half around, with one of everything.
    static let firstLight: Level = {
        var p = Plan("First Light", "Climb up and relight the lamp", .day, height: 14, turn: 1)
        p.slab(.step, 55, 5, top: 0.9, 1.7, 1.7); p.slab(.step, 78, 5, top: 1.8, 1.7, 1.7); p.slab(.step, 101, 5, top: 2.7, 1.7, 1.7)
        p.spark(55, 5, 0.9); p.spark(78, 5, 1.8); p.trail(3, p.at(82, 5, 2.2), p.at(98, 5, 2.7), arc: 0.6)
        p.slab(.garden, 139, 4.3, top: 3.2, 4.0, 2.6, thick: 0.6); p.snuffer(126, 146, 4.4, 3.2); p.round(4, 122, 146, 4.4, 3.2); p.lamp(159, 4.6, 3.2)
        p.slab(.lift, 181, 5, top: 3.2, 1.6, 1.6, thick: 0.35, to: p.at(222, 5, 3.5), period: 6); p.trail(3, p.at(190, 4.85, 3.4), p.at(212, 4.85, 3.6))
        p.slab(.step, 246, 5, top: 3.9, 1.8, 1.7); p.spring(269, 4.3)
        p.slab(.garden, 293, 4.4, top: 7.6, 2.0, 2.2, thick: 0.6)
        p.crumble(316, 7.9); p.crumble(338, 8.2); p.crumble(360, 8.5); p.slab(.step, 338, 7.5, top: 8.5, 1.2, 1.2)
        p.garden(393, 8.9); p.lamp(378, 4.6, 8.9); p.snuffer(386, 411, 4.2, 8.9); p.round(4, 386, 411, 4.8, 8.9)
        p.slab(.lift, 434, 4.7, top: 8.9, 1.6, 1.6, thick: 0.35, to: p.at(434, 4.7, 11.7), period: 6); p.trail(3, p.at(434, 4.7, 9.9), p.at(434, 4.7, 12.4))
        p.slab(.step, 459, 4.8, top: 12.0, 1.7, 1.7); p.slab(.step, 483, 4.8, top: 12.9, 1.6, 1.6); p.slab(.step, 507, 4.7, top: 13.8, 1.6, 1.6)
        p.spark(459, 4.75, 12.0); p.spark(483, 4.75, 12.9); p.spark(507, 4.75, 13.8)
        return p.finish(crates: [(24, 5.6, 0), (31, 5.6, 0), (293, 4.4, 7.6), (398, 4.5, 8.9)], embers: [p.at(180, 6.6, 0.7), p.at(269, 4.7, 9.3), p.at(338, 7.5, 9.2)])
    }()

    /// The other way round, and nearly everything moves.
    static let sunsetCove: Level = {
        var p = Plan("Sunset Cove", "Time your jumps: the lifts don't wait", .sunset, height: 14, turn: -1)
        p.step(52, 0.9); p.lift(78, 1.0, to: 78, 3.5, period: 5)
        p.garden(112, 3.8, 3.4); p.lamp(103, 4.7, 3.8); p.snuffer(107, 122, 4.2, 3.8); p.round(3, 108, 122, 4.8, 3.8)
        p.lift(146, 3.8, to: 184, 4.0); p.step(208, 4.3); p.spring(232, 4.5)
        p.garden(256, 7.8, 2.4); p.lamp(256, 4.6, 7.8)
        p.lift(284, 7.8, to: 316, 8.6); p.crumble(340, 8.9)
        p.slab(.step, 340, 7.5, top: 9.2, 1.2, 1.2)
        p.garden(371, 9.3, 3.4); p.lamp(362, 4.7, 9.3); p.snuffer(366, 381, 4.2, 9.3); p.round(3, 367, 381, 4.8, 9.3)
        p.lift(405, 9.3, to: 405, 11.4, period: 5); p.lift(430, 11.6, to: 462, 12.4, period: 7); p.step(486, 12.8); p.step(510, 13.7, size: 1.6)
        return p.finish(crates: [(24, 5.6, 0), (116, 4.4, 3.8), (256, 4.4, 7.8), (374, 4.4, 9.3)], embers: [p.at(180, 6.6, 0.7), p.at(232, 4.7, 9.4), p.at(340, 7.5, 9.9)])
    }()

    /// Taller, and slippery: ice keeps you sliding.
    static let frostpoint: Level = {
        var p = Plan("Frostpoint", "Ice! Let go early or you'll slide off", .snow, height: 17, turn: 1)
        p.step(52, 0.9); p.step(76, 1.7, .ice, size: 2); p.step(101, 2.5, .ice, size: 2)
        p.garden(135, 3.1); p.lamp(149, 4.6, 3.1); p.snuffer(124, 143, 4.3, 3.1); p.round(3, 124, 143, 4.8, 3.1)
        p.crumble(171, 3.5); p.crumble(193, 3.9); p.crumble(215, 4.3); p.step(239, 4.8, .ice, size: 2)
        p.garden(271, 5.2, 3.4); p.lamp(262, 4.6, 5.2); p.snuffer(266, 281, 4.2, 5.2); p.round(3, 266, 281, 4.8, 5.2)
        p.lift(304, 5.2, to: 304, 8.0); p.step(330, 8.5, .ice, size: 1.9); p.step(354, 9.2, .ice, size: 1.9); p.crumble(376, 9.6)
        p.slab(.step, 354, 7.6, top: 9.6, 1.2, 1.2)
        p.garden(408, 10.0); p.lamp(396, 4.6, 10); p.snuffer(402, 420, 4.2, 10); p.round(3, 402, 420, 4.8, 10)
        p.spring(441, 10.4); p.garden(465, 13.7, 2.4); p.lamp(465, 4.6, 13.7)
        p.step(491, 14.3, .ice, size: 1.9); p.step(515, 15.1, .ice, size: 1.9); p.crumble(537, 15.8); p.step(560, 16.6, size: 1.6)
        return p.finish(crates: [(24, 5.6, 0), (131, 4.4, 3.1), (408, 4.4, 10), (465, 4.4, 13.7)], embers: [p.at(180, 6.6, 0.7), p.at(441, 4.7, 15.3), p.at(354, 7.6, 10.3)])
    }()

    /// The last one: the tallest, little stays put, and the Great Snuffer waits at the top.
    static let stormRock: Level = {
        var p = Plan("Storm Rock", "The last lamp. Something is guarding it.", .storm, height: 20, turn: -1); p.l.boss = true; p.l.balcony = 4.2
        p.step(50, 0.9); p.crumble(73, 1.6); p.crumble(96, 2.3); p.lift(120, 2.5, to: 156, 3.2, period: 5)
        p.garden(188, 3.5); p.lamp(174, 4.6, 3.5); p.snuffer(180, 201, 4.0, 3.5); p.snuffer(201, 182, 4.9, 3.5); p.round(3, 182, 200, 4.4, 3.5)
        p.spring(222, 3.9); p.garden(246, 7.2, 2.4)
        p.crumble(271, 7.6); p.crumble(293, 8.0); p.crumble(315, 8.4); p.slab(.step, 293, 7.5, top: 8.3, 1.2, 1.2)
        p.lift(339, 8.5, to: 339, 11.2, period: 5); p.step(365, 11.6, .ice, size: 1.8)
        p.garden(397, 12.1, 3.6); p.lamp(386, 4.6, 12.1); p.snuffer(391, 408, 4.0, 12.1); p.snuffer(408, 392, 4.9, 12.1); p.round(3, 391, 408, 4.4, 12.1)
        p.lift(432, 12.1, to: 468, 13.0, period: 5); p.crumble(492, 13.4); p.step(515, 14.0, .ice, size: 1.8)
        p.spring(539, 14.3); p.garden(563, 17.6, 2.4); p.lamp(563, 4.6, 17.6)
        p.crumble(588, 18.1); p.crumble(610, 18.7); p.step(633, 19.5, out: 5.7, size: 1.7); p.lamp(633, 3.6, 20.6)
        return p.finish(crates: [(24, 5.6, 0), (246, 4.4, 7.2), (401, 4.4, 12.1), (563, 4.4, 17.6)], embers: [p.at(180, 6.6, 0.7), p.at(539, 4.7, 19.2), p.at(293, 7.5, 9.0)])
    }()
}
