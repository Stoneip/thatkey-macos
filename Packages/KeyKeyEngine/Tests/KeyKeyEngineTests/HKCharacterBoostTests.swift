import XCTest
@testable import KeyKeyEngine

final class HKCharacterBoostTests: XCTestCase {
    func testUnrankedCantoneseCharactersAreLifted() {
        let boosted = HKCharacterBoost.applying(to: [:])
        for character in HKCharacterBoost.characters {
            XCTAssertEqual(boosted[character], HKCharacterBoost.score, "\(character)")
        }
        XCTAssertEqual(boosted.count, HKCharacterBoost.characters.count)
    }

    func testLowRankedCharactersAreRaisedButHigherOnesAreNeverLowered() {
        let rank: [Character: Double] = ["唔": -5.6, "咁": -6.6, "我": -2.3, "係": -3.6]
        // 嘅 is boosted; 唔 and 咁 are raised; 我 is not a boost character and stays put.
        let boosted = HKCharacterBoost.applying(to: rank)
        XCTAssertEqual(boosted["唔"], HKCharacterBoost.score)
        XCTAssertEqual(boosted["咁"], HKCharacterBoost.score)
        XCTAssertEqual(boosted["我"], -2.3)
        XCTAssertEqual(boosted["係"], -3.6)

        // A boost character the model already ranks higher than the boost score is untouched.
        let high = HKCharacterBoost.applying(to: ["嘅": -1.0])
        XCTAssertEqual(high["嘅"], -1.0)
    }

    func testBoostedCharacterOutranksUnrankedAndLowerRankedOnes() {
        let rank = HKCharacterBoost.applying(to: ["稀": -7.0])
        let ordered = CandidateOrdering.ordered(["稀", "嘅"], rank: rank) { _ in 0 }
        XCTAssertEqual(ordered, ["嘅", "稀"])
    }
}
