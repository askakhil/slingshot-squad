import simd

/// A tower to knock down: what it is built from, what stands in the way and which shots you get. Metres; x is across, y up, z towards you.
struct Tower {
    enum Shot { case ball, triple, bomb } // three small ones that spread, or one that explodes when it hits
    enum Piece { case crate(Float), beam(Float), barrel, fuel, pillar }
    struct Part { var piece: Piece, at: SIMD3<Float>, turn: Float = 0 }
    /// Steel that shots bounce off. It never counts as a piece. With `travel` it slides there and back.
    struct Wall { var size: SIMD3<Float>, at: SIMD3<Float>, travel = SIMD3<Float>.zero, period: Float = 4
        func position(at t: Float) -> SIMD3<Float> { at + travel * sin(2 * .pi * t / period) } }

    var name: String, hint: String, shots: [Shot], par = 2 // shots for three stars
    var parts: [Part] = [], walls: [Wall] = []

    /// How many pieces must come down: nearly all, so one stubborn crate can't spoil it.
    var goal: Int { Int((Float(parts.count) * 0.85).rounded(.up)) }

    /// Builds upwards: gives the middle of something `tall` whose foot is at `foot`.
    private mutating func put(_ p: Piece, _ x: Float, foot: Float, _ z: Float = 0, turn: Float = 0) { let tall: Float = switch p { case .crate(let a): a; case .beam: 0.09; case .barrel, .fuel: 0.8; case .pillar: 1.2 }; parts.append(Part(piece: p, at: [x, foot + tall / 2, z], turn: turn)) }

    static let all = [firstStack, twinTowers, overTheWall, chainReaction, highRise, theFortress]

    static let firstStack = Tower(name: "First Stack", hint: "Drag back to pull, let go to fire. Hit the red drum.", shots: [.ball, .ball, .ball, .ball, .ball], parts: [
        Part(piece: .crate(0.8), at: [-0.95, 0.4, 0], turn: 0.03), Part(piece: .crate(0.8), at: [0.95, 0.4, 0], turn: -0.04), Part(piece: .barrel, at: [0, 0.4, 0]), Part(piece: .beam(2.7), at: [0, 0.845, 0]),
        Part(piece: .crate(0.7), at: [-0.75, 1.24, 0], turn: -0.06), Part(piece: .crate(0.7), at: [0.75, 1.24, 0], turn: 0.05), Part(piece: .fuel, at: [0, 1.29, 0]), Part(piece: .beam(2.2), at: [0, 1.735, 0]),
        Part(piece: .crate(0.6), at: [-0.42, 2.08, 0], turn: 0.09), Part(piece: .crate(0.6), at: [0.42, 2.08, 0], turn: -0.05), Part(piece: .beam(1.5), at: [0, 2.425, 0]), Part(piece: .crate(0.5), at: [0, 2.72, 0], turn: 0.4)])

    static let twinTowers: Tower = {
        var t = Tower(name: "Twin Towers", hint: "One bridge holds them together", shots: [.ball, .ball, .ball, .triple, .ball], par: 3)
        for x in [-1.35, 1.35] as [Float] { t.put(.crate(0.8), x, foot: 0, turn: x * 0.03); t.put(.crate(0.7), x, foot: 0.8, turn: -x * 0.05); t.put(.crate(0.6), x, foot: 1.5, turn: x * 0.06) }
        t.put(.beam(3.5), 0, foot: 2.1); t.put(.fuel, 0, foot: 2.19); t.put(.crate(0.5), -1.1, foot: 2.19, turn: 0.2); t.put(.crate(0.5), 1.1, foot: 2.19, turn: -0.3); return t
    }()

