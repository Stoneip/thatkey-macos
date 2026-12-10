import AppKit
import SwiftUI
import DragonKit

// Settings ▸ eSIM: browse ThateSIM's travel data plans without leaving ThatKey, then hand the
// purchase to thatesim.com in the user's browser. See ESimCatalog.swift for what this tab does
// and — more to the point for an input method — what it never does (no payment, no login, no
// background requests, nothing derived from typing).
struct ESimPane: SettingsPane {
    let id = "esim"
    let title = "keykey.pane.esim"
    let systemImage = "simcard"

    var paneBody: some View { ESimPaneView(model: .shared) }
}

/// Shared rather than `@State` in the view: the pane is rebuilt whenever the language changes
/// (see AppMenuController's panesBuilder), and a fresh model would throw away the fetched list
/// and the selection mid-browse — the same reason GeneralPane's InstallationModel is a singleton.
@MainActor
@Observable
final class ESimModel {
    static let shared = ESimModel()

    enum LoadState: Equatable {
        case idle, loading, loaded, failed
    }

    private(set) var destinations: [ESimDestination] = []
    private(set) var destinationsState: LoadState = .idle
    private(set) var plans: [ESimPlan] = []
    private(set) var plansState: LoadState = .idle
    var query = ""
    /// How many of the (price-sorted, band-filtered) plans are listed; "Show more" raises it.
    static let pageSize = 10
    private(set) var planLimit = ESimModel.pageSize
    var durationBand: ESimDurationBand = .any {
        didSet { if durationBand != oldValue { planLimit = Self.pageSize } }
    }
    var selectedSlug: String? {
        didSet {
            guard selectedSlug != oldValue else { return }
            Task { await loadPlans() }
        }
    }

    private let client: ESimClient

    init(client: ESimClient = .live(userAgent: "ThatKey/\(AboutConfig.versionString) (eSIM tab)")) {
        self.client = client
    }

    /// Popular trips first, in this order, when the catalog has them.
    static let popularCodes = ["jp", "kr", "th", "tw", "sg", "us", "gb", "cn"]

    var siteLocale: ESimSiteLocale {
        let code = LocalizationManager.shared.language.localeCode ?? Locale.preferredLanguages.first
        return ESimSiteLocale.resolve(languageCode: code)
    }

    var popular: [ESimDestination] {
        Self.popularCodes.compactMap { code in destinations.first { $0.code == code } }
    }

    var selectedDestination: ESimDestination? {
        selectedSlug.flatMap { slug in destinations.first { $0.slug == slug } }
    }

    /// The picker's rows: the search filter applied, with the current selection always kept so the
    /// picker never points at a row that is not there.
    var visibleDestinations: [ESimDestination] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var rows = destinations
        if !needle.isEmpty {
            rows = rows.filter {
                $0.nameZh.lowercased().contains(needle) || $0.nameEn.lowercased().contains(needle)
                    || $0.slug.contains(needle) || $0.code == needle
            }
        }
        if let selected = selectedDestination, !rows.contains(selected) { rows.insert(selected, at: 0) }
        return rows
    }

    /// Fetches the destination list the first time the tab is shown (and again after a failure).
    /// Nothing is requested until the user opens this tab.
    func loadDestinationsIfNeeded() async {
        guard destinationsState == .idle || destinationsState == .failed else { return }
        destinationsState = .loading
        do {
            destinations = try await client.destinations()
            destinationsState = .loaded
        } catch {
            destinationsState = .failed
        }
    }

    func loadPlans() async {
        guard let slug = selectedSlug else {
            plans = []
            plansState = .idle
            return
        }
        plansState = .loading
        plans = []
        planLimit = Self.pageSize
        do {
            let result = try await client.plans(slug: slug)
            // A slower, older request must not overwrite a newer selection's plans.
            guard slug == selectedSlug else { return }
            plans = result
            plansState = .loaded
        } catch {
            guard slug == selectedSlug else { return }
            plansState = .failed
        }
    }

    var filteredPlans: [ESimPlan] { plans.filter { durationBand.matches(days: $0.days) } }
    var visiblePlans: [ESimPlan] { Array(filteredPlans.prefix(planLimit)) }
    var hiddenPlanCount: Int { max(0, filteredPlans.count - planLimit) }

    func showMorePlans() { planLimit += Self.pageSize }

    func buy(_ plan: ESimPlan) {
        guard let url = ESimLinks.checkoutURL(sku: plan.sku, locale: siteLocale) else { return }
        NSWorkspace.shared.open(url)
    }

    func openBrowse() {
        let url = selectedSlug.flatMap { ESimLinks.destinationURL(slug: $0, locale: siteLocale) }
            ?? ESimLinks.browseURL(locale: siteLocale)
        if let url { NSWorkspace.shared.open(url) }
    }
}

