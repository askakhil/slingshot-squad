import Foundation
import simd

/// Wick's world as plain numbers: what is solid, what moves, what can be picked up. One unit is one block; y is up.
struct Solid {
    enum Shape { case box(SIMD3<Float>), disc(bottom: Float, top: Float, half: Float) } // box holds half sizes; a disc can narrow upwards
    enum Kind { case ground, tower, step, garden, ice, lift, crumble, spring, deck, lampRoom, crate }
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
    enum Look { case day, sunset, snow, storm }
    var name = "", hint = "", look = Look.day
    var height: Float = 14          // of the tower wall; the lamp room stands on top
    var balcony: Float = 3          // how far the top platform reaches
    var boss = false                // the Great Snuffer guards the lamp room
    var turn: Float = 1             // which way round the climb goes: 1 to the right, -1 to the left
    struct Patrol { var a: SIMD3<Float>, b: SIMD3<Float> }
    var solids: [Solid] = [], sparks: [SIMD3<Float>] = [], embers: [SIMD3<Float>] = [], snuffers: [Patrol] = []
    var lamps: [SIMD3<Float>] = []   // checkpoints; the first is where you start
    var sparkTotal: Int { sparks.count + solids.filter { $0.kind == .crate }.count * Climb.crateSparks }
    var goal = SIMD3<Float>.zero, sea: Float = -0.6

    /// A place on the way round the tower: angle in degrees (0 is the front, growing to the right), distance from the middle, height.
    static func at(_ degrees: Float, _ out: Float, _ y: Float) -> SIMD3<Float> { let a = degrees * .pi / 180; return [sin(a) * out, y, cos(a) * out] }
}

/// One climb in progress. Fixed small steps in, events out; nothing here knows about drawing.
struct Climb {
    struct Input { var move = SIMD2<Float>.zero; var jump = false } // move is x and z in the level, length up to 1
    enum Event: Equatable { case jump, puff, land, spring, spark(Int), ember(Int), heart, stomp(Int), hurt, splash, lamp(Int), crumble(Int), bump(Int), carried, won, slam, bossHit(Int), bossDown }
    struct Snuffer { var place: SIMD3<Float>, towardB = true, alive = true }

    /// The Great Snuffer walks round the lamp room after you, slamming the floor as it goes. Land on its head three times.
    struct Boss { var angle: Float, hits = 0, dazed: Float = 0, slamIn: Float = 2.4, wave: Float? = nil, waveFrom: Float = 0, awake = false; var alive: Bool { hits < 3 } }

    static let radius: Float = 0.3, height: Float = 0.95, speed: Float = 4.6, jumpSpeed: Float = 10.6, puffSpeed: Float = 8.8, springSpeed: Float = 17.4, tick: Float = 1 / 120, crateSparks = 5
    let level: Level
    private(set) var place: SIMD3<Float>, velocity = SIMD3<Float>.zero, facing: Float = 0
    private(set) var time: Float = 0, hearts = 3, safe: Float = 0, lamp = 0, won = false, finishTime: Float = 0
    private(set) var sparks: [Bool], embers: [Bool], snuffers: [Snuffer], standing: Int?, bumped: Set<Int> = [], bonus = 0, boss: Boss?
    private(set) var worn: [Float]              // crumbling steps: seconds since first stood on, negative when untouched
    private(set) var events: [Event] = []
    private var held = false, grace: Float = 0, asked: Float = 0, canPuff = false, cuttable = false, peak: Float = 0, left: Float = 0

    init(_ level: Level) {
        self.level = level; place = level.lamps[0]; sparks = level.sparks.map { _ in false }; embers = level.embers.map { _ in false }
        snuffers = level.snuffers.map { Snuffer(place: $0.a) }; worn = level.solids.map { _ in -1 }; boss = level.boss ? Boss(angle: atan2(level.lamps.last!.x, level.lamps.last!.z) + .pi) : nil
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
        var flat = SIMD2(velocity.x, velocity.z); let change = want * Climb.speed - flat, most = (standing.map { level.solids[$0].kind == .ice ? 11 : 46 } ?? 27) * dt, size = simd_length(change)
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
        fight()
        if place.y < level.sea { lose(.splash); goHome() }
        if !won && boss?.alive != true && place.y > level.goal.y - 0.1 && simd_length(SIMD2(place.x - level.goal.x, place.z - level.goal.z)) < 1.75 { won = true; finishTime = time; events.append(.won) }
    }

    var bossPlace: SIMD3<Float> { let a = boss?.angle ?? 0, r = level.balcony * 0.62; return [sin(a) * r, level.goal.y, cos(a) * r] }
    static func between(_ a: Float, _ b: Float) -> Float { atan2(sin(a - b), cos(a - b)) } // the short way round

    private mutating func fight() {
        guard var b = boss, b.alive, !won else { return }; let dt = Climb.tick, me = atan2(place.x, place.z), up = place.y - level.goal.y
        guard up > -1 else { b.awake = false; b.wave = nil; boss = b; return }
        if !b.awake { b.awake = true; b.dazed = max(b.dazed, 1.2); b.slamIn = 2.4 } // a moment to look at each other
        if let w = b.wave {
            let next = w + (2.0 + Float(b.hits) * 0.35) * dt, off = abs(Climb.between(me, b.waveFrom)); b.wave = next < .pi ? next : nil
            if off >= w - 0.05, off < next + 0.05, up < 0.35, safe == 0 { boss = b; velocity.y = 6; cuttable = false; standing = nil; lose(.hurt); return }
        }
        if b.dazed > 0 { b.dazed -= dt } else {
            let d = Climb.between(me, b.angle), most = (0.62 + 0.2 * Float(b.hits)) * dt; b.angle += min(max(d, -most), most)
            b.slamIn -= dt; if b.slamIn <= 0 { b.slamIn = 4.2 - Float(b.hits) * 0.6; b.wave = 0; b.waveFrom = b.angle; events.append(.slam) }
        }
        boss = b; let c = bossPlace, gap = place - c
        guard simd_length(SIMD2(gap.x, gap.z)) < 1.0, gap.y > -0.8, gap.y < 1.55 else { return }
        if velocity.y < -0.5 && gap.y > 0.9 {
            b.hits += 1; b.dazed = 2.4; b.wave = nil; b.slamIn = 1.6; boss = b; velocity.y = 12; cuttable = false; canPuff = true; standing = nil; events.append(b.alive ? .bossHit(b.hits) : .bossDown)
        } else if safe == 0 && b.dazed <= 0 { let way: Float = Climb.between(me, b.angle) < 0 ? -1 : 1; velocity = [cos(me) * way * 6, 6.5, -sin(me) * way * 6]; cuttable = false; standing = nil; lose(.hurt) }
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
