import Foundation
import simd

/// Wick's world as plain numbers: what is solid, what moves, what can be picked up. One unit is one block; y is up.
struct Solid {
    enum Shape { case box(SIMD3<Float>), disc(bottom: Float, top: Float, half: Float) } // box holds half sizes; a disc can narrow upwards
    enum Kind { case ground, tower, step, garden, lift, crumble, spring, deck, lampRoom, crate }
    var kind: Kind, shape: Shape, center: SIMD3<Float>, yaw: Float = 0
    var travel = SIMD3<Float>.zero, period: Float = 1

    var half: Float { switch shape { case .box(let h): h.y; case .disc(_, _, let h): h } }
    func position(at time: Float) -> SIMD3<Float> { travel == .zero ? center : center + travel * (0.5 - 0.5 * cos(2 * .pi * time / period)) }

    /// How far a point is outside the side of the shape (negative inside), and which way is out.
    func side(of p: SIMD3<Float>, from c: SIMD3<Float>) -> (gap: Float, out: SIMD2<Float>) {
        let d = p - c
        switch shape {
        case .disc(let bottom, let top, let h):
            let r = bottom + (top - bottom) * min(max((d.y + h) / (2 * h), 0), 1), l = simd_length(SIMD2(d.x, d.z))
            return (l - r, l > 1e-4 ? SIMD2(d.x, d.z) / l : [0, 1])
        case .box(let h):
            let s = sin(yaw), k = cos(yaw), q = SIMD2(d.x * k - d.z * s, d.x * s + d.z * k), over = SIMD2(abs(q.x) - h.x, abs(q.y) - h.z)
            var n: SIMD2<Float>, gap: Float
            if over.x <= 0 && over.y <= 0 { gap = max(over.x, over.y); n = over.x > over.y ? [q.x < 0 ? -1 : 1, 0] : [0, q.y < 0 ? -1 : 1] }
            else { let e = SIMD2(max(over.x, 0) * (q.x < 0 ? -1 : 1), max(over.y, 0) * (q.y < 0 ? -1 : 1)); gap = simd_length(e); n = e / gap }
            return (gap, [n.x * k + n.y * s, -n.x * s + n.y * k])
        }
    }
}

struct Level {
    struct Patrol { var a: SIMD3<Float>, b: SIMD3<Float> }
    var solids: [Solid] = [], sparks: [SIMD3<Float>] = [], embers: [SIMD3<Float>] = [], snuffers: [Patrol] = []
    var lamps: [SIMD3<Float>] = []   // checkpoints; the first is where you start
    var sparkTotal: Int { sparks.count + solids.filter { $0.kind == .crate }.count * Climb.crateSparks }
    var goal = SIMD3<Float>.zero, sea: Float = -0.6

    /// A place on the way round the tower: angle in degrees (0 is the front, growing to the right), distance from the middle, height.
    static func at(_ degrees: Float, _ out: Float, _ y: Float) -> SIMD3<Float> { let a = degrees * .pi / 180; return [sin(a) * out, y, cos(a) * out] }

