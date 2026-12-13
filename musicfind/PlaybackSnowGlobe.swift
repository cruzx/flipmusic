import SwiftUI

enum PlaybackSnowStyle: String {
    case globe, falling, both, off
    var hasGlobe: Bool { self == .globe || self == .both }
    var hasFalling: Bool { self == .falling || self == .both }
    func toggling(_ style: Self) -> Self {
        if self == style { return .off }
        if self == .both { return style == .globe ? .falling : .globe }
        return self == .off ? style : .both
    }
}

enum SnowObstacle: Hashable { case play, close, share, artwork, progress }

/// Snow positions and velocities are expressed in card heights (x position uses card widths).
final class PlaybackSnowGlobe {
    private struct Grain {
        let shape: Int
        var x = Double.random(in: 0.02...0.98)
        var y = Double.random(in: 0.04...0.99)
        var vx = 0.0
        var vy = 0.0
        let depth = Double.random(in: 0...1)
        let seed = Double.random(in: 0...6.28)
        let mobility = Double.random(in: 0.35...1.0)
        var stir = 0.0
        var crest = false
    }

    // Reuse normalized silhouettes; only position, scale and rotation change per frame.
    private static let silhouettes: [Path] = (0..<5).map { shape in
        if shape == 0 { return Path(ellipseIn: CGRect(x: -0.7, y: -0.7, width: 1.4, height: 1.4)) }
        var path = Path()
        if shape == 1 {
            path.move(to: CGPoint(x: 0, y: -1))
            for p in [CGPoint(x: 0.55, y: 0), CGPoint(x: 0, y: 1), CGPoint(x: -0.55, y: 0)] {
                path.addLine(to: p)
            }
            path.closeSubpath()
            return path
        }
        for arm in 0..<6 {
            let angle = Double(arm) * .pi / 3
            func point(_ length: Double, _ lateral: Double = 0) -> CGPoint {
                CGPoint(x: length*cos(angle) - lateral*sin(angle), y: length*sin(angle) + lateral*cos(angle))
            }
            path.move(to: .zero)
            path.addLine(to: point(1))
            for base in (shape == 4 ? [0.30, 0.62] : shape == 3 ? [0.48] : []) {
                for sign in [-1.0, 1.0] {
                    path.move(to: point(base))
                    path.addLine(to: point(base+0.22, sign*0.22))
                }
            }
        }
        return path.strokedPath(StrokeStyle(lineWidth: 0.14, lineCap: .round))
    }
    private var grains = (0..<78).map { Grain(shape: $0 % 5) }
    // Downward acceleration in card heights per second squared.
    private static let gravity = 0.34
    private var turbulence = 0.0
    private var lastTime: Double?

