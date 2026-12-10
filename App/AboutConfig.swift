import Foundation
import DragonKit

// About-pane content. DragonKit v4 owns every row title, SF Symbol and ordering — this file
// supplies only URLs and proper nouns, so the pane cannot drift from the other Dragon apps.
// As of 4.0.0 the slots are closed by the initializer itself: an omitted licences page or an
// upstream project credited without a link is a compile error here rather than something found
// by putting five screenshots side by side.
// A local debug build is re-id'd to <release-id>.debug and stamped DragonBuildChannel = Debug
// by tools/build-debug.sh, so a test build still shows a distinct "ThatKey Debug" name.
enum AboutConfig {
    // The channel the build script stamped, not the bundle id's ".debug" suffix this used to
    // sniff. Two derivations of one fact drift; the kit owns this one as of DragonKit 3.3.0.
    private static let isDebugBuild = DragonAbout.isDebugBuild()
    static let appName = "ThatKey" + (isDebugBuild ? " Debug" : "")

    // No " Debug" appended here any more: DragonAbout.versionString() renders the channel
    // itself from DragonBuildChannel — "v2.11.1 Debug (183) · 2026-Aug-09 17:31:39 UTC".
    // Appending it again would put a second "Debug" after the timestamp, at the line's end.
    static var versionString: String {
        DragonAbout.versionString()
    }

    @MainActor
    static var content: AboutContent {
        AboutContent(
            appName: appName,
            versionString: versionString,
            // Single holder — and now the only form the kit offers. The dual-holder form would
            // also name the upstream project's copyright, but this app is an independent
            // reimplementation that uses no Yahoo! KeyKey source code
            // (docs/THIRD-PARTY-NOTICES.md) and disclaims affiliation (README.md) — so claiming a
            // Yahoo copyright over this binary would contradict both. That was this app's own
            // reading until DragonKit 4.0.0 adopted it kit-wide: copyright(original:years:holder:)
            // is gone and CONFORMANCE §R14 enforces the single holder, so this is no longer a
            // local decision KeyKey could drift back out of. §R14 and not §R13 — this cited R13
            // for one day, the number the rule was written as before dragon-kit renumbered it to
            // free R13 for a rule about the language picker. Both are live, so "correcting" this
            // back points at the wrong rule entirely. The lineage is carried by
            // originalWork below, and the New BSD notice for the Yahoo-derived Cangjie tables
            // lives on the licences page.
            copyright: DragonAbout.copyright(years: "2026", holder: "ThatKey"),
            // The repo is the website: no marketing site for this app. The kit checks the
            // support repo against this path, so both stay the same repo.
            websiteURL: URL(string: "https://github.com/Stoneip/thatkey-macos")!,
            supportURL: URL(string: "https://github.com/Stoneip/thatkey-macos/issues")!,
            // Third-party notices, chiefly OpenCC's Apache-2.0 licence and NOTICE, which that
            // licence requires ship with the app. Concept page for now (repo/…/licenses),
            // until the notices move somewhere browsable.
            licensesURL: URL(string: "https://github.com/Stoneip/thatkey-macos/licenses")!,
            license: "MIT",
            // One value, both rows: the upstream repository used to be a separate
            // `originalProjectURL:` argument beside this credit, and DragonKit 4.0.0 folded it in
            // because two apps passed the credit without the URL and shipped a "Based on" row
            // linking nowhere. It drives the Original project link and the Based on credit alike,
            // so they cannot disagree or go missing one at a time.
            originalWork: OriginalWork(
                name: "Yahoo! KeyKey",
                author: "ninjapanda · zonble",
                url: URL(string: "https://github.com/ninjapanda/YahooKeyKey")!
            ),
            // Attributions are name → licence, the kit's canon since 3.1.0: the thing's own name
            // as its authors spell it, then its licence. These were role labels paired with an
            // origin — L("keykey.about.cangjieTable") → "ibus-table-chinese" — on the reasoning
            // that an IME's data sources have no counterpart in the other apps, so they keep their
            // own localized keys. That reasoning was wrong on the canon's terms: a project name and
            // a licence identifier are proper nouns, not translatable prose. The three
            // keykey.about.* keys were deleted with the labels they fed.
            //
            // Every licence below is quoted from docs/THIRD-PARTY-NOTICES.md, never inferred — a
            // wrong licence here is an attribution error, not a cosmetic one. The Cangjie-5 table
            // has no SPDX identifier: its upstream header declares "LICENSE = Freely
            // redistributable without restriction", so it gets that phrase rather than an invented
            // id. It is specifically NOT GPL-3.0, which covers the surrounding ibus-table-chinese
            // repository packaging and not the one table this app bundles.
            attributions: [
                // Direct Swift macOS rebuild ThatKey forked from; CREDITS.md also links the repo.
                Attribution(name: "yahoo-keykey-2-macos", license: "MIT"),
                Attribution(name: "McBopomofo", license: "MIT"),
                Attribution(name: "ibus-table-chinese", license: "Freely redistributable without restriction"),
                Attribution(name: "OpenCC", license: "Apache-2.0"),
            ]
        )
    }
}
