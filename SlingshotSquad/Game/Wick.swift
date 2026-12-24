import RealityKit
import simd

/// Wick: a walking lantern in a navy coat. Built from simple shapes, moved entirely by maths.
@MainActor
final class WickFigure {
    let root = Entity()
    private let body = Entity(), head = Entity(), flame = Entity()
    private var boots: [Entity] = [], gloves: [Entity] = [], eyes: [Entity] = [], tail: [Entity] = [], ends: [SIMD3<Float>] = []
    private var stride: Float = 0, squash: Float = 0, squashSpeed: Float = 0, clock: Float = 0, lean: Float = 0, spin: Float = 0

    init() {
        let coat = Mat.plain([0.07, 0.13, 0.30], 0.65), brass = Mat.plain([0.86, 0.60, 0.26], 0.28, metal: 0.95), coral = Mat.plain([0.93, 0.26, 0.20], 0.7), cream = Mat.plain([0.96, 0.90, 0.78], 0.6), leather = Mat.plain([0.30, 0.15, 0.08], 0.5), black = Mat.plain([0.02, 0.02, 0.03], 0.12)
        root.addChild(body); body.addChild(head)
        body.add(Shapes.lathe([[0, 0.12], [0.19, 0.12], [0.215, 0.14], [0.19, 0.26], [0.145, 0.42], [0.10, 0.47], [0, 0.47]]), coat)
        body.add(Shapes.lathe([[0.213, 0.125], [0.222, 0.14], [0.213, 0.165], [0.20, 0.165]]), brass)
        for y in [0.24, 0.33] as [Float] { body.add(Shapes.ball(0.021, 8), brass, [0, y, 0.205 - (y - 0.2) * 0.35]) }
        body.add(Shapes.ring(0.125, 0.045), coral, [0, 0.465, 0])
        // the lantern head: warm frosted glass between two brass rims
        var glass = Mat.plain([1, 0.66, 0.34], 0.22); glass.emissiveColor = .init(texture: .init(Paint.texture(64, 128, .color) { _, v in SIMD4(mix([1, 0.50, 0.16], [1, 0.74, 0.36], smooth(0.2, 0.7, v)) * (0.55 + 0.45 * sin(v * .pi)), 1) })); glass.emissiveIntensity = 0.7; glass.clearcoat = 0.8
        head.position.y = 0.67; head.add(Shapes.lathe([[0.10, -0.19], [0.18, -0.15], [0.232, -0.05], [0.235, 0.04], [0.19, 0.14], [0.11, 0.19]]), glass)
        head.add(Shapes.lathe([[0, -0.215], [0.12, -0.215], [0.135, -0.195], [0.125, -0.165], [0.09, -0.165]]), brass); head.add(Shapes.lathe([[0.17, 0.145], [0.182, 0.155], [0.15, 0.19], [0.10, 0.225], [0.045, 0.24], [0.04, 0.265], [0, 0.265]]), brass)
        for x in [-0.085, 0.085] as [Float] {
            let e = Entity(); e.position = [x, 0.0, 0.212]; e.add(Shapes.ball(1, 10), black, scale: [0.036, 0.060, 0.022], turn: simd_quatf(angle: x * 4, axis: [0, 1, 0])); e.add(Shapes.ball(1, 6), Mat.glow([1, 1, 1], 1.2), [0.010, 0.026, 0.018], scale: SIMD3(repeating: 0.012)); head.addChild(e); eyes.append(e)
            head.add(Shapes.ball(1, 8), Mat.plain([0.98, 0.42, 0.30], 0.8), [x * 1.75, -0.065, 0.178], scale: [0.034, 0.020, 0.012], turn: simd_quatf(angle: x * 7, axis: [0, 1, 0]))
            let b = Entity(); b.add(Shapes.ball(1, 10), leather, [0, 0.055, 0.025], scale: [0.078, 0.058, 0.115]); b.add(Shapes.lathe([[0.05, 0.08], [0.058, 0.09], [0.055, 0.14], [0.03, 0.14]], around: 16), leather); body.addChild(b); boots.append(b); b.position.x = x * 1.1
            let g = Entity(); g.add(Shapes.ball(0.062, 9), cream); g.add(Shapes.ring(0.045, 0.018, around: 14), coat, [0, 0.045, 0]); body.addChild(g); gloves.append(g); g.position = [x * 2.75, 0.33, 0]
        }
        let drop: [SIMD2<Float>] = [[0, 0], [0.05, 0.02], [0.068, 0.065], [0.052, 0.13], [0.022, 0.20], [0, 0.26]]
        flame.position.y = 0.255; flame.add(Shapes.lathe(drop, around: 16), Mat.glow([1, 0.42, 0.10], 5)); flame.add(Shapes.lathe(drop.map { $0 * 0.58 }, around: 12), Mat.glow([1, 0.86, 0.45], 9), [0, 0.01, 0.022]); head.addChild(flame)
        for i in 0..<6 { let s = Entity(); s.add(.generateBox(size: [0.085 - Float(i) * 0.004, 0.022, 0.10], cornerRadius: 0.009), coral); root.addChild(s); tail.append(s); ends.append([0, 0.45, -0.1 * Float(i)]) }
        flame.visit { $0.components.set(DynamicLightShadowComponent(castsShadow: false)) }
    }

