#if os(macOS)
import AppKit
import Metal
import XCTest
@testable import SlingshotSquad

/// Plays the real game off screen: the tower must stand by itself, and a mouse drag must fire and knock pieces down.
@MainActor
final class SiegeTests: XCTestCase {
    func testTowerStandsThenADragKnocksItDown() async throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice()), game = try await Siege(device: device); game.progress = Progress(nil)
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

    func testEarlyTowersCanBeWon() async throws { try await win([0, 1, 2]) }
    func testLateTowersCanBeWon() async throws { try await win([3, 4, 5]) }

    /// Every tower must stand by itself and fall to a decent shot, and winning must open the next.
    private func win(_ towers: [Int]) async throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice()), game = try await Siege(device: device); game.progress = Progress(nil)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 160, height: 100, mipmapped: false); d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private; let picture = try XCTUnwrap(device.makeTexture(descriptor: d))
        func play(_ frames: Int) async throws { for _ in 0..<frames { await (try game.draw(to: picture, dt: 1 / 60)).completed() } }
        for i in towers {
            var won = false
            for go in 0..<3 where !won { // a good player may need another go
                game.open(i); try await play(90); XCTAssertEqual(game.standing.count, game.tower.parts.count, "\(game.tower.name) should stand on its own"); var shot = go
                while game.round.state == .playing {
                    guard game.round.left > 0 else { try await play(30); continue }
                    let t = Marksman.target(game.standing, shot: shot) + (go == 0 ? .zero : [0.12, 0.08, 0]), a = Marksman.aim(at: t, eye: Siege.eye); var wait = 0
                    while wait < 600 && !Marksman.clear(t, of: game.gate, eye: Siege.eye) { try await play(1); wait += 1 }
                    game.aim(x: a.x, y: a.y); game.stretch([0, 1]); try await play(2); game.release(); try await play(200); shot += 1
                }
                won = game.round.state == .won
            }
            XCTAssertTrue(won, game.tower.name); XCTAssertTrue(game.progress.isOpen(.siege, i + 1))
        }
    }
}
#endif
