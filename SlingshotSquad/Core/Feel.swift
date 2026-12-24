import Foundation

/// What each moment should feel like in the hand, as short taps and rumbles. The strength slider scales all of it.
struct Pulse: Equatable {
    var at: Double = 0
    var strength: Float
    var sharpness: Float
    var lasts: Double = 0 // 0 is a single tap
}

enum Feel: Equatable {
    case step(Float), jump, puff, land, spring, spark, ember, stomp, hurt, splash, lamp, crumble, bump, won, stretch(Float), snap(Float), hit, boom

    var recipe: [Pulse] {
        switch self {
        case .step(let s): [Pulse(strength: 0.12 * s, sharpness: 0.2)]
        case .jump: [Pulse(strength: 0.45, sharpness: 0.5)]
        case .puff: [Pulse(strength: 0.3, sharpness: 0.2, lasts: 0.09)]
        case .land: [Pulse(strength: 0.55, sharpness: 0.15)]
        case .spring: [Pulse(strength: 0.9, sharpness: 0.3), Pulse(at: 0.05, strength: 0.5, sharpness: 0.1, lasts: 0.25)]
        case .spark: [Pulse(strength: 0.3, sharpness: 0.95)]
        case .ember: [Pulse(strength: 0.5, sharpness: 0.9), Pulse(at: 0.09, strength: 0.7, sharpness: 0.9), Pulse(at: 0.18, strength: 1, sharpness: 0.9)]
        case .stomp: [Pulse(strength: 1, sharpness: 0.35), Pulse(at: 0.03, strength: 0.4, sharpness: 0.1, lasts: 0.10)]
        case .hurt: [Pulse(strength: 1, sharpness: 0.8), Pulse(at: 0.09, strength: 0.9, sharpness: 0.6, lasts: 0.22)]
        case .splash: [Pulse(strength: 0.7, sharpness: 0.05, lasts: 0.45)]
        case .lamp: [Pulse(strength: 0.5, sharpness: 0.4), Pulse(at: 0.12, strength: 0.8, sharpness: 0.5)]
        case .crumble: (0..<6).map { Pulse(at: Double($0) * 0.08, strength: 0.25 + Float($0) * 0.07, sharpness: 0.7) }
        case .bump: [Pulse(strength: 0.85, sharpness: 0.7)]
        case .won: [Pulse(strength: 0.6, sharpness: 0.6), Pulse(at: 0.14, strength: 0.7, sharpness: 0.6), Pulse(at: 0.28, strength: 0.6, sharpness: 0.3, lasts: 0.7)]
        case .stretch(let p): [Pulse(strength: 0.15 + 0.45 * p, sharpness: 0.75)]
        case .snap(let p): [Pulse(strength: 0.5 + 0.5 * p, sharpness: 1), Pulse(at: 0.02, strength: 0.35 * p, sharpness: 0.5, lasts: 0.12)]
        case .hit: [Pulse(strength: 0.6, sharpness: 0.3)]
        case .boom: [Pulse(strength: 1, sharpness: 0.2), Pulse(at: 0.02, strength: 1, sharpness: 0.05, lasts: 0.55)]
        }
    }

    func scaled(by k: Float) -> [Pulse] { let k = min(max(k, 0), 1); return k == 0 ? [] : recipe.map { var p = $0; p.strength = min(p.strength * k, 1); return p } }
}
