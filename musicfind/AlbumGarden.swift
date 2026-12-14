import SwiftUI
// Integrate on the existing garden timeline, without publishing extra view updates.
private final class GardenSway {
    private var displacement = SIMD2<Double>.zero
    private var velocity = SIMD2<Double>.zero
    var lag: SIMD2<Double> { SIMD2(tanh(velocity.x * 0.22), tanh(velocity.y * 0.22)) }
    private var last: Double?

    func sample(_ input: SIMD2<Double>, at time: Double) -> SIMD2<Double> {
        let elapsed = time - (last ?? time)
        last = time
        if elapsed < 0 || elapsed > 0.3 || time == 0 {
            displacement = .zero
            velocity = .zero
            return .zero
        }
        let target = SIMD2(tanh(input.x * 1.32), tanh(input.y * 1.32))
        let steps = max(1, Int(ceil(elapsed * 90)))
        let dt = elapsed / Double(steps)
        for _ in 0..<steps {
            velocity += ((target - displacement) * 90 - velocity * 14) * dt
            displacement += velocity * dt
        }
        return displacement
    }
}

// Vote by chroma, so white lettering and black margins do not wash out the petals.
private struct GardenPigment: Hashable {
    let sky: Double
    let glow: Double
    let accent: Double
    let light: Double

    func tone(_ hue: Double, _ saturation: Double, _ brightness: Double) -> Color {
        Color(hue:hue, saturation:saturation, brightness:brightness)
    }

    // Keep bright chartreuse and mint out of the petals, including reflected light.
    private func botanical(_ hue: Double, _ saturation: Double, _ value: Double) -> Color {
        let degrees = hue*360
        if (48...185).contains(degrees) {
            let cool = degrees >= 125
            return tone(cool ? 0.58 : 0.105, min(saturation,0.16), min(value,0.93))
        }
        return tone(hue,saturation,value)
    }

    func reflected(_ i: Int, near: Bool) -> Color {
        let hue = i == 2 || i == 8 ? accent : sky
        return botanical(hue, i == 3 ? 0.18 : near ? 0.28 : 0.32, 0.90)
    }

    func petal(_ i: Int) -> Color {
        switch i {
        case 0: return botanical(glow, 0.26, 0.97)
        case 1: return botanical(glow, 0.21, 0.97)
        case 2, 8: return botanical(sky, 0.23, 0.94)
        case 7: return botanical(accent, 0.27, 0.97)
        case 4: return botanical(accent, 0.34, 0.91)
        case 5, 6, 10: return botanical(accent, 0.32, 0.94)
        case 3: return botanical(glow, 0.14, 0.93)
        default: return botanical(sky, 0.27, 0.95)
        }
    }

