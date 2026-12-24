import CoreGraphics
import Foundation
import RealityKit
import simd

/// Makes the game's textures from maths, so no picture files are needed.
enum Paint {
    static func hash(_ x: Int, _ y: Int, _ s: Int = 0) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ s &* 974634777)
        h = (h ^ (h >> 13)) &* 1274126177
        return Float((h ^ (h >> 16)) & 0xffff) / 65535
    }

    /// Smooth noise that repeats every `period` cells, so tiles have no seams.
    static func noise(_ x: Float, _ y: Float, period: Int, seed: Int = 0) -> Float {
        let xi = Int(x.rounded(.down)), yi = Int(y.rounded(.down))
        let f = SIMD2(x - Float(xi), y - Float(yi)), u = f * f * (3 - 2 * f)
        func h(_ a: Int, _ b: Int) -> Float { hash(((a % period) + period) % period, ((b % period) + period) % period, seed) }
        let a = h(xi, yi), b = h(xi + 1, yi), c = h(xi, yi + 1), d = h(xi + 1, yi + 1)
        return a + (b - a) * u.x + (c - a) * u.y + (a - b - c + d) * u.x * u.y
    }

    static func clouds(_ x: Float, _ y: Float, period: Int, octaves: Int = 5, seed: Int = 0) -> Float {
        var sum: Float = 0, amp: Float = 0.5, k = 1
        for o in 0..<octaves { sum += amp * noise(x * Float(k), y * Float(k), period: period * k, seed: seed + o); amp *= 0.5; k *= 2 }
        return sum
    }

    static func image(_ w: Int, _ h: Int, _ f: (Float, Float) -> SIMD4<Float>) -> CGImage {
        var px = [UInt8](repeating: 255, count: w * h * 4)
        px.withUnsafeMutableBufferPointer { p in
            nonisolated(unsafe) let out = p.baseAddress!
            withoutActuallyEscaping(f) { g in
                nonisolated(unsafe) let g = g
                DispatchQueue.concurrentPerform(iterations: h) { y in
                    for x in 0..<w {
                        let c = simd_clamp(g((Float(x) + 0.5) / Float(w), (Float(y) + 0.5) / Float(h)), .zero, .one) * 255
                        let i = (y * w + x) * 4
                        out[i] = UInt8(c.x); out[i + 1] = UInt8(c.y); out[i + 2] = UInt8(c.z); out[i + 3] = UInt8(c.w)
                    }
                }
            }
        }
        let data = CGDataProvider(data: Data(px) as CFData)!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    @MainActor static func texture(_ w: Int, _ h: Int, _ use: TextureResource.Semantic, _ f: (Float, Float) -> SIMD4<Float>) -> TextureResource {
        try! TextureResource(image: image(w, h, f), options: .init(semantic: use, mipmapsMode: .allocateAndGenerateAll))
    }

    /// Turns a height function into a normal map.
    @MainActor static func normals(_ n: Int, strength: Float, _ height: @escaping (Float, Float) -> Float) -> TextureResource {
        let e = 1 / Float(n)
        return texture(n, n, .normal) { u, v in
            let d = SIMD3((height(u - e, v) - height(u + e, v)) * strength, (height(u, v + e) - height(u, v - e)) * strength, 1)
            let q = simd_normalize(d) * 0.5 + 0.5
            return SIMD4(q, 1)
        }
    }
}

func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * min(max(t, 0), 1) }
func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
