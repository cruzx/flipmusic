import CoreHaptics
import MetalKit

/// One transparent drawable for the capture, faceted grains, fine dust and edge bloom.
final class RecordDustRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var hapticEngine: CHHapticEngine?
    private static let pulseDuration = 1.5
    private var beamPulse: CHHapticPattern?
    private var pulsePlayer: CHHapticPatternPlayer?
    private var texture: MTLTexture?
    private var stage = SIMD4<Float>.zero
    private var tint = SIMD4<Float>(repeating: 1)
    private var started: CFTimeInterval = 0

    init?(device: MTLDevice?) {
        guard let device, let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "recordDustVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "recordDustFragment")
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.sourceAlphaBlendFactor = .one
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
        super.init()
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics,
           let engine = try? CHHapticEngine() {
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            hapticEngine = engine
            var events: [CHHapticEvent] = []
            var time = 0.0
            while time < Self.pulseDuration {
                let progress = Float(time / Self.pulseDuration)
                let release = min(1, Float((Self.pulseDuration - time) / 0.16))
                events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                    .init(parameterID: .hapticIntensity, value: (0.16 + 0.16 * progress) * release),
                    .init(parameterID: .hapticSharpness, value: 0.28 + 0.29 * progress)
                ], relativeTime: time))
                time += 0.040 - 0.018 * Double(progress)
            }
            beamPulse = try? CHHapticPattern(events: events, parameters: [])
        }
    }

    func show(_ image: CGImage, in host: UIView, source: CGRect, color: UIColor) -> Bool {
        guard let capture = try? MTKTextureLoader(device: device).newTexture(cgImage: image,
            options: [.SRGB: false, .origin: MTKTextureLoader.Origin.topLeft.rawValue]) else { return false }
        texture = capture
        stage = SIMD4(Float(source.minX), Float(source.minY), Float(source.width), Float(source.height))
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1
        color.getRed(&r, green: &g, blue: &b, alpha: nil)
        tint = SIMD4(Float(r), Float(g), Float(b), 1)
        let canvas = MTKView(frame: host.bounds, device: device)
        canvas.isOpaque = false
        canvas.backgroundColor = .clear
        canvas.layer.isOpaque = false
        canvas.clearColor = MTLClearColorMake(0, 0, 0, 0)
        canvas.isUserInteractionEnabled = false
        canvas.preferredFramesPerSecond = 60
        canvas.delegate = self
        host.addSubview(canvas)
        started = CACurrentMediaTime()
        canvas.draw()
        if let engine = hapticEngine, let pattern = beamPulse {
            let origin = started
            engine.start { [weak self] error in
                DispatchQueue.main.async {
                    let elapsed = CACurrentMediaTime() - origin
                    guard error == nil, let self, self.started == origin, elapsed < Self.pulseDuration,
                          UIApplication.shared.applicationState == .active,
                          let player = try? engine.makeAdvancedPlayer(with: pattern) else { return }
                    self.pulsePlayer = player
                    try? player.seek(toOffset: elapsed)
                    try? player.start(atTime: CHHapticTimeImmediate)
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.55) {
            canvas.isPaused = true
            canvas.delegate = nil
            canvas.removeFromSuperview()
            self.pulsePlayer = nil
            self.texture = nil
        }
        return true
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let texture, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let command = queue.makeCommandBuffer(), let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = (stage, SIMD4(Float(view.bounds.width), Float(view.bounds.height),
                                     Float(CACurrentMediaTime() - started), Float(started.truncatingRemainder(dividingBy: 997))), tint)
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
        encoder.setVertexTexture(texture, index: 0)
        encoder.setFragmentTexture(texture, index: 0)
        for mode: UInt32 in 0..<4 {
            var kind = mode
            encoder.setVertexBytes(&kind, length: 4, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                   instanceCount: mode == 1 ? 960 : (mode == 2 ? 480 : 1))
        }
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
    }
}