    func draw(in context: GraphicsContext, size: CGSize, time: Double, packets: [Float], shake: SIMD2<Double>, rotation: SIMD3<Double>, animate: Bool, obstacles: [SnowObstacle: CGRect], lyricSurface: LyricSnowSurface?) {
        guard size.width > 0, size.height > 0 else { return }
        let dt = animate ? min(0.07, max(0, time - (lastTime ?? time))) : 0
        lastTime = time
        let aspect = size.width / size.height
        let turn = SIMD2(min(1, max(-1, -rotation.y * 0.27)), min(1, max(-1, -rotation.x * 0.27)))
        let spin = min(1, max(-1, rotation.z * 0.27))
        let shake = shake + turn
        let agitation = min(2, max(0, hypot(shake.x, shake.y) + abs(spin) - 0.10))
        turbulence = max(turbulence * exp(-1.2 * dt), min(1, agitation * 1.8))
        let steps = max(1, Int(ceil(dt * 120)))
        let h = dt / Double(steps)
        let floorDrag = exp(-10*h)
        for i in grains.indices {
            var g = grains[i]
            g.stir += (turbulence - g.stir) * min(1, dt * (1.3 + 5 * g.mobility))
            let localStir = g.stir * g.mobility
            var lift = 0.0
            var push = 0.0
            // Same radial origin, leading radius, width and amplitude as cardWaterWave.
            for j in stride(from: 0, to: packets.count, by: 6) {
                let dx = (g.x - Double(packets[j])) * aspect
                let radius = hypot(dx, g.y - 1.025)
                let u = (radius - Double(packets[j + 1])) * Double(packets[j + 3])
                guard abs(u) < 1 else { continue }
                let strength = Double(packets[j + 4]) * (1 - u*u)
                if strength > lift {
                    lift = strength
                    push = dx / max(0.001, radius)
                }
            }
            if dt > 0 && lift > 0.13 && !g.crest {
                // A crest lifts grains from below; near the lid it only carries them sideways.
                let liftFraction = min(1, max(0, (g.y - 0.20) / 0.52))
                if liftFraction > 0 {
                    g.vy = min(g.vy, -(0.44 + 0.72 * g.depth) * sqrt(lift) * liftFraction)
                }
                g.vx += (push * 0.54 + sin(g.seed + time) * 0.30) * sqrt(lift)
                g.crest = true
            } else if lift < 0.05 {
                g.crest = false
            }
            let r = g.shape < 2 ? 1.4 + 1.5*g.depth : 3.1 + 3.3*g.depth
            for _ in 0..<steps where h > 0 {
                let phase = time * (2.1 + g.depth) + g.seed + 4.8*g.y
                let swirl = sin(phase)
                let eddy = cos(phase + 3.5*g.x)
                g.vx += (swirl*(0.015 + 2.5*localStir) + shake.x*agitation*1.4*g.mobility + spin*(g.y - 0.5)*2.8*g.mobility - 1.35*g.vx)*h
                let circulation = min(1, max(-1, (g.y - (0.22 + 0.46 * (1 - g.mobility))) * 3))
                let verticalStir = (0.85 * eddy + shake.y + spin*(0.5 - g.x)*2) * localStir
                let lidFade = min(1, max(0, (g.y - 0.12) / 0.28))
                g.vy += (Self.gravity + 0.06*g.depth - 0.72*g.vy - localStir*(1.65 + 2.2*g.depth)*circulation + verticalStir*lidFade)*h
                g.vy = max(-1.45, g.vy)
                let previous = SIMD2(g.x * size.width, g.y * size.height)
                g.x += g.vx*h/aspect
                g.y += g.vy*h
                var point = SIMD2(g.x*size.width, g.y*size.height)
                var velocity = SIMD2(g.vx, g.vy)
                for (kind, frame) in obstacles {
                    Self.bounce(kind, frame: frame, radius: r, point: &point, velocity: &velocity)
                }
                lyricSurface?.bounce(from: previous, radius: r, point: &point, velocity: &velocity)
                g.x = point.x/size.width
                g.y = point.y/size.height
                g.vx = velocity.x
                g.vy = velocity.y
                if g.x < 0.01 || g.x > 0.99 { g.vx *= -0.76; g.x = min(0.99, max(0.01, g.x)) }
                let floor = 0.988 - 0.012*g.depth - 0.035*pow(abs(2*g.x - 1), 4)
                if g.y > floor { g.y = floor; g.vy = 0; g.vx *= floorDrag }
                let lid = max(0.005, r / size.height)
                if g.y < lid { g.y = lid; g.vy = abs(g.vy)*0.64 }
            }
            grains[i] = g
            var layer = context
            layer.translateBy(x: size.width*g.x, y: size.height*g.y)
            layer.rotate(by: .radians(g.seed + 3*g.y + 1.4*g.x))
            layer.scaleBy(x: r, y: r)
            layer.fill(Self.silhouettes[g.shape], with: .color(.white.opacity(0.46 + 0.45*g.depth)))
        }
    }
    private var snowfallTime = 0.0
    private var previousSnowfallFrame: Double?

    private var fallingY: [Double] = []
    private var deposited: [Int: Double] = [:]
    private struct LandedCrystal {
        let offset: CGPoint
        let angle: Double
    }
    private struct DroppedCrystal {
        let origin: CGPoint
        let angle: Double
        let began: Double
        let push: Double
    }
    private var landed: [Int: LandedCrystal] = [:]
    private var dropped: [Int: DroppedCrystal] = [:]
    private var previousSurface: LyricSnowSurface?
    private var shakeArmed = true
    private struct ReleasedSnow {
        let began: Double
        let surface: LyricSnowSurface
        let caps: [Int: Double]
        let push: Double
    }
    private var releasedSnow: [ReleasedSnow] = []