    init(artwork: UIImage?, fallback: Color) {
        var votes = [Double](repeating: 0, count: 36)
        var luminance = 0.0
        var weight = 0.0
        if let cg = artwork?.cgImage {
            var pixels = [UInt8](repeating: 0, count: 24*24*4)
            pixels.withUnsafeMutableBytes { bytes in
                guard let ctx = CGContext(data: bytes.baseAddress, width: 24, height: 24,
                    bitsPerComponent: 8, bytesPerRow: 96, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                ctx.interpolationQuality = .medium
                ctx.draw(cg, in: CGRect(x:0,y:0,width:24,height:24))
            }
            for i in stride(from:0,to:pixels.count,by:4) {
                let r = Double(pixels[i]), g = Double(pixels[i+1]), b = Double(pixels[i+2])
                luminance += (0.2126*r+0.7152*g+0.0722*b)/255
                weight += Double(pixels[i+3])/255
                let top = max(r,g,b), delta = top-min(r,g,b)
                guard delta > 20, top > 44 else { continue }
                let sector = top == r ? (g-b)/delta : top == g ? 2+(b-r)/delta : 4+(r-g)/delta
                let index = (Int((sector*6).rounded())+36)%36
                votes[index] += delta
                votes[(index+35)%36] += delta*0.45
                votes[(index+1)%36] += delta*0.45
            }
        }
        // Separate peaks on the colour wheel so one dominant hue cannot
        // occupy all three roles. Derive neighbours for monochrome covers.
        func peak(awayFrom others: [Int]) -> Int? {
            let candidates = votes.indices.filter { i in
                votes[i] > 550 && others.allSatisfy { abs(i-$0) >= 4 && abs(i-$0) <= 32 }
            }
            return candidates.max { votes[$0] < votes[$1] }
        }
        var hue: CGFloat = 0, saturation: CGFloat = 0
        UIColor(fallback).getHue(&hue,saturation:&saturation,brightness:nil,alpha:nil)
        let main = peak(awayFrom:[]) ?? (saturation > 0.12 ? Int(hue*36)%36 : 21)
        let warm = main <= 6 || main >= 32
        let second = peak(awayFrom:[main]) ?? (main + (warm ? 4 : 31))%36
        let third = peak(awayFrom:[main,second]) ?? (main + (warm ? 30 : 5))%36
        sky = Double(main)/36
        glow = Double(second)/36
        accent = Double(third)/36
        light = weight > 0 ? min(1,luminance/weight*1.45) : 0.55
    }
}
@MainActor private final class GardenLayers {
    static let meadow = blades(far:true)
    static let grass = blades(far:false)
    static let glass = weave()

    private static func raster<V: View>(_ view: V, scale: CGFloat = 1) -> UIImage {
        let renderer = ImageRenderer(content:view)
        renderer.scale = scale
        return renderer.uiImage ?? UIImage()
    }

    private static func blades(far: Bool) -> UIImage {
        let field = Canvas { context, _ in
            for i in 0..<(far ? 110 : 68) {
                var blade = context
                let k = CGFloat(i+(far ? 37 : 0))
                let x = CGFloat((i*137)%400)
                blade.translateBy(x:x,y:122)
                blade.rotate(by:.degrees(Double(24*sin(k*2.32))))
                // Leave a quiet pocket behind the elapsed and remaining time labels.
                let edge = min(x,400-x)
                let clearance = min(1,abs(edge-67)/39)
                let h = (30+CGFloat((i*29)%83))*(0.54+0.38*abs(x-200)/200)*(0.26+0.74*clearance)
                blade.opacity = 0.26+0.74*clearance
                let w = 1.6+CGFloat(i%6)*0.73
                let bend = 30*sin(k*1.74)
                let tip = CGPoint(x:bend,y:-h)
                let mid = CGPoint(x:-bend*0.27,y:-h*0.68)
                var leaf = Path()
                leaf.move(to:CGPoint(x:-w*0.45,y:0))
                leaf.addQuadCurve(to:tip,control:CGPoint(x:mid.x-w,y:mid.y))
                leaf.addQuadCurve(to:CGPoint(x:w*0.45,y:0),control:CGPoint(x:mid.x+w,y:mid.y))
                let green = Color(hue:0.30+0.035*sin(Double(k)),saturation:0.57,brightness:0.48+0.13*sin(Double(k)*3))
                blade.fill(leaf,with:.linearGradient(Gradient(colors:[
                    Color(red:0.03,green:0.17,blue:0.13),green,Color(red:0.46,green:0.74,blue:0.36)
                ]),startPoint:.zero,endPoint:tip))
            }
        }.frame(width:400,height:120)
        return raster(field.blur(radius:far ? 6.5 : 2.8),scale:1)
    }