    /// The lighthouse: one climb, once and a half around the tower.
    static let lighthouse: Level = {
        var l = Level()
        func slab(_ k: Solid.Kind, _ deg: Float, _ out: Float, top: Float, _ w: Float, _ d: Float, thick: Float = 0.5, to end: SIMD3<Float>? = nil, period: Float = 1) {
            let c = at(deg, out, top - thick / 2); l.solids.append(Solid(kind: k, shape: .box([w / 2, thick / 2, d / 2]), center: c, yaw: deg * .pi / 180, travel: end.map { $0 - [0, thick / 2, 0] - c } ?? .zero, period: period))
        }
        func trail(_ n: Int, _ a: SIMD3<Float>, _ b: SIMD3<Float>, arc: Float = 0) { for i in 0..<n { let t = n == 1 ? 0.5 : Float(i) / Float(n - 1); l.sparks.append(a + (b - a) * t + [0, 0.55 + arc * 4 * t * (1 - t), 0]) } }
        func round(_ n: Int, _ d0: Float, _ d1: Float, _ out: Float, _ y: Float) { for i in 0..<n { l.sparks.append(at(d0 + (d1 - d0) * Float(i) / Float(max(n - 1, 1)), out, y + 0.55)) } }
        l.solids.append(Solid(kind: .ground, shape: .disc(bottom: 7.9, top: 7.9, half: 1), center: [0, -1, 0]))
        l.solids.append(Solid(kind: .tower, shape: .disc(bottom: 2.4, top: 1.8, half: 7), center: [0, 7, 0]))

        l.lamps.append(at(0, 6.2, 0)); round(5, 12, 38, 6.0, 0)
        slab(.step, 55, 5, top: 0.9, 1.7, 1.7); slab(.step, 78, 5, top: 1.8, 1.7, 1.7); slab(.step, 101, 5, top: 2.7, 1.7, 1.7)
        trail(1, at(55, 5, 0.9), at(55, 5, 0.9)); trail(1, at(78, 5, 1.8), at(78, 5, 1.8)); trail(3, at(82, 5, 2.2), at(98, 5, 2.7), arc: 0.6)
        slab(.garden, 139, 4.3, top: 3.2, 4.0, 2.6, thick: 0.6); l.snuffers.append(.init(a: at(126, 4.4, 3.2), b: at(146, 4.4, 3.2))); round(4, 122, 146, 4.4, 3.2); l.lamps.append(at(159, 4.6, 3.2))
        slab(.lift, 181, 5, top: 3.2, 1.6, 1.6, thick: 0.35, to: at(222, 5, 3.5), period: 6); trail(3, at(190, 4.85, 3.4), at(212, 4.85, 3.6))
        slab(.step, 246, 5, top: 3.9, 1.8, 1.7); slab(.spring, 269, 4.7, top: 4.3, 1.3, 1.3); trail(4, at(270, 4.7, 5.0), at(274, 4.7, 8.0))
        slab(.garden, 293, 4.4, top: 7.6, 2.0, 2.2, thick: 0.6)
        slab(.crumble, 316, 5, top: 7.9, 1.4, 1.4, thick: 0.35); slab(.crumble, 338, 5, top: 8.2, 1.4, 1.4, thick: 0.35); slab(.crumble, 360, 5, top: 8.5, 1.4, 1.4, thick: 0.35)
        for (d, y) in [(316, 7.9), (338, 8.2), (360, 8.5)] as [(Float, Float)] { trail(1, at(d, 5, y), at(d, 5, y)) }
        slab(.step, 338, 7.5, top: 8.5, 1.2, 1.2)
        slab(.garden, 393, 4.3, top: 8.9, 3.8, 2.5, thick: 0.6); l.lamps.append(at(378, 4.6, 8.9)); l.snuffers.append(.init(a: at(386, 4.2, 8.9), b: at(411, 4.2, 8.9))); round(4, 386, 411, 4.8, 8.9)
        slab(.lift, 434, 4.7, top: 8.9, 1.6, 1.6, thick: 0.35, to: at(434, 4.7, 11.7), period: 6); trail(3, at(434, 4.7, 9.9), at(434, 4.7, 12.4))
        slab(.step, 459, 4.8, top: 12.0, 1.7, 1.7); slab(.step, 483, 4.8, top: 12.9, 1.6, 1.6); slab(.step, 507, 4.7, top: 13.8, 1.6, 1.6)
        for (d, y) in [(459, 12.0), (483, 12.9), (507, 13.8)] as [(Float, Float)] { trail(1, at(d, 4.75, y), at(d, 4.75, y)) }
        l.solids.append(Solid(kind: .deck, shape: .disc(bottom: 3.0, top: 3.1, half: 0.25), center: [0, 14.35, 0])); l.solids.append(Solid(kind: .lampRoom, shape: .disc(bottom: 1.0, top: 1.0, half: 1.1), center: [0, 15.7, 0]))
        round(8, 0, 315, 2.4, 14.6)
        for (d, r, y) in [(24, 5.6, 2.5), (31, 5.6, 2.5), (293, 4.4, 10.1), (398, 4.5, 11.4)] as [(Float, Float, Float)] { slab(.crate, d, r, top: y, 0.68, 0.68, thick: 0.68) } // hit these from below
        l.embers = [at(180, 6.6, 0.7), at(269, 4.7, 9.3), at(338, 7.5, 9.2)]; l.snuffers.append(.init(a: at(166, 6.4, 0), b: at(194, 6.4, 0)))
        l.goal = [0, 14.6, 0]
        return l
    }()
}