    func drawSnowfall(in context: GraphicsContext, size: CGSize, time: Double, animate: Bool,
                      surface: LyricSnowSurface?, shake: SIMD2<Double>) {
        guard size.height > 0 else { return }
        let dt = animate ? min(0.07, max(0, time - (previousSnowfallFrame ?? time))) : 0
        previousSnowfallFrame = time
        snowfallTime += dt
        let acceleration = hypot(shake.x, shake.y)
        if acceleration < 0.22 { shakeArmed = true }
        let shaken = animate && shakeArmed && acceleration > 0.60
        if shaken { shakeArmed = false }
        releasedSnow.removeAll { snowfallTime - $0.began >= 0.95 }
        let prior = previousSurface?.mask.key
        let next = surface?.mask.key
        let changedLine = prior?.text != next?.text || prior?.song != next?.song || prior?.size != next?.size
            || (next?.visible ?? 0) < (prior?.visible ?? 0)
        if changedLine || shaken {
            if let frame = previousSurface?.frame {
                for (index, crystal) in landed {
                    dropped[index] = DroppedCrystal(origin: CGPoint(x: frame.minX + crystal.offset.x,
                                                                    y: frame.minY + crystal.offset.y),
                                                    angle: crystal.angle, began: snowfallTime,
                                                    push: shaken ? min(90, max(-90, shake.x * 72)) : 0)
                }
            }
            landed.removeAll(keepingCapacity: true)
            if let previousSurface, !deposited.isEmpty, animate {
                releasedSnow.append(ReleasedSnow(began: snowfallTime, surface: previousSurface,
                                                 caps: deposited, push: shaken ? min(90, max(-90, shake.x * 72)) : 0))
            }
            deposited.removeAll(keepingCapacity: true)
        }
        previousSurface = surface
        if fallingY.isEmpty { fallingY = grains.map { $0.seed / (2 * .pi) } }
        for (index, grain) in grains.enumerated() {
            let isLargeCrystal = index % 12 == 5
            let radius = isLargeCrystal ? 9 + 4 * grain.depth
                : (index.isMultiple(of: 2) ? 1.5 + grain.depth : 2.8 + 3.0 * grain.depth)
            let oldY = fallingY[index] * size.height
            var y = oldY + dt * (22 + 40 * grain.depth)
            var x = (Double(index) * 0.61803398875).truncatingRemainder(dividingBy: 1) * size.width
                + sin(snowfallTime * 0.65 + grain.seed) * (4 + 10 * grain.depth)
            var angle = grain.seed + snowfallTime * (0.12 + grain.depth * 0.2)
            if let crystal = dropped[index] {
                let age = snowfallTime - crystal.began
                x = crystal.origin.x + crystal.push * age
                y = crystal.origin.y + 240 * age * age
                angle = crystal.angle + age * sin(grain.seed)
                if y > size.height + radius { dropped[index] = nil }
            } else if let crystal = landed[index], let surface {
                x = surface.frame.minX + crystal.offset.x
                y = surface.frame.minY + crystal.offset.y
                angle = crystal.angle
            } else if dt > 0, let surface,
               let hit = surface.contact(x: x, from: oldY + radius, to: y + radius) {
                if isLargeCrystal {
                    y = surface.frame.minY + Double(hit / surface.mask.width) - radius
                    landed[index] = LandedCrystal(offset: CGPoint(x: x - surface.frame.minX, y: y - surface.frame.minY),
                                                  angle: angle)
                } else {
                    deposited[hit, default: 0] = min(3.4, (deposited[hit] ?? 0) + radius * 0.55)
                    y = -radius
                }
            }
            if y > size.height + radius { y = -radius }
            fallingY[index] = y / size.height
            var layer = context
            layer.translateBy(x: x, y: y)
            layer.rotate(by: .radians(angle))
            layer.scaleBy(x: radius, y: radius)
            layer.fill(Self.silhouettes[index.isMultiple(of: 2) ? 0 : 4],
                       with: .color(.white.opacity(0.4 + 0.5 * grain.depth)))
        }
        for release in releasedSnow {
            let age = snowfallTime - release.began
            var crumbs = Path()
            for (pixel, height) in release.caps {
                let seed = sin(Double(pixel) * 2.39996)
                let t = max(0, age - 0.045 * (1 + seed))
                let x = release.surface.frame.minX + Double(pixel % release.surface.mask.width)
                    + (release.push + 23 * seed) * t
                let y = release.surface.frame.minY + Double(pixel / release.surface.mask.width)
                    - (12 + 10 * seed) * t + (220 + 40 * seed) * t * t
                crumbs.addEllipse(in: CGRect(x: x - height, y: y - height, width: 2 * height, height: height + 0.5))
            }
            context.fill(crumbs, with: .color(.white.opacity(0.93 * min(1, (0.95 - age) / 0.34))))
        }
        if let surface {
            var caps = Path()
            for (pixel, height) in deposited {
                let x = surface.frame.minX + Double(pixel % surface.mask.width)
                let y = surface.frame.minY + Double(pixel / surface.mask.width)
                caps.addEllipse(in: CGRect(x: x - height, y: y - height, width: 2 * height, height: height + 0.5))
            }
            context.fill(caps, with: .color(.white.opacity(0.93)))
        }
    }