    private static func weave() -> UIImage {
        raster(Canvas { context, _ in
            for y in 0..<8 {
                for x in 0..<8 {
                    let rect = CGRect(x:x*6,y:y*6,width:6,height:6)
                    context.fill(Path(roundedRect:rect.insetBy(dx:0.4,dy:0.4),cornerRadius:1.6),
                                 with:.linearGradient(Gradient(colors:[.white.opacity(0.21),.clear,.black.opacity(0.13)]),startPoint:rect.origin,endPoint:CGPoint(x:rect.maxX,y:rect.maxY)))
                }
            }
        }.frame(width:48,height:48),scale:2)
    }
}

private struct GardenScene: View {
    @Environment(\.displayScale) private var displayScale
    let t: Double
    let size: CGSize
    let pigment: GardenPigment
    let sway: SIMD2<Double>
    let lag: SIMD2<Double>
    // Registered to the 404 × 880 screen inside the recording. Keep each focal
    // plane separate so the flowers can move without moving the glass texture.
    private static let planes: [CGRect] = [
        CGRect(x:63,y:204,width:164,height:151),
        CGRect(x:24,y:354,width:182,height:252),
        CGRect(x:220,y:110,width:205,height:252),
        CGRect(x:171,y:333,width:242,height:212),
        CGRect(x:44,y:558,width:366,height:214),
        CGRect(x:102,y:367,width:105,height:103),
        CGRect(x:48,y:542,width:104,height:119),
        CGRect(x:24,y:354,width:182,height:252)
    ]

    private static let pivots: [CGPoint] = [(144,278),(65,444),(296,294),(334,418),(310,667),(165,414),(99,609),(132,537),(355,209),(229,382),(113,715)].map { CGPoint(x:$0.0,y:$0.1) }
    // A quadratic blend keeps the weights and their slopes continuous through
    // mid-focus. Add premultiplied samples locally so overlapping petals don't dim.
    private func focusedImage(_ name: String, depth: Double) -> some View {
        let sharp = 1 - depth
        return ZStack {
            Image(name).resizable().opacity(sharp*sharp)
            Image(name+"Mid").resizable().opacity(2*sharp*depth).blendMode(.plusLighter)
            Image(name+"Far").resizable().opacity(depth*depth).blendMode(.plusLighter)
        }
        .compositingGroup()
    }

    // Register the original flower heads by their calyx, not their crop centre.
    // This preserves the overlap and veins as each head changes orientation.
    private func flowerHead(_ source: Int, at point: CGPoint, scale: CGFloat,
                            angle: Double, focus: Double, opacity: Double) -> some View {
        let crop = Self.planes[source].insetBy(dx:-30, dy:-30)
        let root = Self.pivots[source]
        let anchor = UnitPoint(x:(root.x-crop.minX)/crop.width, y:(root.y-crop.minY)/crop.height)
        let soft = focus * (0.65 + 0.35 * focus)
        return focusedImage("GardenFocus\(source)", depth:0.69*soft)
        .frame(width:crop.width*scale,height:crop.height*scale)
        .rotationEffect(.degrees(angle),anchor:anchor)
        .opacity(opacity*(1-0.55*soft))
        .offset(x:point.x+(crop.midX-root.x)*scale, y:point.y+(crop.midY-root.y)*scale)
    }


