import Metal
import MetalPerformanceShaders

/// The film look, applied to each finished picture: glow around bright things, then a filmic curve, slight vignette and grain.
final class Look {
    private let queue: MTLCommandQueue, bright: MTLComputePipelineState, finish: MTLComputePipelineState, device: MTLDevice
    private var small: [String: [MTLTexture]] = [:]
    var exposure: Float = 1.0, glow: Float = 1.0

    init(device: MTLDevice) throws {
        self.device = device; queue = device.makeCommandQueue()!
        let lib = try device.makeLibrary(source: Look.source, options: nil)
        bright = try device.makeComputePipelineState(function: lib.makeFunction(name: "brightPart")!)
        finish = try device.makeComputePipelineState(function: lib.makeFunction(name: "finishPicture")!)
    }

    func apply(_ input: MTLTexture, to output: MTLTexture, time: Float, after event: MTLSharedEvent? = nil, value: UInt64 = 0, present: MTLDrawable? = nil, finished: (@Sendable () -> Void)? = nil) -> MTLCommandBuffer {
        let b = queue.makeCommandBuffer()!; if let event { b.encodeWaitForEvent(event, value: value) }
        let w = input.width / 4, h = input.height / 4, key = "\(w)x\(h)"
        if small[key] == nil { small[key] = (0..<3).map { _ in let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false); d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private; return device.makeTexture(descriptor: d)! } }
        let t = small[key]!; var args = SIMD4<Float>(exposure, time, glow, 0)
        func run(_ p: MTLComputePipelineState, _ tex: [MTLTexture], _ size: MTLTexture) { let e = b.makeComputeCommandEncoder()!; e.setComputePipelineState(p); for (i, x) in tex.enumerated() { e.setTexture(x, index: i) }; e.setBytes(&args, length: 16, index: 0); e.dispatchThreads(MTLSize(width: size.width, height: size.height, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1)); e.endEncoding() }
        run(bright, [input, t[0]], t[0])
        MPSImageGaussianBlur(device: device, sigma: 4).encode(commandBuffer: b, sourceTexture: t[0], destinationTexture: t[1])
        MPSImageGaussianBlur(device: device, sigma: 22).encode(commandBuffer: b, sourceTexture: t[0], destinationTexture: t[2])
        run(finish, [input, t[1], t[2], output], output)
        if let present { b.present(present) }; if let finished { b.addCompletedHandler { _ in finished() } }; b.commit(); return b
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    constexpr sampler lin(filter::linear, address::clamp_to_edge);
    kernel void brightPart(texture2d<float> in [[texture(0)]], texture2d<float, access::write> out [[texture(1)]], uint2 p [[thread_position_in_grid]]) {
      float2 px = 1.0 / float2(in.get_width(), in.get_height()), u = (float2(p) + 0.5) * 4.0 * px; float3 c = 0;
      for (int y = -1; y <= 1; y += 2) for (int x = -1; x <= 1; x += 2) { float3 s = min(in.sample(lin, u + float2(x, y) * px).rgb, 12.0); c += s; }
      c *= 0.25; float l = max(c.r, max(c.g, c.b)); out.write(float4(c * smoothstep(0.8, 1.7, l), 1), p);
    }
    float3 agx(float3 v) {
      const float3x3 i = float3x3(0.842479062, 0.0423282422, 0.0423756549, 0.0784336, 0.878468636, 0.0784336, 0.0792237451, 0.0791661274, 0.879142974);
      const float3x3 o = float3x3(1.196879005, -0.0528968518, -0.0529716355, -0.0980208811, 1.15190313, -0.0980434501, -0.0990297441, -0.0989611768, 1.151073673);
      float3 x = saturate((log2(max(i * v, 1e-10)) + 12.47393) / 16.5), a = x * x, b = a * a;
      float3 r = 15.5 * b * a - 40.14 * b * x + 31.96 * b - 6.868 * a * x + 0.4298 * a + 0.1191 * x - 0.00232;
      r = pow(max(r, 0.0), 1.22); float l = dot(r, float3(0.2126, 0.7152, 0.0722)); r = l + 1.28 * (r - l); return saturate(o * r);
    }
    kernel void finishPicture(texture2d<float> in [[texture(0)]], texture2d<float> near [[texture(1)]], texture2d<float> far [[texture(2)]], texture2d<float, access::write> out [[texture(3)]], constant float4 &k [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
      float2 u = (float2(p) + 0.5) / float2(in.get_width(), in.get_height()); float3 c = in.read(p).rgb;
      c += (near.sample(lin, u).rgb * 0.28 + far.sample(lin, u).rgb * 0.30) * k.z; float2 d = u - 0.5; c *= k.x * (1.0 - 0.55 * dot(d, d));
      c = agx(c); float g = fract(sin(dot(float2(p) + k.y * 61.0, float2(12.9898, 78.233))) * 43758.5453) - 0.5; out.write(float4(c + g * 0.014, 1), p);
    }
    """
}
