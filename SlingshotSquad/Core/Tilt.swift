import Foundation

struct Tilt: Equatable {
    var pitch: Double
    var roll: Double

    static let zero = Tilt(pitch: 0, roll: 0)

    init(pitch: Double, roll: Double) {
        self.pitch = pitch
        self.roll = roll
    }

    init?(gravityX x: Double, y: Double, z: Double) {
        guard (x * x + y * y + z * z) > 1e-6 else { return nil }
        pitch = atan2(-y, hypot(x, z)) * 180 / .pi
        roll = atan2(x, hypot(y, z)) * 180 / .pi
    }

    init(quaternionX x: Double, y: Double, z: Double, w: Double) {
        let sinPitch = max(-1, min(1, 2 * (w * x - y * z)))
        pitch = asin(sinPitch) * 180 / .pi
        roll = atan2(2 * (w * y + x * z), 1 - 2 * (x * x + y * y)) * 180 / .pi
    }
}
