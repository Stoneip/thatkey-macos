import Foundation

// The eSIM tab's non-UI logic: the public ThateSIM (thatesim.com) catalog client, the models it
// decodes, and the URL builders that hand a purchase over to the user's browser.
//
// What this file deliberately does NOT do:
//  - It never sees a payment, a login or an order. ThatKey only LISTS plans; "Buy" opens
//    thatesim.com's own checkout (Google sign-in + Stripe) in the default browser, so no
//    credentials, card data or QR codes ever pass through an input method.
//  - It never runs on its own. `ESimClient` is called only when the user opens Settings ▸ eSIM
//    and picks a destination: no background polling, no telemetry, and nothing derived from what
//    the user types (an IME sees every keystroke, so this is a hard rule — see README ▸ Privacy).
//
// Foundation only, so it is symlinked into Packages/KeyKeyApp and unit-tested there.

/// A country or region ThateSIM sells data plans for (`GET /api/destinations`).
struct ESimDestination: Decodable, Identifiable, Equatable, Sendable {
    let code: String
    let slug: String
    let nameZh: String
    let nameEn: String
    /// Cheapest plan's retail price in HKD, when the catalog provides one.
    let fromMsrp: Double?

    var id: String { slug }

    /// The name to show for a site locale: Chinese (traditional, the only Chinese the catalog
    /// carries) for the zh-* sites, English for everyone else.
    func name(for locale: ESimSiteLocale) -> String {
        locale.usesChineseNames && !nameZh.isEmpty ? nameZh : nameEn
    }
}

/// One purchasable plan (`GET /api/destinations?slug=…`). Only the fields the tab shows.
struct ESimPlan: Decodable, Identifiable, Equatable, Sendable {
    let sku: String
    let nameZh: String
    let nameEn: String
    /// Retail price in HKD. ThateSIM shows the customer's local currency at checkout.
    let msrp: Double
    let days: Int?
    let data: String?
    let networksText: String?

    var id: String { sku }

    func name(for locale: ESimSiteLocale) -> String {
        locale.usesChineseNames && !nameZh.isEmpty ? nameZh : nameEn
    }

    /// "5 GB · 7 days · Softbank KDDI", skipping whatever the catalog left out.
    func detailLine(daysFormat: String) -> String {
        var parts: [String] = []
        if let data, !data.isEmpty { parts.append(data) }
        if let days { parts.append(String(format: daysFormat, days)) }
        if let networksText, !networksText.isEmpty { parts.append(networksText) }
        return parts.joined(separator: " · ")
    }
}

/// Japan alone has ~850 plans, so the tab narrows by trip length before listing anything.
enum ESimDurationBand: CaseIterable, Sendable {
    case any, upTo3, from4to7, from8to15, from16

    func matches(days: Int?) -> Bool {
        guard self != .any else { return true }
        guard let days else { return false }
        switch self {
        case .any: return true
        case .upTo3: return days <= 3
        case .from4to7: return (4...7).contains(days)
        case .from8to15: return (8...15).contains(days)
        case .from16: return days >= 16
        }
    }

    /// The .strings key for this band's label.
    var labelKey: String {
        switch self {
        case .any: "keykey.esim.duration.any"
        case .upTo3: "keykey.esim.duration.upTo3"
        case .from4to7: "keykey.esim.duration.4to7"
        case .from8to15: "keykey.esim.duration.8to15"
        case .from16: "keykey.esim.duration.16plus"
        }
    }
}

/// The language prefixes thatesim.com serves (`/zh-hk/`, `/zh-cn/`, `/en/`, `/ja/`, `/ko/`).
enum ESimSiteLocale: String, CaseIterable, Sendable {
    case zhHK = "zh-hk"
    case zhCN = "zh-cn"
    case en
    case ja
    case ko

    var usesChineseNames: Bool { self == .zhHK || self == .zhCN }

    /// Maps a ThatKey / system language code (`zh-Hant`, `zh-Hans`, `ja`, `en-US`, `zh-Hant-HK`…)
    /// to the closest ThateSIM site. Anything ThateSIM has no site for (es, fr, ru…) gets English.
    static func resolve(languageCode: String?) -> ESimSiteLocale {
        guard let raw = languageCode?.lowercased(), !raw.isEmpty else { return .en }
        if raw.hasPrefix("zh") {
            // Traditional script, or a traditional-script region, → the Hong Kong site.
            if raw.contains("hant") || raw.contains("-hk") || raw.contains("-tw") || raw.contains("-mo") {
                return .zhHK
            }
            return .zhCN
        }
        if raw.hasPrefix("ja") { return .ja }
        if raw.hasPrefix("ko") { return .ko }
        return .en
    }
}

enum ESimError: Error, Equatable {
    case badSlug
    case badResponse
    case server(Int)
}

