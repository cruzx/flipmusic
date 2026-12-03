import Foundation

/// Two shallow liquid layers in a closed tray. Pressure accelerates the flow
/// between cells; each transfer removes and deposits the same liquid height.
struct CardFluidSimulation {
    struct Layer {
        private(set) var heights: [Double]
        private var flows: [Double]
        let gravityResponse: Double
        let pressure: Double
        let drag: Double
        let wallCoupling: Double
        private(set) var leftFilm = 0.0
        private(set) var rightFilm = 0.0

        var leftIncoming: Double { max(0, -(flows.first ?? 0)) }
        var rightIncoming: Double { max(0, flows.last ?? 0) }
        var totalVolume: Double { heights.reduce(0, +) + leftFilm + rightFilm }

        func surfaceHeight(at index: Int) -> Double {
            let distanceFromRight = heights.count - 1 - index
            let left = index < 3 ? leftFilm * 1.8 * (1 - Double(index) / 3) : 0
            let right = distanceFromRight < 3 ? rightFilm * 1.8 * (1 - Double(distanceFromRight) / 3) : 0
            return heights[index] + left + right
        }

        /// Filter the contour sent to the renderer without changing the
        /// simulated volumes, contact moments, or rebound timing.
        func renderedSurfaceHeight(at index: Int) -> Double {
            let last = heights.count - 1
            func sample(_ offset: Int) -> Double {
                let position = index + offset
                let edge = min(last, max(0, position))
                // Reflect the height differences, preserving the slope of
                // the liquid as it approaches a wall.
                return position == edge
                    ? heights[edge]
                    : 2 * heights[edge] - heights[2 * edge - position]
            }
            let body = (sample(-2) + 4 * sample(-1) + 6 * sample(0)
                        + 4 * sample(1) + sample(2)) / 16
            let u = Double(index) / Double(last)
            func roundedWallRise(_ distance: Double) -> Double {
                let t = min(1, distance / 0.22)
                return (1 - t) * (1 - t)
            }
            return body + 1.38 * (leftFilm * roundedWallRise(u)
                                 + rightFilm * roundedWallRise(1 - u))
        }

        init(count: Int, gravityResponse: Double, pressure: Double, drag: Double, wallCoupling: Double = 0) {
            heights = Array(repeating: 0, count: count)
            flows = Array(repeating: 0, count: count - 1)
            self.gravityResponse = gravityResponse
            self.pressure = pressure
            self.drag = drag
            self.wallCoupling = wallCoupling
        }

        mutating func step(tilt: Double, dt: Double, dragScale: Double = 1, viscosity: Double = 0) {
            let downhill = tilt * gravityResponse / Double(flows.count)
            let momentum = exp(-drag * dragScale * dt)
            for i in flows.indices {
                let leftPressure = heights[i] + (i == 0 ? 1.65 * leftFilm : 0)
                let rightPressure = heights[i + 1] + (i == flows.count - 1 ? 1.65 * rightFilm : 0)
                let gradient = leftPressure - rightPressure + downhill
                flows[i] = (flows[i] + gradient * pressure * dt) * momentum
            }
            if viscosity > 0 {
                let unfiltered = flows
                for i in flows.indices {
                    let left = i == 0 ? 0 : unfiltered[i - 1]
                    let right = i == flows.count - 1 ? 0 : unfiltered[i + 1]
                    flows[i] += viscosity * ((left + right) * 0.5 - unfiltered[i])
                }
            }
            for i in flows.indices {
                let transfer = flows[i] * dt
                heights[i] -= transfer
                heights[i + 1] += transfer
            }

            guard wallCoupling > 0 else { return }
            // Walls are closed. Incoming flow can climb them, but cannot cross
            // them; the returned film feeds pressure back into the edge cells.
            let drain = 1 - exp(-8 * dt)
            let leftReturned = leftFilm * drain
            let rightReturned = rightFilm * drain
            let leftClimb = min(0.09 - leftFilm + leftReturned, leftIncoming * dt * wallCoupling)
            let rightClimb = min(0.09 - rightFilm + rightReturned, rightIncoming * dt * wallCoupling)
            leftFilm += leftClimb - leftReturned
            rightFilm += rightClimb - rightReturned
            heights[0] += leftReturned - leftClimb
            heights[heights.count - 1] += rightReturned - rightClimb
        }

