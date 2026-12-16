import SwiftUI
import NumiCore

struct YearbookSheet: View {
    let load: () async throws -> YearbookInput
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var input: YearbookInput?
    @State private var years: [Int] = []
    @State private var selected = 0
    @State private var loading = true
    @State private var failed = false
    @State private var report: Yearbook?
    @State private var hideAmounts = true
    @State private var hideBrands = true
    @State private var image: Image?
    @State private var rendered: Preview?
    @AppStorage(NumiCompanion.enabledKey) private var companion = true

    private struct Preview: Equatable {
        let year: Int
        let amounts: Bool
        let brands: Bool
        let companion: Bool
    }

    private var preview: Preview {
        Preview(year: selected, amounts: !privacy.isHidden && !hideAmounts,
                brands: !privacy.isHidden && !hideBrands, companion: companion)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(NumiLocalized.string("year.title")).font(NumiFont.title)
                Spacer()
                if !years.isEmpty {
                    Picker(NumiLocalized.string("year.title"), selection: $selected) {
                        ForEach(years, id: \.self) { year in Text(String(year)).tag(year) }
                    }.pickerStyle(.menu).accessibilityIdentifier("year.select")
                }
                Button { dismiss() } label: {
                    NumiSymbol(systemName: "xmark", size: 20).frame(width: 44, height: 44)
                }.buttonStyle(NumiPressStyle()).accessibilityLabel(NumiLocalized.string("common.cancel"))
                    .accessibilityIdentifier("year.close")
            }.padding(.horizontal, 16).padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if loading { ProgressView().frame(maxWidth: .infinity) }
                    else if failed { Text(NumiLocalized.string("year.failed")) }
                    else if let report, report.year == selected, let input {
                        VStack(spacing: 6) {
                            Toggle(NumiLocalized.string("year.hide"), isOn: $hideAmounts)
                                .accessibilityIdentifier("year.hide")
                            Toggle(NumiLocalized.string("year.private"), isOn: $hideBrands)
                                .accessibilityIdentifier("year.private")
                        }.disabled(privacy.isHidden).font(NumiFont.bodySmall).padding(12).numiCard()
                        let poster = YearbookPoster(report: report, through: input.now, calendar: input.calendar,
                                                   amounts: preview.amounts, brands: preview.brands,
                                                   companion: companion)
                        poster
                        #if os(iOS)
                        Group {
                            if rendered == preview, let image {
                                let title = NumiLocalized.string("year.share")
                                ShareLink(item: image, preview: SharePreview(title, image: image)) {
                                    Label(title, picnicSymbol: "square.and.arrow.up")
                                }.buttonStyle(NumiActionStyle()).accessibilityIdentifier("year.share")
                            } else if rendered == preview {
                                Text(NumiLocalized.string("nm.unavailable"))
                            } else { ProgressView() }
                        }
                        .task(id: preview) { @MainActor in
                            let key = preview
                            await Task.yield()
                            guard !Task.isCancelled else { return }
                            let renderer = ImageRenderer(content: poster.frame(width: 390).dynamicTypeSize(.large))
                            renderer.scale = 3
                            image = renderer.uiImage.map { Image(uiImage: $0) }
                            rendered = key
                        }
                        #endif
                        Text(NumiLocalized.string("year.scope")).font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textSecondary)
                    } else {
                        NumiCompanion(.empty, size: 100).frame(maxWidth: .infinity)
                        Text(NumiLocalized.string("year.empty")).frame(maxWidth: .infinity)
                            .accessibilityIdentifier("year.empty")
                    }
                }.padding(16)
            }.accessibilityIdentifier("year.scroll")
        }.background(NumiColor.surfacePage)
        .onChange(of: privacy.isHidden) { _, hidden in
            if hidden { hideAmounts = true; hideBrands = true }
        }
        .task {
            do {
                let ledger = try await load()
                let (source, choices) = try await Task.detached {
                    let source = try ledger.including(LedgerBackup().wishes(for: ledger.ledgerID))
                    return (source, source.years)
                }.value
                guard !Task.isCancelled else { return }
                input = source
                years = choices
                selected = choices.first ?? 0
            } catch { failed = true; loading = false }
        }
        .task(id: selected) {
            guard let input, selected != 0 else { return }
            loading = true
            failed = false
            image = nil
            rendered = nil
            let year = selected
            let job = Task.detached(priority: .userInitiated) { try input.report(year: year) }
            do {
                let result = try await withTaskCancellationHandler(operation: { try await job.value },
                                                                   onCancel: { job.cancel() })
                guard !Task.isCancelled else { return }
                withAnimation(NumiMotion.panel(reduce: reduce)) { report = result; loading = false }
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                loading = false
            }
        }
    }
}

