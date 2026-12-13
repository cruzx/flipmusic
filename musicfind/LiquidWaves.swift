import SwiftUI
import QuartzCore

// Each impulse carries the finger's momentum after it leaves the surface.
final class InkTouch {
    private struct Impulse {
        var position: SIMD2<Float>
        var velocity: SIMD2<Float>
        var time: Double
    }
    private var history: [Impulse] = []
    private let lifetime: Double = 4.0

    func stir(_ point: CGPoint, in size: CGSize) {
        guard CGRect(origin: .zero, size: size).contains(point) else { return }
        let now = CACurrentMediaTime()
        let p = SIMD2(Float(point.x/size.width), Float(point.y/size.height))
        var velocity = SIMD2<Float>.zero
        if let last = history.last, now - last.time < 0.15 {
            let delta = p - last.position
            let dt = Float(max(now - last.time, 0.008))
            let speed = hypot(delta.x, delta.y)/dt
            velocity = last.velocity*0.55 + delta*(0.45/dt/max(1, speed/1.6))
            // Keep the head live while spacing the older samples along the stroke.
            if history.count > 1 && now - history[history.count-2].time < 0.15 {
                history.removeLast()
            }
        }
        history.append(Impulse(position:p, velocity:velocity, time:now))
        if history.count > 8 { history.removeFirst() }
    }

    func field(_ now: Double, reduced: Bool) -> [Float] {
        var data: [Float] = []
        if !reduced, let latest = history.last, now - latest.time < lifetime {
            data.reserveCapacity(history.count * 5)
            for impulse in history.reversed() {
                let age = Float(now - impulse.time)
                guard age < Float(lifetime) else { break }
                let drift = impulse.velocity * (0.085 * (1-exp(-age*2.4)))
                let center = impulse.position + drift
                data += [center.x, center.y - age*0.018, impulse.velocity.x, impulse.velocity.y, age]
            }
        }
        return data.isEmpty ? [0] : data
    }
}

struct InkMotion {
    let gravity: SIMD3<Double>
    let rotation: SIMD2<Double>
}

// Keep the initial orientation even when card parallax recenters at rest.
final class InkInertia {
    private var neutral: SIMD3<Double>?
    private var offset = SIMD2<Double>.zero
    private var velocity = SIMD2<Double>.zero
    private var last = -1.0

    func sample(_ motion: InkMotion?, at now: Double) -> CGSize {
        let elapsed = now-last
        last = now
        if elapsed > 0.5 || motion == nil {
            neutral = motion?.gravity
            velocity = .zero
            offset = .zero
        }
        guard let motion, let base = neutral else { return .zero }
        let g = motion.gravity
        let slope = SIMD2(g.x-base.x, g.y*base.z-g.z*base.y)
        let drive = slope*2.8 + motion.rotation*0.09
        let target = SIMD2(tanh(drive.x), tanh(drive.y))
        let dt = min(0.05, max(0,elapsed))
        velocity += ((target-offset)*65 - velocity*11)*dt
        offset += velocity*dt
        return CGSize(width:offset.x,height:offset.y)
    }
}

struct LiquidWaves: View {
    let touch: InkTouch
    var economy = false
    var thermal: ProcessInfo.ThermalState = .nominal
    var tint: Color = .indigo
    var style: Int = 0
    var motion: () -> InkMotion? = { nil }
    @State private var inertia = InkInertia()
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var start = CACurrentMediaTime()

    var body: some View {
        GeometryReader { geo in
            let hot = thermal == .serious || thermal == .critical
            let light = economy || thermal == .fair
            let fps: Double = hot ? 12 : light ? 20 : 30
            TimelineView(.animation(minimumInterval: 1.0/fps,
                                    paused: reduced || scene != .active)) { _ in
                let now = CACurrentMediaTime()
                let tilt = inertia.sample(reduced ? nil : motion(), at: now)
                let field = touch.field(now, reduced: reduced)
                let size = geo.size
                let scale: CGFloat = hot ? 0.18 : light ? 0.25 : 1.0/3
                let small = CGSize(width:size.width*scale,height:size.height*scale)
                Rectangle().fill(.white)
                    .colorEffect(ShaderLibrary.liquidInk(.float2(small), .float(reduced ? 0.7 : now-start),
                                                         .float2(tilt), .color(tint), .float(Float(style)), .floatArray(field)))
                    // Blur before upscaling; the shader measures refraction in card points.
                    .frame(width:small.width,height:small.height)
                    .layerEffect(ShaderLibrary.inkGlass(.float2(size), .float(24), .float(Float(scale))),
                                 maxSampleOffset: CGSize(width:16*scale,height:16*scale))
                    .drawingGroup()
                    .scaleEffect(1/scale)
                    .frame(width:size.width,height:size.height)
                    .clipShape(RoundedRectangle(cornerRadius:24,style:.continuous))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if DEBUG
struct InkDemo: View {
    @State private var touch = InkTouch()
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width * 0.89, geo.size.height * 0.69)
            ZStack {
                Color.black
                LiquidWaves(touch:touch)
                Text("WHAT STORY WOULD YOU\nLIKE TO CREATE?")
                    .font(.caption).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                    .position(x:geo.size.width/2,y:geo.size.height*0.10)
                ZStack {
                    LiquidWaves(touch:touch)
                        .frame(width:geo.size.width,height:geo.size.height)
                        .blur(radius:8)
                        .frame(width:side,height:side).clipped()
                        .layerEffect(ShaderLibrary.inkGlass(.float2(side,side),.float(side*0.19),.float(1)),
                                     maxSampleOffset:CGSize(width:16,height:16))
                    Color.white.opacity(0.105)
                    Text("Tell me a magical bedtime\nstory that leaves me\nfeeling calm and inspired")
                        .font(.system(size:side*0.066,weight:.semibold)).multilineTextAlignment(.center)
                        .foregroundStyle(.white).shadow(radius:4)
                    VStack {
                        Image(systemName:"cloud.fill").foregroundStyle(.black).padding(.top,12)
                        Spacer()
                        Button {
                            if !reduced { touch.stir(CGPoint(x:geo.size.width*0.5,y:geo.size.height*0.65),in:geo.size) }
                        } label: {
                            HStack { Text("Start Creating"); Image(systemName:"arrow.right") }
                                .font(.subheadline.weight(.medium)).foregroundStyle(.white)
                                .frame(maxWidth:.infinity,minHeight:48).background(.blue.gradient,in:Capsule())
                        }.padding(side*0.08)
                    }
                }
                .frame(width:side,height:side)
                .clipShape(RoundedRectangle(cornerRadius:side*0.19,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:side*0.19,style:.continuous).stroke(.white.opacity(0.32)))
            }
            .simultaneousGesture(DragGesture(minimumDistance:0).onChanged { value in
                if !reduced { touch.stir(value.location,in:geo.size) }
            })
        }.background(.black)
    }
}
#endif