/// URL construction for the hand-off to the browser. All of it is plain `https://thatesim.com`.
enum ESimLinks {
    static let site = URL(string: "https://thatesim.com")!
    /// Attribution for ThateSIM's own analytics. A fixed tag, never a user or device id.
    static let referrer = "thatkey"

    /// A destination slug is a lowercase ASCII path segment (`japan`, `hong-kong`). Anything else
    /// is refused rather than escaped, so a hostile or corrupted catalog row cannot steer the
    /// browser to another path on the site.
    static func isValidSlug(_ slug: String) -> Bool {
        guard !slug.isEmpty, slug.count <= 64 else { return false }
        return slug.unicodeScalars.allSatisfy {
            ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39) || $0 == "-"
        }
    }

    /// A SKU is an opaque catalog id (`eSIM_B4t54_JP_5DG5`): letters, digits, `_`, `-`, `.`.
    static func isValidSKU(_ sku: String) -> Bool {
        guard !sku.isEmpty, sku.count <= 96 else { return false }
        return sku.unicodeScalars.allSatisfy {
            ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x41 && $0.value <= 0x5A)
                || ($0.value >= 0x30 && $0.value <= 0x39) || $0 == "_" || $0 == "-" || $0 == "."
        }
    }

    private static func make(_ path: String, _ items: [URLQueryItem]) -> URL? {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "thatesim.com"
        parts.path = path
        parts.queryItems = items + [URLQueryItem(name: "ref", value: referrer)]
        return parts.url
    }

    /// The site's home / destination index.
    static func browseURL(locale: ESimSiteLocale) -> URL? {
        make("/\(locale.rawValue)/destinations/", [])
    }

    /// A country's plan page.
    static func destinationURL(slug: String, locale: ESimSiteLocale) -> URL? {
        guard isValidSlug(slug) else { return nil }
        return make("/\(locale.rawValue)/\(slug)-esim/", [])
    }

    /// The checkout page for one plan: ThateSIM asks for Google sign-in and takes payment itself.
    static func checkoutURL(sku: String, locale: ESimSiteLocale) -> URL? {
        guard isValidSKU(sku) else { return nil }
        return make("/\(locale.rawValue)/checkout/", [URLQueryItem(name: "sku", value: sku)])
    }
}

/// Reads the public, unauthenticated catalog. `fetch` is injectable so tests need no network.
struct ESimClient: Sendable {
    var fetch: @Sendable (URL) async throws -> Data

    private struct DestinationsEnvelope: Decodable {
        let success: Bool
        let destinations: [ESimDestination]?
    }

    private struct PlansEnvelope: Decodable {
        let success: Bool
        let products: [ESimPlan]?
    }

    func destinations() async throws -> [ESimDestination] {
        guard let url = URL(string: "https://thatesim.com/api/destinations") else { throw ESimError.badResponse }
        let envelope = try Self.decode(DestinationsEnvelope.self, from: try await fetch(url))
        guard envelope.success, let list = envelope.destinations else { throw ESimError.badResponse }
        // Drop rows whose slug could not be turned into a safe URL; they could never be bought.
        return list.filter { ESimLinks.isValidSlug($0.slug) }
    }

    func plans(slug: String) async throws -> [ESimPlan] {
        guard ESimLinks.isValidSlug(slug),
              let url = URL(string: "https://thatesim.com/api/destinations?slug=\(slug)")
        else { throw ESimError.badSlug }
        let envelope = try Self.decode(PlansEnvelope.self, from: try await fetch(url))
        guard envelope.success, let list = envelope.products else { throw ESimError.badResponse }
        return list
            .filter { ESimLinks.isValidSKU($0.sku) && $0.msrp > 0 }
            .sorted { $0.msrp < $1.msrp }
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        // A fresh decoder per call: JSONDecoder is not Sendable, so a shared static would be a
        // strict-concurrency warning for no real saving.
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        do { return try decoder.decode(type, from: data) } catch { throw ESimError.badResponse }
    }

    /// The production client. An ephemeral session: no cookies, no disk cache, no credentials,
    /// nothing remembered between requests, and a short timeout so a dead network never hangs
    /// the Settings window.
    static func live(userAgent: String) -> ESimClient {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpAdditionalHeaders = ["User-Agent": userAgent, "Accept": "application/json"]
        let session = URLSession(configuration: config)
        return ESimClient { url in
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { throw ESimError.badResponse }
            guard (200..<300).contains(http.statusCode) else { throw ESimError.server(http.statusCode) }
            return data
        }
    }
}

/// Formats an HKD retail price: "HK$78" (whole dollars) or "HK$78.5".
func eSimPriceText(_ msrp: Double) -> String {
    let whole = msrp.rounded() == msrp
    return whole ? "HK$\(Int(msrp))" : String(format: "HK$%.1f", msrp)
}
