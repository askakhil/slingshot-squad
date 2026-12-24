#if os(macOS)
import AppKit
import Metal
import XCTest
@testable import SlingshotSquad

/// Plays the real game off screen: the tower must stand by itself, and a mouse drag must fire and knock pieces down.
@MainActor
final class SiegeTests: XCTestCase {
    func testTowerStandsThenADragKnocksItDown() async throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice()), game = try await Siege(device: device)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 320, height: 200, mipmapped: false); d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private
        let picture = try XCTUnwrap(device.makeTexture(descriptor: d))
        func play(_ frames: Int) async throws { for _ in 0..<frames { await (try game.draw(to: picture, dt: 1 / 60)).completed() } }

        try await play(120)
        XCTAssertEqual(game.round.down, 0, "the tower should stand on its own")

        let surface = SiegeSurface(game: game); surface.isPaused = true
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 552), styleMask: .borderless, backing: .buffered, defer: true); window.contentView = surface
        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, fromTop y: CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 552 - y), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }
        surface.mouseMoved(with: try mouse(.mouseMoved, 450, fromTop: 293)); surface.mouseDown(with: try mouse(.leftMouseDown, 450, fromTop: 293))
        surface.mouseDragged(with: try mouse(.leftMouseDragged, 450, fromTop: 461))
        XCTAssertEqual(game.pull, 0.8, accuracy: 0.02)
        surface.mouseUp(with: try mouse(.leftMouseUp, 450, fromTop: 461))
        XCTAssertEqual(game.round.used, 1); XCTAssertEqual(game.pull, 0)

        try await play(240)
        XCTAssertGreaterThan(game.round.down, 3, "hitting the red drum should bring the top down")
        game.restart(); try await play(60)
        XCTAssertEqual(game.round.down, 0); XCTAssertEqual(game.round.left, 5)
    }
}
#endif