    static let overTheWall: Tower = {
        var t = Tower(name: "Over the Wall", hint: "Steel won't budge. Go over it, or round it.", shots: [.ball, .bomb, .ball, .bomb, .ball], par: 3)
        t.walls = [Wall(size: [2.5, 1.15, 0.16], at: [0, 0.575, 1.5])]
        t.put(.crate(0.8), -0.9, foot: 0, turn: 0.05); t.put(.crate(0.8), 0.9, foot: 0, turn: -0.05); t.put(.fuel, 0, foot: 0); t.put(.beam(2.6), 0, foot: 0.8)
        t.put(.barrel, -0.8, foot: 0.89); t.put(.barrel, 0.8, foot: 0.89); t.put(.crate(0.8), 0, foot: 0.89, turn: 0.1); t.put(.beam(2.2), 0, foot: 1.69); t.put(.crate(0.6), 0, foot: 1.78, turn: 0.4); return t
    }()

    static let chainReaction: Tower = {
        var t = Tower(name: "Chain Reaction", hint: "One drum sets off the next", shots: [.ball, .triple, .ball, .bomb, .ball], par: 2)
        for x in [-1.9, 0, 1.9] as [Float] { t.put(.crate(0.7), x - 0.5, foot: 0, turn: 0.04); t.put(.crate(0.7), x + 0.5, foot: 0, turn: -0.03); t.put(.beam(1.7), x, foot: 0.7); t.put(.fuel, x, foot: 0.79); t.put(.beam(1.2), x, foot: 1.59); t.put(.crate(0.5), x, foot: 1.68, turn: x) }
        return t
    }()

    static let highRise: Tower = {
        var t = Tower(name: "High Rise", hint: "Five floors. Start at the bottom.", shots: [.bomb, .ball, .ball, .triple, .ball], par: 2); var y: Float = 0
        for f in 0..<5 { let drum = f == 1 || f == 3, a: Float = drum ? 0.8 : 0.6, x: Float = drum ? 0.72 : 0.5; t.put(.crate(a), -x, foot: y, turn: Float(f) * 0.02); t.put(.crate(a), x, foot: y, turn: -0.03); if drum { t.put(.fuel, 0, foot: y) }; y += a; t.put(.beam(1.9), 0, foot: y); y += 0.09 }
        t.put(.crate(0.5), 0, foot: y, turn: 0.5); return t
    }()

    /// The last one: a sliding gate in front of the keep, and two walled watchtowers too far away for its blast to reach.
    static let theFortress: Tower = {
        var t = Tower(name: "The Fortress", hint: "The last tower. Watch the gate, then go.", shots: [.ball, .bomb, .triple, .bomb, .ball, .bomb, .ball], par: 4)
        t.walls = [Wall(size: [1.5, 1.9, 0.14], at: [0, 0.96, 1.7], travel: [1.3, 0, 0], period: 4.2), Wall(size: [1.5, 1.15, 0.14], at: [-2.55, 0.575, 1.0]), Wall(size: [1.5, 1.15, 0.14], at: [2.55, 0.575, 1.0])]
        for x in [-2.55, 2.55] as [Float] { t.put(.pillar, x - 0.35, foot: 0); t.put(.pillar, x + 0.35, foot: 0); t.put(.beam(1.2), x, foot: 1.2); t.put(.fuel, x, foot: 1.29); t.put(.beam(0.9), x, foot: 2.09); t.put(.crate(0.5), x, foot: 2.18, turn: 0.3) }
        for x in [-0.55, 0.55] as [Float] { t.put(.crate(0.7), x, foot: 0, turn: x * 0.06); t.put(.crate(0.6), x, foot: 0.79) }
        t.put(.beam(2.0), 0, foot: 0.7); t.parts[t.parts.count - 1].at.y = 0.745; t.put(.fuel, 0, foot: 0, -0.75); t.put(.beam(1.9), 0, foot: 1.39); t.put(.fuel, 0, foot: 1.48); t.put(.crate(0.5), -0.6, foot: 1.48); t.put(.crate(0.5), 0.6, foot: 1.48); return t
    }()
}
