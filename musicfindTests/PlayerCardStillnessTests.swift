import XCTest
@testable import musicfind

final class PlayerCardStillnessTests: XCTestCase {
    func testTurningHoldingAndTurningAgain() {
        var detector = PlayerCardStillness()
        XCTAssertFalse(detector.shouldRecenter(rotationRate: SIMD3(0.2, 0, 0)))
        XCTAssertTrue(detector.shouldRecenter(rotationRate: .zero))
        XCTAssertTrue(detector.shouldRecenter(rotationRate: SIMD3(0.04, 0, 0)))
        XCTAssertFalse(detector.shouldRecenter(rotationRate: SIMD3(0, 0.08, 0)))
        XCTAssertFalse(detector.shouldRecenter(rotationRate: SIMD3(0, 0.04, 0)))
        XCTAssertTrue(detector.shouldRecenter(rotationRate: SIMD3(0, 0.01, 0)))
    }
}
