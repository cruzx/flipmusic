import XCTest
@testable import musicfind

final class CardFluidSimulationTests: XCTestCase {
    func testContourSmoothingPreservesTheTiltAtClosedWalls() {
        var layer = CardFluidSimulation.Layer(
            count: 24, gravityResponse: 0.58, pressure: 1200, drag: 5.4
        )
        for _ in 0..<120 { layer.step(tilt: 0.7, dt: 1.0 / 60) }

        let last = layer.heights.count - 1
        XCTAssertGreaterThan(layer.heights[last] - layer.heights[0], 0.1)
        for edge in [0, last] {
            XCTAssertEqual(layer.renderedSurfaceHeight(at: edge), layer.heights[edge], accuracy: 0.000001)
        }
    }

    func testFluidKeepsVolumeAndContinuesMovingAfterTiltStops() {
        var fluid = CardFluidSimulation()
        XCTAssertTrue(fluid.isSettled(at: 0))

        for _ in 0..<22 { fluid.advance(tilt: 0.8, pitch: 0.4) }
        XCTAssertGreaterThan(fluid.water.heights.last!, fluid.water.heights.first!)
        XCTAssertGreaterThan(fluid.depth.heights.last!, fluid.depth.heights.first!)
        XCTAssertNotEqual(fluid.water.heights, fluid.oil.heights)

        let tilted = fluid.water.heights
        fluid.advance(tilt: 0)
        XCTAssertNotEqual(fluid.water.heights, tilted)
        XCTAssertGreaterThan(fluid.agitation, 0.015)
        XCTAssertFalse(fluid.isSettled(at: 0))

        for _ in 0..<400 { fluid.advance(tilt: 0) }
        XCTAssertTrue(fluid.isSettled(at: 0))
        XCTAssertLessThan(fluid.agitation, 0.015)
        for layer in [fluid.water, fluid.oil, fluid.depth] {
            XCTAssertEqual(layer.totalVolume, 0, accuracy: 0.000001)
        }
    }

    func testGentleTiltClimbsWallThenReflectsWithoutASplash() {
        var liquid = CardFluidSimulation()
        var crest = 0.0
        var reflected = false
        for frame in 0..<150 {
            liquid.advance(tilt: frame < 27 ? 1 : 0)
            crest = max(crest, liquid.oil.rightFilm)
            if frame >= 27 && liquid.oil.rightFilm < crest * 0.5 && liquid.oil.leftIncoming > 0.05 {
                reflected = true
            }
            XCTAssertTrue(liquid.splashes.isEmpty)
            XCTAssertEqual(liquid.oil.totalVolume, 0, accuracy: 0.000001)
        }
        XCTAssertGreaterThan(crest, 0.012)
        XCTAssertTrue(reflected)
    }

    func testRapidReversalsCanSplashAndDropsReturn() {
        var liquid = CardFluidSimulation()
        var didSplash = false
        for frame in 0..<300 {
            liquid.advance(tilt: frame % 40 < 20 ? 1 : -1)
            didSplash = didSplash || !liquid.splashes.isEmpty
            XCTAssertTrue(liquid.splashes.allSatisfy { (0...1).contains($0.x) })
        }
        XCTAssertTrue(didSplash)
        for _ in 0..<400 { liquid.advance(tilt: 0) }
        XCTAssertTrue(liquid.splashes.isEmpty)
        XCTAssertTrue(liquid.isSettled(at: 0))
    }


    func testSwipeWaveCrossesTrayBouncesAndGraduallySettlesInBothDirections() {
        for fromLeft in [true, false] {
            var liquid = CardFluidSimulation()
            let startingSurface = liquid.oil.heights
            liquid.pushFromSwipe(fromLeft: fromLeft, strength: 1.28)
            XCTAssertEqual(liquid.oil.heights, startingSurface)
            XCTAssertEqual(liquid.water.heights, startingSurface)

            var wallRise = 0.0
            var reflected = false
            for _ in 0..<42 {
                liquid.advance(tilt: 0)
                let film = fromLeft ? liquid.oil.rightFilm : liquid.oil.leftFilm
                let returnFlow = fromLeft ? liquid.oil.leftIncoming : liquid.oil.rightIncoming
                wallRise = max(wallRise, film)
                reflected = reflected || (wallRise > 0.008 && returnFlow > 0.05)
                let peak = liquid.oil.heights.indices.map { liquid.oil.renderedSurfaceHeight(at: $0) }.max()!
                XCTAssertLessThan(peak, 0.09)
                XCTAssertTrue(liquid.splashes.isEmpty)
            }
            XCTAssertGreaterThan(wallRise, 0.008)
            XCTAssertTrue(reflected)
            XCTAssertFalse(liquid.isSettled(at: 0))
            XCTAssertEqual(liquid.oil.totalVolume, 0, accuracy: 0.000001)

            for _ in 0..<150 { liquid.advance(tilt: 0) }
            XCTAssertTrue(liquid.isSettled(at: 0))
            XCTAssertTrue(liquid.splashes.isEmpty)
        }
    }


    func testReleaseSpeedChangesWaveAndWallImpactAtTheSameTravel() {
        var gentle = CardLiquidSwipeMeter()
        gentle.sample(x: -70, at: 1)
        gentle.sample(x: -76, at: 1.08)
        var fast = CardLiquidSwipeMeter()
        fast.sample(x: -35, at: 1)
        fast.sample(x: -76, at: 1.025)

        let low = gentle.strength(translation: -80, predicted: -84, at: 1.09, direction: -1)
        let high = fast.strength(translation: -80, predicted: -230, at: 1.03, direction: -1)
        XCTAssertGreaterThan(high, low * 2)

        var smallWave = CardFluidSimulation()
        var largeWave = CardFluidSimulation()
        smallWave.pushFromSwipe(fromLeft: true, strength: low)
        largeWave.pushFromSwipe(fromLeft: true, strength: high)
        var smallImpact = 0.0
        var largeImpact = 0.0
        for _ in 0..<45 {
            smallWave.advance(tilt: 0)
            largeWave.advance(tilt: 0)
            smallImpact = max(smallImpact, smallWave.oil.rightFilm)
            largeImpact = max(largeImpact, largeWave.oil.rightFilm)
        }
        XCTAssertGreaterThan(largeImpact, smallImpact * 2)
        XCTAssertEqual(smallWave.oil.totalVolume, 0, accuracy: 0.000001)
        XCTAssertEqual(largeWave.oil.totalVolume, 0, accuracy: 0.000001)
    }

}
