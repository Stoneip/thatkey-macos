import XCTest
@testable import KeyKeyApp

final class ESimCatalogTests: XCTestCase {
    // MARK: locale

    func testLanguageCodesMapToTheClosestThateSIMSite() {
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "zh-Hant"), .zhHK)
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "zh-Hant-HK"), .zhHK)
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "zh-TW"), .zhHK)
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "zh-Hans"), .zhCN)
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "zh-CN"), .zhCN)
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "ja-JP"), .ja)
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "ko"), .ko)
        XCTAssertEqual(ESimSiteLocale.resolve(languageCode: "en-US"), .en)
    }

    func testLanguagesWithoutASiteFallBackToEnglish() {
        for code in ["es", "fr", "ru", "", nil] as [String?] {
            XCTAssertEqual(ESimSiteLocale.resolve(languageCode: code), .en, "\(code ?? "nil")")
        }
    }

    // MARK: links

    func testCheckoutURLCarriesTheSKUAndAttribution() throws {
        let url = try XCTUnwrap(ESimLinks.checkoutURL(sku: "eSIM_B4t54_JP_5DG5", locale: .zhHK))
        XCTAssertEqual(url.absoluteString,
                       "https://thatesim.com/zh-hk/checkout/?sku=eSIM_B4t54_JP_5DG5&ref=thatkey")
    }

    func testDestinationAndBrowseURLs() throws {
        XCTAssertEqual(ESimLinks.destinationURL(slug: "japan", locale: .en)?.absoluteString,
                       "https://thatesim.com/en/japan-esim/?ref=thatkey")
        XCTAssertEqual(ESimLinks.browseURL(locale: .ja)?.absoluteString,
                       "https://thatesim.com/ja/destinations/?ref=thatkey")
    }

    // The catalog is remote data. A slug or SKU that is not a plain token must never become part of
    // a URL we open, whatever it contains.
    func testUnsafeSlugsAndSKUsAreRefused() {
        for slug in ["", "../account", "japan/../x", "Japan", "jap an", "日本", "japan?x=1", "a#b"] {
            XCTAssertFalse(ESimLinks.isValidSlug(slug), slug)
            XCTAssertNil(ESimLinks.destinationURL(slug: slug, locale: .en), slug)
        }
        for sku in ["", "a b", "x/y", "x?y", "x&y=1", "日本", String(repeating: "a", count: 97)] {
            XCTAssertFalse(ESimLinks.isValidSKU(sku), sku)
            XCTAssertNil(ESimLinks.checkoutURL(sku: sku, locale: .en), sku)
        }
        XCTAssertTrue(ESimLinks.isValidSlug("hong-kong"))
        XCTAssertTrue(ESimLinks.isValidSKU("eSIM_B4t54_JP_5DG5"))
    }

    // MARK: client

    private static let destinationsJSON = """
    {"success":true,"destinations":[
      {"code":"jp","slug":"japan","name_zh":"日本","name_en":"Japan","from_msrp":78},
      {"code":"xx","slug":"../evil","name_zh":"壞","name_en":"Bad","from_msrp":1}
    ]}
    """

    private static let plansJSON = """
    {"success":true,"slug":"japan","products":[
      {"sku":"JP_B","name_zh":"日本 9GB","name_en":"Japan 9GB","msrp":118,"days":5,"data":"9GB","networks_text":"Softbank"},
      {"sku":"JP_A","name_zh":"日本 5GB","name_en":"Japan 5GB","msrp":78,"days":5,"data":"5GB"},
      {"sku":"JP_FREE","name_zh":"","name_en":"Free","msrp":0},
      {"sku":"bad sku","name_zh":"","name_en":"Bad","msrp":5}
    ]}
    """

    private func client(returning json: String, recording: Recorder? = nil) -> ESimClient {
        ESimClient { url in
            recording?.urls.append(url)
            return Data(json.utf8)
        }
    }

    final class Recorder: @unchecked Sendable { var urls: [URL] = [] }

    func testDestinationsDecodeAndDropUnsafeSlugs() async throws {
        let list = try await client(returning: Self.destinationsJSON).destinations()
        XCTAssertEqual(list.map(\.slug), ["japan"])
        XCTAssertEqual(list.first?.fromMsrp, 78)
        XCTAssertEqual(list.first?.name(for: .zhHK), "日本")
        XCTAssertEqual(list.first?.name(for: .en), "Japan")
    }

    func testPlansAreSortedByPriceAndInvalidRowsDropped() async throws {
        let recorder = Recorder()
        let plans = try await client(returning: Self.plansJSON, recording: recorder).plans(slug: "japan")
        XCTAssertEqual(plans.map(\.sku), ["JP_A", "JP_B"])
        XCTAssertEqual(recorder.urls.map(\.absoluteString),
                       ["https://thatesim.com/api/destinations?slug=japan"])
    }

    func testPlanDetailLineSkipsMissingFields() async throws {
        let plans = try await client(returning: Self.plansJSON).plans(slug: "japan")
        XCTAssertEqual(plans[1].detailLine(daysFormat: "%d days"), "9GB · 5 days · Softbank")
        XCTAssertEqual(plans[0].detailLine(daysFormat: "%d days"), "5GB · 5 days")
    }

    func testAnUnsafeSlugNeverReachesTheNetwork() async {
        let recorder = Recorder()
        do {
            _ = try await client(returning: Self.plansJSON, recording: recorder).plans(slug: "../x")
            XCTFail("expected badSlug")
        } catch {
            XCTAssertEqual(error as? ESimError, .badSlug)
        }
        XCTAssertTrue(recorder.urls.isEmpty)
    }

    func testMalformedOrUnsuccessfulResponsesThrow() async {
        for json in ["not json", #"{"success":false}"#, #"{"success":true}"#] {
            do {
                _ = try await client(returning: json).destinations()
                XCTFail("expected an error for \(json)")
            } catch {
                XCTAssertEqual(error as? ESimError, .badResponse)
            }
        }
    }

    func testPriceText() {
        XCTAssertEqual(eSimPriceText(78), "HK$78")
        XCTAssertEqual(eSimPriceText(78.5), "HK$78.5")
    }
}

final class ESimDurationBandTests: XCTestCase {
    func testBandsPartitionTripLengths() {
        let cases: [(Int?, ESimDurationBand)] = [
            (1, .upTo3), (3, .upTo3), (4, .from4to7), (7, .from4to7),
            (8, .from8to15), (15, .from8to15), (16, .from16), (365, .from16),
        ]
        for (days, band) in cases {
            let matching = ESimDurationBand.allCases.filter { $0 != .any && $0.matches(days: days) }
            XCTAssertEqual(matching, [band], "\(days!) days")
        }
    }

    func testAnyKeepsEverythingButOtherBandsDropUnknownDurations() {
        XCTAssertTrue(ESimDurationBand.any.matches(days: nil))
        XCTAssertFalse(ESimDurationBand.upTo3.matches(days: nil))
    }
}