        mutating func launchWave(fromLeft: Bool, amplitude: Double) {
            let n = heights.count
            func crest(_ position: Double) -> Double {
                let x = fromLeft ? position : 1 - position
                let distance = (x - 0.19) / 0.25
                return amplitude * exp(-distance * distance)
            }
            let lift = heights.indices.map { crest(Double($0) / Double(n - 1)) }
            let mean = lift.reduce(0, +) / Double(n)
            for i in heights.indices { heights[i] += lift[i] - mean }
            let speed = sqrt(pressure) * (fromLeft ? 0.76 : -0.76)
            for i in flows.indices {
                let x = (Double(i) + 0.5) / Double(n - 1)
                let fromOrigin = fromLeft ? x : 1 - x
                let wallEase = min(1, fromOrigin / 0.12)
                flows[i] += speed * crest(x) * wallEase * (2 - wallEase)
            }
        }

        mutating func pushCurrent(speed: Double) {
            guard abs(speed) > 0.0001 else { return }
            // Add momentum across the tray. The solver raises the surface
            // only as the current reaches the closed walls.
            for i in flows.indices {
                let x = (Double(i) + 0.5) / Double(flows.count)
                flows[i] += speed * sin(.pi * x)
            }
        }

        var peakFlow: Double { flows.reduce(0) { max($0, abs($1)) } }

        func isSettled(at tilt: Double) -> Bool {
            let incline = tilt * gravityResponse / Double(flows.count)
            return leftFilm < 0.001 && rightFilm < 0.001 && flows.indices.allSatisfy { i in
                abs(flows[i]) < 0.022 && abs((heights[i + 1] - heights[i]) - incline) < 0.0012
            }
        }
    }

    private(set) var water = Layer(count: 24, gravityResponse: 0.50, pressure: 2400, drag: 4.2, wallCoupling: 0.60)
    private(set) var oil = Layer(count: 24, gravityResponse: 0.58, pressure: 1200, drag: 5.4, wallCoupling: 0.72)

    private(set) var depth = Layer(count: 12, gravityResponse: 0.14, pressure: 820, drag: 5.2)

    var agitation: Double { min(1, (water.peakFlow + oil.peakFlow) * 0.24) }

    struct Splash {
        var x: Double
        var height: Double
        var vx: Double
        var vy: Double
        var age = 0.0
        let radius: Double
    }

    private(set) var splashes: [Splash] = []
    private var leftCooldown = 0.0
    private var rightCooldown = 0.0

    private mutating func advanceSplashes(dt: Double) {
        leftCooldown = max(0, leftCooldown - dt)
        rightCooldown = max(0, rightCooldown - dt)
        let leftSpeed = oil.leftIncoming
        let rightSpeed = oil.rightIncoming
        if splashes.count < 4 && leftSpeed > 1.05 && oil.leftFilm > 0.012 && leftCooldown == 0 {
            splashes.append(Splash(x: 0.018, height: oil.surfaceHeight(at: 0) + 0.009,
                                   vx: 0.16, vy: min(0.88, leftSpeed * 0.32), radius: 2.2))
            leftCooldown = 0.20
        }
        if splashes.count < 4 && rightSpeed > 1.05 && oil.rightFilm > 0.012 && rightCooldown == 0 {
            splashes.append(Splash(x: 0.982, height: oil.surfaceHeight(at: oil.heights.count - 1) + 0.009,
                                   vx: -0.16, vy: min(0.88, rightSpeed * 0.32), radius: 2.2))
            rightCooldown = 0.20
        }
        for i in splashes.indices {
            splashes[i].x += splashes[i].vx * dt
            splashes[i].height += splashes[i].vy * dt
            splashes[i].vy -= 3.2 * dt
            splashes[i].age += dt
        }
        splashes.removeAll { drop in
            let index = min(oil.heights.count - 1, max(0, Int((drop.x * Double(oil.heights.count - 1)).rounded())))
            return drop.age > 0.65 || (drop.vy < 0 && drop.height <= oil.surfaceHeight(at: index))
        }
    }