/// One climb in progress. Fixed small steps in, events out; nothing here knows about drawing.
struct Climb {
    struct Input { var move = SIMD2<Float>.zero; var jump = false } // move is x and z in the level, length up to 1
    enum Event: Equatable { case jump, puff, land, spring, spark(Int), ember(Int), heart, stomp(Int), hurt, splash, lamp(Int), crumble(Int), bump(Int), carried, won }
    struct Snuffer { var place: SIMD3<Float>, towardB = true, alive = true }

    static let radius: Float = 0.3, height: Float = 0.95, speed: Float = 4.6, jumpSpeed: Float = 10.6, puffSpeed: Float = 8.8, springSpeed: Float = 17.4, tick: Float = 1 / 120, crateSparks = 5
    let level: Level
    private(set) var place: SIMD3<Float>, velocity = SIMD3<Float>.zero, facing: Float = 0
    private(set) var time: Float = 0, hearts = 3, safe: Float = 0, lamp = 0, won = false, finishTime: Float = 0
    private(set) var sparks: [Bool], embers: [Bool], snuffers: [Snuffer], standing: Int?, bumped: Set<Int> = [], bonus = 0
    private(set) var worn: [Float]              // crumbling steps: seconds since first stood on, negative when untouched
    private(set) var events: [Event] = []
    private var held = false, grace: Float = 0, asked: Float = 0, canPuff = false, cuttable = false, peak: Float = 0, left: Float = 0

    init(_ level: Level) {
        self.level = level; place = level.lamps[0]; sparks = level.sparks.map { _ in false }; embers = level.embers.map { _ in false }
        snuffers = level.snuffers.map { Snuffer(place: $0.a) }; worn = level.solids.map { _ in -1 }
    }

    var sparkCount: Int { sparks.lazy.filter { $0 }.count + bonus }
    var emberCount: Int { embers.lazy.filter { $0 }.count }
    func isThere(_ i: Int) -> Bool { worn[i] < 0.55 }

    mutating func drainEvents() -> [Event] { defer { events = [] }; return events }

    /// Runs as many fixed steps as fit in `seconds`, keeping the remainder for next time.
    mutating func advance(_ seconds: Float, _ input: (Climb) -> Input) { left += min(seconds, 0.1); while left >= Climb.tick { left -= Climb.tick; step(input(self)) } }

    mutating func step(_ input: Input) {
        let dt = Climb.tick
        if let s = standing, level.solids[s].travel != .zero { place += level.solids[s].position(at: time + dt) - level.solids[s].position(at: time) }
        time += dt; safe = max(safe - dt, 0); grace -= dt; asked -= dt
        for i in worn.indices where worn[i] >= 0 { worn[i] += dt; if worn[i] > 3 { worn[i] = -1 } }

        // run
        var want = won ? .zero : input.move; if simd_length(want) > 1 { want = simd_normalize(want) }
        var flat = SIMD2(velocity.x, velocity.z); let change = want * Climb.speed - flat, most = (standing != nil ? 46 : 27) * dt, size = simd_length(change)
        flat += size > most ? change / size * most : change; velocity.x = flat.x; velocity.z = flat.y
        if simd_length(want) > 0.1 { let turn = atan2(want.x, want.y) - facing; facing += atan2(sin(turn), cos(turn)) * min(dt * 16, 1) }

        // jump: a press just before landing or just after leaving an edge still counts
        if input.jump && !held && !won { asked = 0.12 }; held = input.jump
        if asked > 0 {
            if grace > 0 { velocity.y = Climb.jumpSpeed; grace = 0; asked = 0; canPuff = true; cuttable = true; standing = nil; events.append(.jump) }
            else if canPuff { velocity.y = Climb.puffSpeed; canPuff = false; asked = 0; cuttable = true; peak = max(peak, place.y); events.append(.puff) }
        }
        if cuttable && !held && velocity.y > 4 { velocity.y = 4 }
        velocity.y = max(velocity.y - (velocity.y > 0 ? 30 : 37) * dt, -18)
        place += velocity * dt; peak = max(peak, place.y)
        collide(); meet()
    }