    private func plane(_ i:Int) -> some View {
        let source = i < 8 ? i : i-6
        let padding: CGFloat = (2...4).contains(source) ? 78 : 30
        let r = Self.planes[source].insetBy(dx: -padding, dy: -padding)
        let s = size.width/404
        let near = i == 0 || i == 1 || i == 7
        let right = (2...4).contains(i) || i == 8
        let period = [7.6,8.4,6.2,7.3,6.8,7.4,8.5,8.4,5.9,8.7,7.1][i]
        let delay = [2.4,0.0,4.6,1.7,3.1,3.3,4.2,0.95,0.3,4.9,6.0][i]
        let phase = (t-delay)*2*Double.pi/period
        let wave = sin(t*1.43+Double(i))
        let distance = (1-cos(phase + 0.21*wave))/2
        let focus = distance * (0.8 + 0.2 * distance * (3 - 2 * distance))
        let zoom = right ? 1.18-0.34*distance : near ? 1.12-0.24*distance : 1.06-0.15*distance
        let pivot = Self.pivots[i]
        let anchor = UnitPoint(x:(pivot.x-r.minX)/r.width,y:(pivot.y-r.minY)/r.height)
        // Share a wind field along the stem. Only the flower heads turn independently.
        let branch = right || i == 9
        let height = (660-pivot.y)/520
        let gust = t*0.93 + 0.42*sin(t*0.64) - height*0.36
        let breeze = 0.78 + 0.22*sin(t*0.41) + 0.12*sin(t*0.73)
        let wind = breeze * (sin(gust) + 0.19*sin(2.13*gust))
        let drift = branch ? (11+5*height)*wind + 4*sin(phase) : (near ? 15.0 : 9.0)*sin(phase)+4*wave
        let lift = branch ? 0.012*drift*drift+3*sin(phase+0.8) : 17*(distance-0.5)+5*cos(phase*2)
        let depthReach = branch ? 16+6*height-3*distance : (near ? 26.0 : 11.0)*(1-0.45*distance)
        // Shared travel increases the swing without pulling the flower heads apart.
        let reach = 18.0 + depthReach
        let bend = sway.x * reach - (branch ? 5*lag.x : 0)
        let rightInset = branch ? 19.0 : 0.0
        let lowerRightShift: CGFloat = i == 4 ? 40 / displayScale : 0
        let center = CGPoint(x:(r.midX-23+rightInset+drift+bend)*s + lowerRightShift,y:size.height*r.midY/880+(lift+sway.y*reach*0.75)*s)
        // Independent slow axes keep successive passes through focus from
        // presenting the same face. The wind and pivot stay shared.
        let seed = Double(i)*2.39996
        let turn = t*(0.33+0.013*Double(i)) + seed + 0.33*sin(t*0.59+seed)
        let nod = t*0.257 + seed*1.7 + 0.43*sin(t*0.8+seed)
        let twist = branch ? 22*sin(turn)+9*wind+5*cos(nod)-7*lag.x : 4.2*sin(phase)
        let yaw = branch ? 36*cos(turn)+10*sway.x+5*wave : 0
        let pitch = branch ? 23*sin(nod)+9*sway.y+5*wind-6*lag.y : 0
        let name = "GardenFocus\(i)"
        let depth = branch ? 0.76 * focus * (0.55 + 0.45 * focus) : focus
        let haze = right ? 0.28 + 0.47*focus : 1.0
        return ZStack {
            focusedImage(name, depth:depth).opacity(haze)
            let point = CGPoint(x:(pivot.x-r.midX)*s,y:(pivot.y-r.midY)*s)
            if i == 2 {
                flowerHead(1, at:point, scale:0.79*s, angle:144+5*wind, focus:focus, opacity:0.92)
            } else if i == 3 || i == 4 {
                let upper = i == 3
                flowerHead(upper ? 7 : 0, at:point, scale:(upper ? 1.12 : 1.03)*s,
                           angle:(upper ? -48 : 112) + 5*wind, focus:focus, opacity:0.86)
            } else if i == 8 {
                flowerHead(7, at:CGPoint(x:point.x+12*s,y:point.y-47*s),
                           scale:0.49*s, angle:63+7*wind, focus:focus, opacity:0.87)
            }
        }
            .frame(width:r.width*s,height:r.height*s)
            .colorEffect(ShaderLibrary.gardenGlaze(
                .float2((pivot.x-r.minX)*s,(pivot.y-r.minY)*s),
                .float([74,75,62,69,78,36,40,59,64,58,68][i]*s),
                .color(pigment.petal(i)),
                .color(pigment.reflected(i, near: near)),
                .float(yaw/50)))
            .opacity(i == 5 ? 0.46 : 1)
            .scaleEffect(zoom, anchor:anchor)
            .rotation3DEffect(.degrees(yaw),axis:(x:0,y:1,z:0),anchor:anchor,perspective:0.38)
            .rotation3DEffect(.degrees(pitch),axis:(x:1,y:0,z:0),anchor:anchor,perspective:0.38)
            .rotationEffect(.degrees(twist+sway.x*(depthReach*0.28+3.5)),anchor:anchor)
            .position(center)
    }
    var body: some View {
        let w = size.width, h = size.height
        ZStack {
            let daylight = pigment.light
            LinearGradient(stops:[
                .init(color:pigment.tone(pigment.sky,0.49,0.40+0.39*daylight),location:0),
                .init(color:pigment.tone(pigment.sky,0.26,0.56+0.26*daylight),location:0.36),
                .init(color:pigment.tone(pigment.accent,0.33,0.45+0.27*daylight),location:0.69),
                .init(color:pigment.tone(pigment.accent,0.58,0.24),location:1)
            ],startPoint:.topTrailing,endPoint:.bottomLeading)
            RadialGradient(colors:[pigment.tone(pigment.glow,0.32,0.88).opacity(0.89),.clear],
                           center:UnitPoint(x:0.02,y:0.38),startRadius:0,endRadius:w*1.04)
            RadialGradient(colors:[pigment.tone(pigment.accent,0.45,0.76).opacity(0.52),.clear],
                           center:UnitPoint(x:0.98,y:0.27),startRadius:0,endRadius:w*0.82)
            ForEach([5,6,9,8,10,3,2,4,7,1,0], id: \.self) { i in plane(i) }
            // Keep the translucent grass green even over warm album artwork.
            LinearGradient(colors:[.clear, Color(red:0.07,green:0.24,blue:0.13).opacity(0.85)],
                           startPoint:UnitPoint(x:0.5,y:0.87),endPoint:.bottom)
            Image(uiImage:GardenLayers.meadow).resizable()
                .frame(width:w*1.12,height:h*0.155)
                .offset(x:sin(t*0.84)*3,y:h*0.425)
                .opacity(0.46)
        }
    }
}

struct AlbumGarden: View {
    let motion: () -> SIMD2<Double>
    @State private var spring = GardenSway()
    let thermal: ProcessInfo.ThermalState
    let songID: Int
    let artwork: UIImage?
    let fallback: Color
    @State private var pigment: GardenPigment?
    @State private var sampledSong: Int?
    private struct Source: Equatable {
        let songID: Int
        let hasArtwork: Bool
    }
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.playerEconomyMode) private var economy
    @State private var start = Date()

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let fps: Double = thermal == .serious || thermal == .critical ? 15 : economy || thermal == .fair ? 30 : 60
            let pigment = self.pigment ?? GardenPigment(artwork:nil,fallback:fallback)
            TimelineView(.animation(minimumInterval:1/fps,paused:reduced || scene != .active)) { tick in
                let t = reduced ? 0 : tick.date.timeIntervalSince(start)
                let sway = spring.sample(reduced || scene != .active ? .zero : motion(), at: t)
                ZStack {
                    GardenScene(t:t,size:geo.size,pigment:pigment,sway:sway,lag:spring.lag).frame(width:w,height:h).clipped()
                    Image(uiImage:GardenLayers.glass).resizable(resizingMode:.tile).opacity(0.27)
                    LinearGradient(stops:[.init(color:.clear,location:0.48),.init(color:.black.opacity(0.06),location:0.73),.init(color:.black.opacity(0.62),location:0.94)],startPoint:.top,endPoint:.bottom)
                    Image(uiImage:GardenLayers.grass).resizable()
                        .frame(width:w*1.12,height:h*0.135)
                        .opacity(0.38)
                        .offset(x:sin(t*1.4)*6,y:h*0.435)
                }.frame(width:w,height:h).clipped()
            }
        }
        .onChange(of: Source(songID:songID,hasArtwork:artwork != nil),initial:true) { _, _ in
            guard sampledSong != songID else { return }
            let next = GardenPigment(artwork:artwork,fallback:fallback)
            withAnimation(reduced || pigment == nil ? nil : .easeInOut(duration:0.65)) { pigment = next }
            sampledSong = artwork == nil ? nil : songID
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
