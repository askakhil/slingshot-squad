import Foundation
import simd

/// Turns where you look and how far you pull into a shot. Angles are radians; yaw 0 looks towards -z, positive is right.
struct Slingshot {
    var power = LaunchPower(minSpeed: 6, maxSpeed: 26)
    var lift: Float = 0.10          // shots leave slightly upwards
    var steer: Float = 0.45         // how far a sideways pull turns the shot
    var smallestPull: Float = 0.08  // less than this and letting go cancels

    static func direction(yaw: Float, pitch: Float) -> SIMD3<Float> { [sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)] }

    /// `drag` is how far the pouch was pulled: x right, y towards you, where 1 is a full pull.
    func pull(_ drag: SIMD2<Float>) -> Float { min(simd_length(SIMD2(drag.x, max(drag.y, 0))), 1) }

    /// Nil when the pull is too small to count.
    func velocity(yaw: Float, pitch: Float, drag: SIMD2<Float>) -> SIMD3<Float>? {
        let p = pull(drag); guard p >= smallestPull else { return nil }
        let side = min(max(drag.x, -1), 1)
        return Slingshot.direction(yaw: yaw - side * steer, pitch: pitch + lift) * power.speed(trigger: p)
    }

    /// Where the shot will be at equal steps of time, ignoring anything in the way.
    static func path(from start: SIMD3<Float>, velocity v: SIMD3<Float>, step: Float, count: Int, gravity: Float = 9.81) -> [SIMD3<Float>] {
        guard count > 0 else { return [] }
        return (1...count).map { let t = Float($0) * step; return start + v * t - [0, 0.5 * gravity * t * t, 0] }
    }
}

/// One go at a tower: how many shots are left and how many pieces are down.
struct Round: Equatable {
    enum State: Equatable { case playing, won, lost }
    let shots: Int, pieces: Int, par: Int // par is the most shots that still earns three stars
    private(set) var used = 0
    private(set) var down = 0
    private(set) var state = State.playing

    init(shots: Int = 5, pieces: Int, par: Int = 2) { self.shots = shots; self.pieces = pieces; self.par = par }
    init(_ t: Tower) { self.init(shots: t.shots.count, pieces: t.goal, par: t.par) }
    var left: Int { shots - used }
    var stars: Int { state != .won ? 0 : used <= par ? 3 : used == par + 1 ? 2 : 1 }

    mutating func fire() -> Bool { guard state == .playing, left > 0 else { return false }; used += 1; return true }

    /// Call as things fall. `settled` is true once nothing is moving any more, which is when the last shot can lose.
    mutating func update(down now: Int, settled: Bool) {
        guard state == .playing else { return }
        down = max(down, min(now, pieces))
        if down == pieces { state = .won } else if left == 0 && settled { state = .lost }
    }

    /// A piece is down once it has dropped, tipped over or been pushed clear of where it stood.
    static func isDown(start: SIMD3<Float>, now: SIMD3<Float>, tipped: Bool = false) -> Bool {
        tipped || start.y - now.y > 0.25 || simd_length(SIMD2(now.x - start.x, now.z - start.z)) > 0.6
    }
}