    private mutating func collide() {
        let falling = velocity.y; var landed: Int?
        for (i, s) in level.solids.enumerated() where isThere(i) {
            let c = s.position(at: time), top = c.y + s.half, bottom = c.y - s.half
            guard place.y < top, place.y + Climb.height > bottom else { continue }
            let (gap, out) = s.side(of: place, from: c); guard gap < Climb.radius else { continue }
            if velocity.y <= 0 && top - place.y < 0.34 { place.y = top; velocity.y = 0; landed = i }
            else if velocity.y > 0 && place.y + Climb.height - bottom < 0.3 && gap < 0.05 { place.y = bottom - Climb.height; velocity.y = 0; if s.kind == .crate && bumped.insert(i).inserted { bonus += Climb.crateSparks; events.append(.bump(i)) } }
            else { let push = out * (Climb.radius - gap); place.x += push.x; place.z += push.y; let into = velocity.x * out.x + velocity.z * out.y; if into < 0 { velocity.x -= into * out.x; velocity.z -= into * out.y } }
        }
        guard let i = landed else { standing = nil; return }
        let kind = level.solids[i].kind
        if kind == .spring { velocity.y = Climb.springSpeed; standing = nil; canPuff = true; cuttable = false; grace = 0; peak = place.y; events.append(.spring); return }
        if standing == nil && falling < -3 { events.append(.land) }
        if kind == .crumble && worn[i] < 0 { worn[i] = 0; events.append(.crumble(i)) }
        // falling off the climb back to the beach: the last lamp takes you home, no heart lost
        if kind == .ground && lamp > 0 && peak > 3 && standing == nil { goHome(); events.append(.carried); return }
        standing = i; grace = 0.1; canPuff = true; peak = place.y
    }

    private mutating func meet() {
        let middle = place + [0, 0.45, 0]
        for i in sparks.indices where !sparks[i] && simd_distance(level.sparks[i], middle) < 0.8 { sparks[i] = true; events.append(.spark(i)); if sparkCount % 20 == 0 && hearts < 3 { hearts += 1; events.append(.heart) } }
        for i in embers.indices where !embers[i] && simd_distance(level.embers[i], middle) < 0.95 { embers[i] = true; events.append(.ember(i)) }
        for i in level.lamps.indices where i > lamp && simd_distance(level.lamps[i], place) < 1.1 { lamp = i; events.append(.lamp(i)) }
        for i in snuffers.indices where snuffers[i].alive {
            let path = level.snuffers[i], goal = snuffers[i].towardB ? path.b : path.a, d = goal - snuffers[i].place, l = simd_length(d)
            if l < 0.05 { snuffers[i].towardB.toggle() } else { snuffers[i].place += d / l * min(1.25 * Climb.tick, l) }
            let gap = place - snuffers[i].place
            guard simd_length(SIMD2(gap.x, gap.z)) < 0.72, gap.y > -0.8, gap.y < 0.85, !won else { continue }
            if velocity.y < -0.5 && gap.y > 0.25 { snuffers[i].alive = false; velocity.y = held ? 11.5 : 8.5; cuttable = false; canPuff = true; standing = nil; events.append(.stomp(i)) }
            else if safe == 0 { let away = simd_normalize(SIMD2(gap.x, gap.z) + [0.001, 0]); velocity = [away.x * 6, 6.5, away.y * 6]; cuttable = false; standing = nil; lose(.hurt) }
        }
        if place.y < level.sea { lose(.splash); goHome() }
        if !won && place.y > level.goal.y - 0.1 && simd_length(SIMD2(place.x - level.goal.x, place.z - level.goal.z)) < 1.75 { won = true; finishTime = time; events.append(.won) }
    }

    private mutating func lose(_ why: Event) { events.append(why); hearts -= 1; safe = 1.6; if hearts <= 0 { hearts = 3; goHome(); events.append(.carried) } }
    private mutating func goHome() { place = level.lamps[lamp] + [0, 0.4, 0]; velocity = .zero; standing = nil; peak = place.y; safe = max(safe, 1); canPuff = true }

    /// The height of whatever is straight below a point, for the shadow under Wick's feet.
    func floor(below p: SIMD3<Float>) -> Float? {
        var best: Float?
        for (i, s) in level.solids.enumerated() where isThere(i) { let c = s.position(at: time), top = c.y + s.half; if top <= p.y + 0.35, s.side(of: [p.x, top, p.z], from: c).gap < 0, top > best ?? -.infinity { best = top } }
        return best
    }
}
