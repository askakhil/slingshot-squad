#if os(macOS)
import AppKit
import Metal
import simd
import XCTest
@testable import SlingshotSquad

@MainActor
final class WickTests: XCTestCase {
    func testWinningIsRememberedAndTheNextLighthouseOpens() async throws {
        let game = try await WickGame(device: nil); game.progress = Progress(nil); var guide = Guide(game.level), n = 0; game.autopilot = { guide.next($0) }
        while !game.climb.won && n < 9000 { game.advance(1 / 60, forward: [0, -1], view: .init(angle: 0, axis: [0, 1, 0])); n += 1 }
        XCTAssertTrue(game.hud.won); XCTAssertNotNil(game.progress.best(.wick, 0)); XCTAssertTrue(game.progress.isOpen(.wick, 1)); let place = game.root.children.count
        game.autopilot = nil; try await game.open(1); XCTAssertEqual(game.index, 1); XCTAssertFalse(game.hud.won); XCTAssertEqual(game.root.children.count, place, "the old lighthouse should be gone")
    }

    func testKeysMoveWickAndRestartPutsHimBack() async throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice()), game = try await WickGame(device: device)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 320, height: 200, mipmapped: false); d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private
        let picture = try XCTUnwrap(device.makeTexture(descriptor: d))
        func play(_ frames: Int) async throws { for _ in 0..<frames { await (try game.draw(to: picture, dt: 1 / 60))?.completed() } }
        let surface = WickSurface(game: game); surface.isPaused = true
        func press(_ type: NSEvent.EventType, _ letters: String, _ code: UInt16) throws -> NSEvent { try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: letters, charactersIgnoringModifiers: letters, isARepeat: false, keyCode: code)) }

        try await play(30); let start = game.climb.place
        surface.keyDown(with: try press(.keyDown, "d", 2)); try await play(30); surface.keyUp(with: try press(.keyUp, "d", 2))
        XCTAssertGreaterThan(game.climb.place.x - start.x, 1.2, "D should run to the right of the screen")
        try await play(20); surface.keyDown(with: try press(.keyDown, " ", 49)); try await play(12); XCTAssertGreaterThan(game.climb.place.y, 1); surface.keyUp(with: try press(.keyUp, " ", 49))
        surface.keyDown(with: try press(.keyDown, "", 126)); try await play(20); XCTAssertEqual(game.keys, ["w"]); surface.keyUp(with: try press(.keyUp, "", 126))
        game.restart(); try await play(5); XCTAssertEqual(simd_distance(game.climb.place, start), 0, accuracy: 0.05); XCTAssertEqual(game.hud.sparks, 0)
    }

    func testEverySoundCanBeHeardAndNeverClips() {
        for n in Sounds.Name.allCases { let w = Sounds.wave(n), loud = w.map(abs).max() ?? 0; XCTAssertGreaterThan(loud, 0.1, "\(n)"); XCTAssertLessThanOrEqual(loud, 1, "\(n)"); XCTAssertLessThan(abs(w.last ?? 1), 0.02, "\(n) ends with a click") }
    }
}
#endif
