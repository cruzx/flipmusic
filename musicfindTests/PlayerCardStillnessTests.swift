import XCTest
@testable import musicfind

final class PlayerCardStillnessTests: XCTestCase {
    func testTurningHoldingAndTurningAgain() {
        var detector = PlayerCardStillness()
        func sample(_ angle: Double, _ time: Double) -> Bool {
            detector.shouldRecenter(gravity: SIMD3(sin(angle), -cos(angle), 0), at: time)
        }
        for i in 0...12 {
            XCTAssertFalse(sample(Double(i) * 0.04, Double(i) * 0.06))
        }
        XCTAssertFalse(sample(0.49, 0.94))
        XCTAssertTrue(sample(0.47, 1.10))
        XCTAssertTrue(sample(0.48, 1.20))
        XCTAssertFalse(sample(0.55, 1.26))
    }
}
