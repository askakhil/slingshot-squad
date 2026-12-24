import simd
@testable import SlingshotSquad

/// A scripted player for the slingshot: goes for a drum it can reach, otherwise the thick of what still stands.
enum Marksman {
    /// Screen position to point at so a full pull lands on `t`, allowing for the drop.
    static func aim(at t: SIMD3<Float>, eye: SIMD3<Float>) -> (x: Float, y: Float) {
        var from = eye, pitch: Float = 0, yaw: Float = 0
        for _ in 0..<4 { let d = t - from, flat = simd_length(SIMD2(d.x, d.z)), time = flat / 26; yaw = atan2(d.x, -d.z); pitch = atan2(d.y + 4.905 * time * time, flat) - 0.10; from = eye + Slingshot.direction(yaw: yaw, pitch: pitch) * 0.7 - [0, 0.12, 0] }
        return (0.5 + (yaw - 0.23) / 2.1, 0.5 - (pitch + 0.03) / 0.9)
    }
    static func target(_ standing: [(at: SIMD3<Float>, drum: Bool)], shot: Int) -> SIMD3<Float> {
        let drums = standing.filter(\.drum); if shot < 2, !drums.isEmpty { return drums.max { $0.at.y < $1.at.y }!.at }
        let mid = standing.reduce(SIMD3<Float>.zero) { $0 + $1.at } / Float(max(standing.count, 1)); return standing.min { simd_distance($0.at, mid) < simd_distance($1.at, mid) }?.at ?? mid
    }
    /// Whether sliding steel is out of the line of fire.
    static func clear(_ t: SIMD3<Float>, of gate: SIMD3<Float>?, eye: SIMD3<Float>) -> Bool { guard let gate else { return true }; func yaw(_ p: SIMD3<Float>) -> Float { atan2(p.x - eye.x, eye.z - p.z) }; return abs(yaw(gate) - yaw(t)) > 0.18 }
}