    private static func bounce(_ kind: SnowObstacle, frame: CGRect, radius: Double,
                               point: inout SIMD2<Double>, velocity: inout SIMD2<Double>) {
        guard frame.insetBy(dx: -radius, dy: -radius).contains(CGPoint(x: point.x, y: point.y)) else { return }
        var normal: SIMD2<Double>
        var penetration: Double
        if kind == .play {
            let a = SIMD2<Double>(frame.minX, frame.minY), b = SIMD2<Double>(frame.maxX, frame.midY), c = SIMD2<Double>(frame.minX, frame.maxY)
            var distance = -Double.infinity
            normal = .zero
            for (start, end) in [(a,b), (b,c), (c,a)] {
                let edge = end - start
                let outward = SIMD2(edge.y, -edge.x) / hypot(edge.x, edge.y)
                let delta = point - start
                let d = delta.x*outward.x + delta.y*outward.y
                if d > distance { distance = d; normal = outward }
            }
            penetration = radius - distance
        } else {
            // A capsule also describes the circular controls when width equals height.
            let cap = min(frame.height, frame.width)*0.5
            let x = min(frame.maxX-cap, max(frame.minX+cap, point.x))
            let delta = point - SIMD2(x, frame.midY)
            let length = hypot(delta.x, delta.y)
            normal = length > 0.0001 ? delta / length : SIMD2(0,-1)
            penetration = cap + radius - length
        }
        guard penetration > 0 else { return }
        point += normal * (penetration + 0.02)
        let incoming = velocity.x*normal.x + velocity.y*normal.y
        if incoming < 0 { velocity -= normal * (1.72 * incoming) }
    }

}

private struct CollectLyricSnowKey: EnvironmentKey { static let defaultValue = false }

private struct GlobeLyricCollisionKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var globeLyricCollision: Bool {
        get { self[GlobeLyricCollisionKey.self] }
        set { self[GlobeLyricCollisionKey.self] = newValue }
    }
    var collectLyricSnow: Bool {
        get { self[CollectLyricSnowKey.self] }
        set { self[CollectLyricSnowKey.self] = newValue }
    }
}

final class LyricSnowMask {
    struct Key: Equatable {
        let song: Int
        let text: String
        let size: CGSize
        let style: String
        let visible: Int
    }
    let key: Key
    let width: Int
    let height: Int
    let pixels: [UInt8]

    @MainActor init?(key: Key, text: some View) {
        guard key.size.width > 0, key.size.height > 0 else { return nil }
        let renderer = ImageRenderer(content: text.foregroundStyle(.white)
            .frame(width: key.size.width, height: key.size.height, alignment: .topLeading))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        let w = image.width, h = image.height
        var alpha = [UInt8](repeating: 0, count: w*h)
        let success = alpha.withUnsafeMutableBytes { bytes -> Bool in
            guard let ctx = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard success else { return nil }
        self.key = key
        width = w
        height = h
        pixels = alpha
    }
}

struct LyricSnowSurface: Equatable {
    let mask: LyricSnowMask
    let frame: CGRect
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.mask === rhs.mask && lhs.frame == rhs.frame }

    private static let probes: [SIMD2<Double>] = (0..<12).map {
        let angle = Double($0) * .pi / 6
        return SIMD2(cos(angle), sin(angle))
    }

    func bounce(from previous: SIMD2<Double>, radius: Double, point: inout SIMD2<Double>,
                velocity: inout SIMD2<Double>) {
        guard frame.insetBy(dx: -radius, dy: -radius).contains(CGPoint(x: point.x, y: point.y)) else { return }
        func occupied(_ position: SIMD2<Double>) -> Bool {
            let x = Int(floor(position.x - frame.minX)), y = Int(floor(position.y - frame.minY))
            return x >= 0 && x < mask.width && y >= 0 && y < mask.height && mask.pixels[y * mask.width + x] >= 96
        }
        var outward = SIMD2<Double>.zero
        for probe in Self.probes where occupied(point + probe * radius) { outward -= probe }
        let length = hypot(outward.x, outward.y)
        guard length > 0.1 else { return }
        let normal = outward / length
        let incoming = velocity.x * normal.x + velocity.y * normal.y
        guard incoming < 0 else { return }
        point = previous + normal * 0.35
        velocity -= normal * (1.65 * incoming)
    }

    func contact(x: Double, from: Double, to: Double) -> Int? {
        guard x >= frame.minX, x < frame.maxX, to >= frame.minY, from <= frame.maxY else { return nil }
        let col = Int(x - frame.minX)
        let low = max(0, Int(ceil(from - frame.minY)))
        let high = min(mask.height - 1, Int(floor(to - frame.minY)))
        guard low <= high, col < mask.width else { return nil }
        for row in low...high {
            let index = row * mask.width + col
            if mask.pixels[index] >= 96 && (row == 0 || mask.pixels[index - mask.width] < 96) { return index }
        }
        return nil
    }
}

struct LyricSnowPreference: PreferenceKey {
    static let defaultValue: LyricSnowSurface? = nil
    static func reduce(value: inout LyricSnowSurface?, nextValue: () -> LyricSnowSurface?) {
        if let next = nextValue() { value = next }
    }
}