private struct YearbookPoster: View {
    let report: Yearbook
    let through: Date
    let calendar: Calendar
    let amounts: Bool
    let brands: Bool
    let companion: Bool

    private func money(_ value: Money) -> String {
        PrivacyAmountDisplayPolicy(isHidden: !amounts).display(value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(report.year) + "  /  NUMI").font(NumiFont.bodyStrong).foregroundStyle(NumiColor.accentDeep)
                    Text(NumiLocalized.string(report.keyword)).font(NumiFont.rounded(size: 26, weight: .bold))
                    Text(NumiLocalized.string("year.days", report.days, report.totals.recordCount))
                        .font(NumiFont.bodySmall)
                    if report.year == calendar.component(.year, from: through) {
                        Text(NumiLocalized.string("year.through", through.formatted(date: .numeric, time: .omitted)))
                            .font(NumiFont.caption).foregroundStyle(NumiColor.textSecondary)
                    }
                }
                Spacer(minLength: 0)
                if companion {
                    PicnicArt.image("scene1").resizable().scaledToFit().frame(width: 92).accessibilityHidden(true)
                }
            }
            if companion && report.longest >= 7 {
                line("medal", NumiLocalized.string("moment.week"), NumiLocalized.string("year.run", report.longest))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(NumiLocalized.string("year.net")).font(NumiFont.bodySmall)
                Text(money(report.totals.expense)).font(NumiFont.rounded(size: 29, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.45).accessibilityIdentifier("year.net")
                line("growth", NumiLocalized.string("year.balance"), money(report.totals.balance))
                if let allocated = report.allocated {
                    line("goldHeart", NumiLocalized.string("year.allocated"), money(allocated))
                }
            }.padding(14).background(NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: NumiRadius.field))
            if brands, let merchant = report.merchant {
                line("tag", NumiLocalized.string("year.merchant") + " · " + merchant.brand.displayName,
                     money(merchant.amount), brand: merchant.brand)
            }
            if let largest = report.largest {
                let label = brands ? largest.brand?.displayName : nil
                line("receipt", [NumiLocalized.string("year.max"), label].compactMap { $0 }.joined(separator: " · "),
                     money(largest.amount), brand: brands ? largest.brand : nil)
            }
            line("repeat", NumiLocalized.string("year.plans", report.planCount), money(report.subscriptions))
            if let lightest = report.lightest {
                line("calendar", NumiLocalized.string("year.light", lightest.month), money(lightest.amount))
            }
            if !report.topics.isEmpty {
                Text(NumiLocalized.string("year.topics")).numiSectionHeading()
                ForEach(Yearbook.Topic.allCases, id: \.self) { topic in
                    if let net = report.topics[topic] {
                        line(topic.icon, NumiLocalized.string("year." + topic.rawValue), money(net))
                    }
                }
            }
            HStack {
                PicnicIcon(name: "seal", size: 28)
                Text(NumiLocalized.string("year.sign")).font(NumiFont.footnote)
            }.foregroundStyle(NumiColor.accentDeep).frame(maxWidth: .infinity)
        }.foregroundStyle(NumiColor.textPrimary).padding(18).numiCard().padding(6)
            .background(NumiColor.surfacePage)
    }

    private func line(_ icon: String, _ label: String, _ value: String, brand: PlanBrand? = nil) -> some View {
        HStack(spacing: 8) {
            if let brand { PlanSymbolBadge(iconName: "tag.fill", logo: .brand(brand.id), size: 32) }
            else { PicnicIcon(name: icon, size: 26) }
            Text(label).font(NumiFont.bodySmall)
            Spacer(minLength: 0)
            Text(value).font(NumiFont.bodyStrong).multilineTextAlignment(.trailing)
                .lineLimit(2).minimumScaleFactor(0.65)
        }.accessibilityElement(children: .combine)
    }
}
