import CoreHaptics
import GameController

/// Plays a `Feel` on the phone, and on a controller if one is connected (a DualSense also gets stiff triggers).
@MainActor
final class Haptics {
    static let shared = Haptics()
    static let strengthKey = "hapticStrength"
    private var phone: CHHapticEngine?, pad: CHHapticEngine?, padOwner: ObjectIdentifier?

    /// 0 is off, 1 is as strong as the hardware goes.
    var strength: Float { UserDefaults.standard.object(forKey: Haptics.strengthKey) as? Float ?? 0.8 }

    func play(_ f: Feel) {
        let pulses = f.scaled(by: strength); guard !pulses.isEmpty else { return }
        if phone == nil && CHHapticEngine.capabilitiesForHardware().supportsHaptics { phone = try? CHHapticEngine(); phone.map(prepare) }
        let c = GCController.current; if padOwner != c.map(ObjectIdentifier.init) { padOwner = c.map(ObjectIdentifier.init); pad = c?.haptics?.createEngine(withLocality: .default); pad.map(prepare) }
        guard phone != nil || pad != nil else { return }
        let events = pulses.map { p in CHHapticEvent(eventType: p.lasts > 0 ? .hapticContinuous : .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: p.strength), .init(parameterID: .hapticSharpness, value: p.sharpness)], relativeTime: p.at, duration: p.lasts) }
        guard let pattern = try? CHHapticPattern(events: events, parameters: []) else { return }
        for e in (pad != nil ? [pad] : [phone]) { guard let e, (try? e.start()) != nil else { continue }; try? e.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate) } // the controller, if you're holding one, otherwise the phone
    }

    private func prepare(_ e: CHHapticEngine) { e.playsHapticsOnly = true; e.isAutoShutdownEnabled = true; e.resetHandler = { [weak e] in try? e?.start() } }

    /// The right trigger pushes back like a stretched band. `pull` nil lets it go loose.
    func trigger(pull: Float?) {
        guard let t = (GCController.current?.extendedGamepad as? GCDualSenseGamepad)?.rightTrigger else { return }
        if let pull, strength > 0 { t.setModeFeedbackWithStartPosition(0.05, resistiveStrength: min((0.25 + 0.75 * pull) * strength, 1)) } else { t.setModeOff() }
    }
}
