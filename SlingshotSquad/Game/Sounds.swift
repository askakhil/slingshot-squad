import AVFoundation

/// Every sound is worked out from sums when the game opens, so there are no sound files.
@MainActor
final class Sounds {
    enum Name: CaseIterable { case jump, puff, land, spring, spark, ember, stomp, hurt, splash, lamp, crumble, bump, won, snap, boom, knock }
    private let engine = AVAudioEngine(), format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var players: [AVAudioPlayerNode] = [], clips: [Name: AVAudioPCMBuffer] = [:], next = 0, chain = 0, lastSpark = Date.distantPast, sparkClips: [AVAudioPCMBuffer] = []
    private(set) var on = false
    static let volumeKey = "soundVolume"

    func start() {
        guard !on else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers); try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        for n in Name.allCases { clips[n] = clip(Sounds.wave(n)) }
        sparkClips = (0..<8).map { clip(Sounds.wave(.spark, step: $0)) } // sparks picked up in a row climb a scale
        for _ in 0..<8 { let p = AVAudioPlayerNode(); engine.attach(p); engine.connect(p, to: engine.mainMixerNode, format: format); players.append(p) }
                do { try engine.start(); players.forEach { $0.play() }; on = true } catch { players = [] }
    }

    func stop() { engine.stop(); on = false; players.forEach(engine.detach); players = [] }

    func play(_ n: Name) {
        guard on, engine.isRunning, var c = clips[n] else { return }
        engine.mainMixerNode.outputVolume = UserDefaults.standard.object(forKey: Sounds.volumeKey) as? Float ?? 0.6
        if n == .spark { chain = Date().timeIntervalSince(lastSpark) < 1.1 ? min(chain + 1, 7) : 0; lastSpark = Date(); c = sparkClips[chain] }
        players[next].scheduleBuffer(c, at: nil, options: .interrupts); next = (next + 1) % players.count
    }

    private func clip(_ w: [Float]) -> AVAudioPCMBuffer { let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(w.count))!; b.frameLength = AVAudioFrameCount(w.count); for i in w.indices { b.floatChannelData![0][i] = w[i] }; return b }

    nonisolated static func wave(_ n: Name, step: Int = 0) -> [Float] {
        let rate: Float = 44100; var seed: UInt32 = 7
        func noise() -> Float { seed = seed &* 1664525 &+ 1013904223; return Float(seed >> 8) / Float(1 << 24) * 2 - 1 }
        func tone(_ length: Float, _ pitch: (Float) -> Float, _ level: (Float) -> Float, bright: Float = 0.2, grit: Float = 0) -> [Float] {
            var phase: Float = 0, low: Float = 0
            return (0..<Int(length * rate)).map { i in let t = Float(i) / rate; phase += pitch(t) / rate; phase -= phase.rounded(.down); let a = 2 * Float.pi * phase; low += (noise() - low) * 0.18
                let s = (sin(a) + bright * sin(2 * a) + bright * 0.5 * sin(3 * a)) / (1 + bright * 1.5); return (s * (1 - grit) + low * 2 * grit) * level(t) * min(t * 400, 1) * min((length - t) * 200, 1) * 0.7 }
        }
        func notes(_ hz: [Float], every: Float, ring: Float, bright: Float = 0.3) -> [Float] { var out = [Float](repeating: 0, count: Int((every * Float(hz.count) + ring) * rate)); for (k, f) in hz.enumerated() { let w = tone(ring, { _ in f }, { exp(-$0 * 5 / ring) }, bright: bright), at = Int(Float(k) * every * rate); for i in w.indices where at + i < out.count { out[at + i] += w[i] * 0.6 } }; return out }
        let scale: [Float] = [0, 2, 4, 7, 9, 12, 14, 16]
        switch n {
        case .jump: return tone(0.20, { 300 + 1500 * $0 }, { exp(-$0 * 11) * 0.7 }, bright: 0.35)
        case .puff: return tone(0.24, { 430 + 1900 * $0 }, { exp(-$0 * 10) * 0.7 }, bright: 0.2, grit: 0.35)
        case .land: return tone(0.12, { 130 - 400 * $0 }, { exp(-$0 * 30) }, grit: 0.55)
        case .spring: return tone(0.50, { 200 + 1100 * $0 + 60 * sin($0 * 90) }, { exp(-$0 * 5.5) * 0.8 }, bright: 0.5)
        case .spark: let f = 880 * pow(2, scale[min(step, 7)] / 12); return notes([f, f * 1.5], every: 0.055, ring: 0.28)
        case .ember: return notes([523, 659, 784, 1047, 1319], every: 0.075, ring: 0.6)
        case .stomp: return tone(0.22, { max(420 - 1700 * $0, 70) }, { exp(-$0 * 13) }, bright: 0.6, grit: 0.3)
        case .hurt: return tone(0.38, { 500 - 800 * $0 + 40 * sin($0 * 120) }, { exp(-$0 * 6) * 0.8 }, bright: 0.7)
        case .splash: return tone(0.55, { _ in 90 }, { exp(-$0 * 6) }, grit: 0.95)
        case .lamp: return notes([392, 523, 659], every: 0.10, ring: 0.7)
        case .crumble: return tone(0.45, { _ in 70 }, { (0.6 + 0.4 * sin($0 * 130)) * exp(-$0 * 4) }, grit: 0.8)
        case .bump: return tone(0.10, { _ in 190 }, { exp(-$0 * 26) }, bright: 0.8, grit: 0.2) + notes([1047, 1319, 1568], every: 0.05, ring: 0.3)
        case .snap: return tone(0.18, { 240 - 700 * $0 }, { exp(-$0 * 20) }, bright: 0.9, grit: 0.35)
        case .boom: return tone(1.1, { max(95 - 60 * $0, 34) }, { exp(-$0 * 4) }, bright: 0.4, grit: 0.72)
        case .knock: return tone(0.14, { 210 - 500 * $0 }, { exp(-$0 * 28) }, bright: 0.7, grit: 0.3)
        case .won: return notes([392, 523, 659, 784, 659, 784, 1047, 1319], every: 0.14, ring: 1.3)
        }
    }
}
