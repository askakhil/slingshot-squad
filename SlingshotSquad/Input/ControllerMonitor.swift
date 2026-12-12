import GameController
import Observation

@MainActor
@Observable
final class ControllerMonitor {
    enum MotionSource: String {
        case none = "No motion"
        case attitude = "Attitude"
        case gravity = "Gravity"
        case acceleration = "Raw acceleration"
    }

    struct Reading {
        var tilt: Tilt = .zero
        var motionSource: MotionSource = .none
        var acceleration: (x: Double, y: Double, z: Double) = (0, 0, 0)
        var rotationRate: (x: Double, y: Double, z: Double) = (0, 0, 0)
        var leftTrigger: Float = 0
        var rightTrigger: Float = 0
        var leftStick: (x: Float, y: Float) = (0, 0)
        var rightStick: (x: Float, y: Float) = (0, 0)
        var pressed: [String] = []
    }

    private(set) var controllerName: String?
    private(set) var isDualSense = false
    private(set) var batteryLevel: Float?
    private(set) var reading = Reading()
    private(set) var updatesPerSecond = 0

    private var controller: GCController?
    private var pollTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var tickCount = 0
    private var tickWindowStart = Date()

    func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.attachFirstController() }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.attachFirstController() }
        })
        GCController.startWirelessControllerDiscovery()
        attachFirstController()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.poll()
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        GCController.stopWirelessControllerDiscovery()
    }

    private func attachFirstController() {
        let next = GCController.controllers().first { $0.extendedGamepad != nil }
        controller = next
        controllerName = next.map { $0.vendorName ?? $0.productCategory }
        isDualSense = next?.extendedGamepad is GCDualSenseGamepad
        if let motion = next?.motion, motion.sensorsRequireManualActivation {
            motion.sensorsActive = true
        }
        if next == nil { reading = Reading() }
    }

    private func poll() {
        guard let controller, let pad = controller.extendedGamepad else {
            updatesPerSecond = 0
            return
        }
        var r = Reading()
        r.leftTrigger = pad.leftTrigger.value
        r.rightTrigger = pad.rightTrigger.value
        r.leftStick = (pad.leftThumbstick.xAxis.value, pad.leftThumbstick.yAxis.value)
        r.rightStick = (pad.rightThumbstick.xAxis.value, pad.rightThumbstick.yAxis.value)
        r.pressed = pad.allButtons
            .filter { $0.isPressed }
            .map { $0.localizedName ?? "?" }
            .sorted()

        if let motion = controller.motion {
            let a = motion.acceleration
            r.acceleration = (a.x, a.y, a.z)
            if motion.hasRotationRate {
                let w = motion.rotationRate
                r.rotationRate = (w.x, w.y, w.z)
            }
            if motion.hasAttitude {
                let q = motion.attitude
                r.tilt = Tilt(quaternionX: q.x, y: q.y, z: q.z, w: q.w)
                r.motionSource = .attitude
            } else if motion.hasGravityAndUserAcceleration, let t = Tilt(gravityX: motion.gravity.x, y: motion.gravity.y, z: motion.gravity.z) {
                r.tilt = t
                r.motionSource = .gravity
            } else if let t = Tilt(gravityX: a.x, y: a.y, z: a.z) {
                r.tilt = t
                r.motionSource = .acceleration
            }
        }
        reading = r
        batteryLevel = controller.battery?.batteryLevel

        tickCount += 1
        let elapsed = Date().timeIntervalSince(tickWindowStart)
        if elapsed >= 1 {
            updatesPerSecond = Int(Double(tickCount) / elapsed)
            tickCount = 0
            tickWindowStart = Date()
        }
    }
}