    func bounce(_ amount: Float) { squashSpeed += amount }
    func flip() { spin = 2 * .pi }

    /// `moved` is true right after a lamp carries Wick home, so the scarf doesn't streak across the sky.
    func update(_ c: Climb, _ dt: Float, moved: Bool) {
        clock += dt; let speed = simd_length(SIMD2(c.velocity.x, c.velocity.z)) / Climb.speed, onFloor = c.standing != nil
        root.position = c.place; root.orientation = simd_quatf(angle: c.facing, axis: [0, 1, 0])
        squashSpeed += (-squash * 420 - squashSpeed * 22) * dt; squash += squashSpeed * dt; let y = min(max(1 + squash + (onFloor ? 0 : min(max(c.velocity.y * 0.012, -0.05), 0.12)), 0.55), 1.4), w = 1 / sqrt(y)
        body.scale = [w, y, w]; stride += dt * (5 + 12 * speed); lean += (speed * (onFloor ? 0.20 : 0.10) - lean) * min(dt * 9, 1); spin = max(spin - dt * 13, 0)
        body.orientation = simd_quatf(angle: lean + spin, axis: [1, 0, 0]) * simd_quatf(angle: onFloor ? sin(stride) * 0.06 * speed : 0, axis: [0, 0, 1])
        body.position = [0, onFloor ? abs(sin(stride)) * 0.06 * speed : 0, 0] + (spin > 0 ? [0, 0.45 * (1 - cos(spin)), -0.45 * sin(spin)] : .zero)
        for (i, b) in boots.enumerated() { let a = stride + Float(i) * .pi, go = onFloor ? speed : 0; b.position.z = sin(a) * 0.15 * go + (onFloor ? 0 : (i == 0 ? 0.09 : -0.10)); b.position.y = max(cos(a), 0) * 0.10 * go + (onFloor ? 0 : 0.03); b.orientation = simd_quatf(angle: onFloor ? -cos(a) * 0.5 * go : 0.45, axis: [1, 0, 0]) }
        for (i, g) in gloves.enumerated() { let s: Float = i == 0 ? -1 : 1, a = stride + Float(1 - i) * .pi, air: Float = onFloor ? 0 : 1; g.position = [s * (0.235 + air * 0.05), 0.33 + air * 0.16 + sin(clock * 2.2) * 0.008 + (c.won ? 0.3 + sin(clock * 9) * 0.05 : 0), sin(a) * 0.13 * speed * (1 - air) + 0.03] }
        head.position.y = 0.67 + sin(clock * 2.2) * 0.006; let blink = clock.truncatingRemainder(dividingBy: 3.4); eyes.forEach { $0.scale.y = blink < 0.12 ? 0.12 : 1 }
        let life = 0.62 + 0.13 * Float(c.hearts), f = 1 + 0.10 * sin(clock * 17) + 0.06 * sin(clock * 29); flame.scale = [life, life * f, life]; flame.orientation = simd_quatf(angle: -speed * 0.55 + sin(clock * 11) * 0.06, axis: [1, 0, 0])
        root.isEnabled = c.safe <= 0 || c.won || Int(clock * 14) % 2 == 0
        // scarf: each piece trails the one before it
        let back = simd_act(root.orientation, [0, 0, -1]); var lead = c.place + [0, 0.46 * y, 0] + back * 0.13
        for i in tail.indices {
            var e = moved ? lead + back * 0.09 : ends[i] + (SIMD3<Float>(0, -1.5, 0) + back * (0.6 + speed) + [sin(clock * 7 + Float(i)) * 0.35, sin(clock * 9 + Float(i) * 1.1) * 0.5 * speed, 0]) * dt; var d = e - lead; if simd_length(d) < 1e-4 { d = back }; d = simd_normalize(d); e = lead + d * 0.088; ends[i] = e
            tail[i].setPosition((lead + e) / 2, relativeTo: root.parent); tail[i].setOrientation(simd_quatf(from: [0, 0, 1], to: d), relativeTo: root.parent); lead = e
        }
    }
}

