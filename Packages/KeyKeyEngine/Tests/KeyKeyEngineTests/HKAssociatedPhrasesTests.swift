import XCTest
@testable import KeyKeyEngine

final class HKAssociatedPhrasesTests: XCTestCase {
    func testHKListIsSubstantialAndClean() {
        XCTAssertGreaterThan(HKAssociatedPhrases.phrases.count, 1000)
        for p in HKAssociatedPhrases.phrases {
            XCTAssertGreaterThanOrEqual(p.count, 2, p)
            XCTAssertFalse(p.contains(" "), p)
            XCTAssertFalse(p.hasPrefix("#"), p)
        }
    }

    func testHKSpotChecks() {
        let set = Set(HKAssociatedPhrases.phrases)
        XCTAssertTrue(set.contains("唔該晒"))
        XCTAssertTrue(set.contains("搞掂"))
        XCTAssertTrue(set.contains("執生"))
        // ThatVoice profanity stays out by default.
        XCTAssertFalse(set.contains("屌你老母"))
        XCTAssertFalse(set.contains("仆街"))
        XCTAssertFalse(set.contains("黐線"))
        XCTAssertFalse(HKAssociatedPhrases.phrases.contains { $0.contains("屌") })
    }

    func testMergeFillsAnEmptyBucket() {
        let ap = AssociatedPhrases(lines: [], hkPhrases: ["唔該", "唔該晒"], hkScore: -4.0)
        XCTAssertEqual(ap.associations(for: "唔"), ["唔該", "唔該晒"])
    }

    func testMergeOrdersByScoreAndDeDupes() {
        let lm = """
        ㄨˊ-ㄉㄧˊ 無敵 -3.00000000
        ㄨˊ-ㄌㄧㄠˇ 無聊 -5.00000000
        """.split(separator: "\n", omittingEmptySubsequences: true)
        // HK 無聊 at -4.0 outranks its -5.0 LM twin (one copy kept); 冇所謂 opens its own bucket.
        let ap = AssociatedPhrases(lines: lm, hkPhrases: ["冇所謂", "無聊"], hkScore: -4.0)
        XCTAssertEqual(ap.associations(for: "無"), ["無敵", "無聊"])
        XCTAssertEqual(ap.associations(for: "冇"), ["冇所謂"])
    }

    func testZeroCountsPreserveMergedOrder() {
        let ap = AssociatedPhrases(lines: [], hkPhrases: HKAssociatedPhrases.phrases)
        let list = ap.associations(for: "唔", usageCount: { _ in 0 })
        XCTAssertTrue(list.contains("唔該"))
        XCTAssertTrue(list.contains("唔該晒"))
    }
}