    private var pendingSwipeMomentum = 0.0
    private var swipeMobility = 0.0

    mutating func nudgeAfterCardEntry() {
        depth.launchWave(fromLeft: true, amplitude: 0.20)
    }

    mutating func pushFromSwipe(fromLeft: Bool, strength: Double = 1) {
        let force = min(1.28, max(0.25, strength.isFinite ? strength : 0.25))
        let momentum = fromLeft ? force : -force
        pendingSwipeMomentum = min(1.28, max(-1.28, pendingSwipeMomentum + momentum))
        swipeMobility = max(swipeMobility, min(1, force))
    }

    mutating func advance(tilt: Double, pitch: Double = 0) {
        let tilt = min(1, max(-1, tilt))
        // Two stable substeps per 30 Hz frame.
        let dt = 1.0 / 60.0
        for _ in 0..<2 {
            // Carry release momentum into the flow over a few frames. A swipe
            // in the opposite direction cancels any momentum still pending.
            let momentum = pendingSwipeMomentum * (1 - exp(-22 * dt))
            pendingSwipeMomentum -= momentum
            oil.pushCurrent(speed: 2.7 * momentum)
            water.pushCurrent(speed: 1.8 * momentum)

            let dragScale = 1 - 0.62 * swipeMobility
            let viscosity = 0.16 * swipeMobility
            water.step(tilt: tilt, dt: dt, dragScale: dragScale, viscosity: viscosity)
            oil.step(tilt: tilt, dt: dt, dragScale: dragScale, viscosity: viscosity)
            swipeMobility *= exp(-1.7 * dt)

            depth.step(tilt: min(1, max(-1, pitch)), dt: dt)
            advanceSplashes(dt: dt)
        }
    }

    func isSettled(at tilt: Double, pitch: Double = 0) -> Bool {
        let tilt = min(1, max(-1, tilt))
        return abs(pendingSwipeMomentum) < 0.001 && splashes.isEmpty && water.isSettled(at: tilt) && oil.isSettled(at: tilt)
            && depth.isSettled(at: min(1, max(-1, pitch)))
    }
}


// A short velocity history plus the gesture's predicted tail approximates
// release momentum. A long drag that has already slowed stays gentle.
struct CardLiquidSwipeMeter {
    private var lastX = 0.0
    private var lastTime: TimeInterval?
    private var velocity = 0.0

    mutating func sample(x: Double, at time: TimeInterval) {
        if let lastTime {
            let dt = time - lastTime
            if dt > 0.001, dt < 0.15 {
                let instantaneous = (x - lastX) / dt
                velocity = velocity * 0.32 + instantaneous * 0.68
            } else if dt >= 0.15 {
                velocity = 0
            } else {
                return
            }
        }
        lastX = x
        lastTime = time
    }

    func strength(translation: Double, predicted: Double, at time: TimeInterval, direction: Double) -> Double {
        let recentVelocity = lastTime.map { time - $0 < 0.11 ? velocity : 0 } ?? 0
        let predictedVelocity = (predicted - translation) * 5
        let releaseSpeed = max(0, direction * recentVelocity, direction * predictedVelocity)
        let speed = min(1, releaseSpeed / 1_380)
        let distance = min(1, abs(translation) / 300)
        return min(1.28, 0.25 + 0.93 * pow(speed, 0.72) + 0.10 * distance)
    }
}