private struct ESimPaneView: View {
    @Bindable var model: ESimModel

    var body: some View {
        DragonForm {
            DragonSection(LocalizedStringKey(L("keykey.esim.section"))) {
                Text(L("keykey.esim.intro"))
                    .dragonAnnotation(LocalizedStringKey(L("keykey.esim.privacy")))
            }

            DragonSection(LocalizedStringKey(L("keykey.esim.destination"))) {
                destinationControls
            }

            if model.selectedSlug != nil {
                DragonSection(LocalizedStringKey(L("keykey.esim.plans"))) {
                    plansContent
                }
            }

            DragonSection {
                Button(L("keykey.esim.browse")) { model.openBrowse() }
            }
        }
        .task { await model.loadDestinationsIfNeeded() }
    }

    @ViewBuilder
    private var destinationControls: some View {
        switch model.destinationsState {
        case .idle, .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L("keykey.esim.loading"))
            }
        case .failed:
            VStack(alignment: .leading, spacing: 8) {
                Text(L("keykey.esim.loadFailed"))
                Button(L("keykey.esim.retry")) { Task { await model.loadDestinationsIfNeeded() } }
            }
        case .loaded:
            let locale = model.siteLocale
            HStack(spacing: 6) {
                ForEach(model.popular) { destination in
                    Button(destination.name(for: locale)) { model.selectedSlug = destination.slug }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            TextField(L("keykey.esim.search"), text: $model.query)
            Picker(L("keykey.esim.destination"), selection: $model.selectedSlug) {
                Text(L("keykey.esim.choose")).tag(String?.none)
                ForEach(model.visibleDestinations) { destination in
                    Text(destination.name(for: locale)).tag(String?.some(destination.slug))
                }
            }
            if model.visibleDestinations.isEmpty {
                Text(L("keykey.esim.noMatches")).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var plansContent: some View {
        switch model.plansState {
        case .idle, .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L("keykey.esim.loading"))
            }
        case .failed:
            VStack(alignment: .leading, spacing: 8) {
                Text(L("keykey.esim.loadFailed"))
                Button(L("keykey.esim.retry")) { Task { await model.loadPlans() } }
            }
        case .loaded:
            if model.plans.isEmpty {
                Text(L("keykey.esim.noPlans")).foregroundStyle(.secondary)
            } else {
                let locale = model.siteLocale
                Picker(L("keykey.esim.duration"), selection: $model.durationBand) {
                    ForEach(ESimDurationBand.allCases, id: \.self) { band in
                        Text(L(band.labelKey)).tag(band)
                    }
                }
                if model.filteredPlans.isEmpty {
                    Text(L("keykey.esim.noPlans")).foregroundStyle(.secondary)
                }
                ForEach(model.visiblePlans) { plan in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.name(for: locale))
                            Text(plan.detailLine(daysFormat: L("keykey.esim.days")))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(eSimPriceText(plan.msrp)).monospacedDigit()
                        Button(L("keykey.esim.buy")) { model.buy(plan) }
                    }
                }
                if model.hiddenPlanCount > 0 {
                    Button(String(format: L("keykey.esim.showMore"), model.hiddenPlanCount)) {
                        model.showMorePlans()
                    }
                }
                Text(L("keykey.esim.buyHint"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