/// A candle snuffer: a grumpy pewter bell that shuffles back and forth.
@MainActor
final class SnufferFigure {
    let root = Entity()
    private let bell = Entity(); private var feet: [Entity] = [], gone: Float = 0, clock: Float = 0, squash: Float = 0, leap: Float = 1, size: Float = 1
    private let halo = Entity()
    /// `grand` makes the Great Snuffer: twice the size, crowned, and with angrier eyes.
    init(grand: Bool = false) {
        size = grand ? 2.15 : 1; let pewter = Mat.plain(grand ? [0.26, 0.18, 0.36] : [0.36, 0.34, 0.46], 0.34, metal: 0.85), eye = Mat.glow(grand ? [1, 0.22, 0.10] : [0.72, 0.36, 1], grand ? 6 : 3.5), dark = Mat.plain([0.06, 0.05, 0.10], 0.7), brass = Mat.plain([0.70, 0.46, 0.22], 0.35, metal: 0.9)
        root.addChild(bell)
        bell.add(Shapes.lathe([[0.30, 0.14], [0.37, 0.12], [0.385, 0.15], [0.345, 0.24], [0.28, 0.42], [0.18, 0.60], [0.075, 0.70], [0, 0.72]]), pewter); bell.add(Shapes.lathe([[0, 0.16], [0.33, 0.16]]), dark, scale: [1, -1, 1])
        bell.add(Shapes.ring(0.375, 0.022), brass, [0, 0.14, 0]); bell.add(Shapes.ball(0.05, 8), brass, [0, 0.735, 0]); bell.add(Shapes.ring(0.085, 0.02, around: 20), brass, [0, 0.83, -0.02], turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]))
        for x in [-1, 1] as [Float] {
            bell.add(Shapes.ball(1, 10), dark, [x * 0.115, 0.38, 0.262], scale: [0.078, 0.070, 0.03], turn: simd_quatf(angle: -0.4, axis: [1, 0, 0])); bell.add(Shapes.ball(1, 8), eye, [x * 0.11, 0.375, 0.288], scale: [0.036, 0.040, 0.016])
            bell.add(.generateBox(size: [0.17, 0.045, 0.05], cornerRadius: 0.018), pewter, [x * 0.115, 0.452, 0.262], turn: simd_quatf(angle: x * 0.42, axis: [0, 0, 1]))
            let f = root.add(Shapes.ball(1, 8), dark, scale: [0.09, 0.055, 0.13]); feet.append(f)
        }
        if grand {
            let gold = Mat.plain([1, 0.72, 0.25], 0.22, metal: 1); bell.add(Shapes.ring(0.20, 0.03), gold, [0, 0.60, 0])
            for i in 0..<7 { let a = Float(i) / 7 * 2 * .pi; bell.add(Shapes.lathe([[0.045, 0], [0, 0.17]], around: 8), gold, [sin(a) * 0.20, 0.61, cos(a) * 0.20]); bell.add(Shapes.ball(0.022, 6), eye, [sin(a) * 0.20, 0.79, cos(a) * 0.20]) }
            for i in 0..<4 { let a = Float(i) / 4 * 2 * .pi; halo.add(Shapes.star, Mat.glow([1, 0.8, 0.3], 3), [sin(a) * 0.34, 0, cos(a) * 0.34], scale: SIMD3(repeating: 0.08)) }; halo.position.y = 0.98; root.addChild(halo); root.scale = SIMD3(repeating: size)
        }
    }
    func update(_ s: Climb.Snuffer, heading: SIMD3<Float>, _ dt: Float) {
        clock += dt; root.position = s.place; gone = s.alive ? 0 : gone + dt; root.isEnabled = gone < 0.45
        if !s.alive { bell.scale = [1.35, 0.18, 1.35]; bell.position.y = -0.02; return }
        root.orientation = simd_slerp(root.orientation, simd_quatf(angle: atan2(heading.x, heading.z), axis: [0, 1, 0]), min(dt * 6, 1))
        let hop = abs(sin(clock * 6)); bell.position.y = hop * 0.05; bell.scale = [1 - hop * 0.03, 1 + hop * 0.05, 1 - hop * 0.03]; bell.orientation = simd_quatf(angle: sin(clock * 6) * 0.08, axis: [0, 0, 1])
        for (i, f) in feet.enumerated() { let a = clock * 6 + Float(i) * .pi; f.position = [i == 0 ? -0.14 : 0.14, 0.05 + max(sin(a), 0) * 0.06, cos(a) * 0.09] }
    }

    func slam() { leap = 0 }
    func hit() { squash = 1 }

    /// The Great Snuffer: stomps round after you, sways with stars round its head after a hit, and shrinks away when beaten.
    func update(_ b: Climb.Boss, at p: SIMD3<Float>, facing d: SIMD3<Float>, _ dt: Float) {
        clock += dt; squash = max(squash - dt * 2.4, 0); leap = min(leap + dt * 3, 1); gone = b.alive ? 0 : gone + dt; root.isEnabled = gone < 0.9; halo.isEnabled = b.dazed > 0 && b.hits > 0; halo.orientation = simd_quatf(angle: clock * 5, axis: [0, 1, 0])
        let k = b.alive ? 1 : max(1 - gone / 0.9, 0.01); root.position = p + [0, sin(leap * .pi) * 0.25, 0]; root.scale = SIMD3(repeating: size * k)
        root.orientation = b.alive ? simd_slerp(root.orientation, simd_quatf(angle: atan2(d.x, d.z), axis: [0, 1, 0]), min(dt * 5, 1)) : simd_quatf(angle: gone * 16, axis: [0, 1, 0])
        let still = b.dazed > 0, pace: Float = 7 + Float(b.hits) * 2, hop = still ? 0 : abs(sin(clock * pace)), flat = squash * 0.5; bell.position.y = hop * 0.07; bell.scale = [1 + flat * 0.5, 1 - flat, 1 + flat * 0.5]; bell.orientation = simd_quatf(angle: still && b.hits > 0 ? sin(clock * 4) * 0.22 : sin(clock * pace) * 0.10, axis: [0, 0, 1])
        for (i, f) in feet.enumerated() { let a = clock * pace + Float(i) * .pi; f.position = [i == 0 ? -0.14 : 0.14, 0.05 + (still ? 0 : max(sin(a), 0) * 0.08), still ? 0.05 : cos(a) * 0.09] }
    }
}
