import WidgetKit
import SwiftUI

private struct Entry: TimelineEntry {
    var date: Date
    var locale: Locale
    var metrics: WidgetSnapshot.Metrics?
    var growth: WidgetSnapshot.Growth?
    var sample = false
    var stale = false
    var protected = false
    var historicalCutoff: Date?

    static func example() -> Entry {
        let now = Date()
        return Entry(date: now, locale: .autoupdatingCurrent,
            metrics: .init(today: "¥38.50", available: "¥1,286.00", dailyAllowance: "¥85.73", weekly: "¥306.50",
                           changeDirection: .down, changeAmount: "¥42.80",
                           dailyAmounts: [2400, 6200, 3100, 8800, 1600, 4700, 3850],
                           nextDate: Calendar.current.date(byAdding: .day, value: 2, to: now), nextAmount: "¥18.00"),
            growth: .init(days: 28, active: true, badges: 6, stage: 1), sample: true)
    }
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .example() }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? .example() : entry(at: Date(), snapshot: readSnapshot()))
    }

    private func readSnapshot() -> WidgetSnapshot? {
        guard let file = WidgetSnapshot.file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    private func entry(at date: Date, snapshot: WidgetSnapshot?) -> Entry {
        guard let snapshot else { return Entry(date: date, locale: .autoupdatingCurrent, stale: true) }
        let locale = Locale(identifier: snapshot.locale)
        let growth = snapshot.companion(at: date, calendar: .current)
        switch snapshot.display(at: date, calendar: .current) {
        case .current(let metrics):
            return Entry(date: date, locale: locale, metrics: metrics, growth: growth)
        case .yesterday(let cutoff, let spending):
            return Entry(date: date, locale: locale, metrics: spending, historicalCutoff: cutoff)
        case .stale:
            return Entry(date: date, locale: locale, stale: true)
        case .hidden, .protected:
            return Entry(date: date, locale: locale, growth: growth, protected: snapshot.protected)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        let snapshot = readSnapshot()
        let dates = snapshot?.timelineDates(from: now, calendar: .current) ?? [now]
        let retry = dates.dropFirst().first ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: dates.map { entry(at: $0, snapshot: snapshot) }, policy: .after(retry)))
    }
}

private struct QuickView: View {
    var companion = false
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var scheme
    let entry: Entry
    private let quick = WidgetDestination.quick.url
    private let templates = WidgetDestination.templates.url
    private var historical: Bool { entry.historicalCutoff != nil }
    private var defaultLink: URL {
        if companion { return WidgetDestination.growth.url }
        if family == .accessoryCircular { return quick }
        if entry.stale || historical { return WidgetDestination.refresh.url }
        return entry.metrics == nil ? quick : WidgetDestination.today.url
    }
    private var small: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }
    private var dark: Bool { scheme == .dark }
    private var paper: Color { dark ? Color(0x302922) : Color(0xFFF8E8) }
    private var ink: Color { dark ? Color(0xFFF2D7) : Color(0x492F22) }
    private var muted: Color { dark ? Color(0xD6C3A6) : Color(0x805D47) }
    private var butter: Color { Color(0xFFD36C) }
    private var green: Color { dark ? Color(0xB5D499) : Color(0x8AB77B) }
    private var accent: Color { dark ? Color(0xFFB87E) : Color(0xAE481E) }
    private func font(_ size: CGFloat) -> Font { .custom("NumiPicnic-Bold", fixedSize: size) }

    private func label(_ key: String) -> String {
        let locale = entry.locale
        let code = locale.language.languageCode?.identifier
        let lang = code == "zh" ? (locale.language.script?.identifier == "Hant" ? "zh-Hant" : "zh-Hans") : (code == "ja" ? "ja" : "en")
        let bundle = Bundle.main.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    private func art(_ name: String) -> some View {
        let file = Bundle.main.url(forResource: "picnic-" + name, withExtension: "png")
        let image = file.flatMap { UIImage(contentsOfFile: $0.path) }
        return Image(uiImage: image ?? UIImage()).renderingMode(.original).resizable().scaledToFit()
            .accessibilityHidden(true)
    }

    var body: some View {
        Group {
            if companion {
                growthView
            } else if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "square.and.pencil").font(.system(size: 28, weight: .semibold, design: .rounded))
                }.accessibilityLabel(label("record"))
            } else {
                VStack(alignment: .leading, spacing: large ? 10 : 5) {
                    if let metrics = entry.metrics {
                        overview(metrics).privacySensitive()
                        if large {
                            Link(destination: historical ? WidgetDestination.throughYesterday.url : WidgetDestination.week.url) {
                                chart(metrics).contentShape(Rectangle())
                            }.privacySensitive()
                            if historical {
                                refreshRow
                            } else {
                                Link(destination: metrics.leadingCategory == nil ? WidgetDestination.upcoming.url : WidgetDestination.category.url) {
                                    payment(metrics).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                }.privacySensitive()
                            }
                        }
                    } else {
                        privateView
                    }
                    Spacer(minLength: 0)
                    actions
                }
                .lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(ink)
                .padding(.horizontal, small ? 13 : 16)
                .padding(.vertical, large ? 16 : 12)
            }
        }
        .widgetURL(defaultLink)
        .containerBackground(for: .widget) { paper }
    }

    private var growthView: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let growth = entry.growth {
                HStack(spacing: 3) {
                    Text(String(growth.days) + " " + label("days")).font(font(22))
                        .lineLimit(1).minimumScaleFactor(0.55)
                    Spacer(minLength: 1)
                    art("medal").frame(width: 18, height: 20)
                    Text(String(growth.badges)).font(font(14)).fixedSize()
                        .accessibilityLabel(String(growth.badges) + " " + label("badges"))
                }
                art(growth.active ? (growth.stage > 1 ? "scene2" : "scene0") : "scene3")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(label(growth.active ? "recorded" : "greeting")).font(font(13))
                    .lineLimit(1).minimumScaleFactor(0.75)
            } else {
                art("scene3").frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(label("growthOff")).font(font(13))
            }
        }.foregroundStyle(ink).padding(14).privacySensitive()
    }

    private var refreshRow: some View {
        Link(destination: WidgetDestination.refresh.url) {
            HStack(spacing: 8) {
                art("scene3").frame(width: 48, height: 42)
                Text(label("refreshToday")).font(font(15))
                Spacer(minLength: 0)
                Text("›").font(font(23))
            }
            .foregroundStyle(accent)
            .padding(.horizontal, 10)
            .background(butter.opacity(0.18), in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
    }

    private var refreshLink: some View {
        Link(destination: WidgetDestination.refresh.url) {
            Text(label("update")).font(font(12)).foregroundStyle(accent)
                .padding(.horizontal, small ? 5 : 9).frame(height: small ? 35 : 24)
                .background(butter.opacity(0.28), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var stamp: some View {
        HStack(spacing: 5) {
            if let cutoff = entry.historicalCutoff {
                HStack(spacing: 4) {
                    Text(cutoff, format: .dateTime.month(.defaultDigits).day().locale(entry.locale))
                    let time = cutoff.formatted(.dateTime.hour().minute().locale(entry.locale))
                    Text(String(format: label("asOf"), time))
                }
                .font(font(12)).foregroundStyle(muted)
                if !small && !large { refreshLink }
            } else {
                Text(entry.date, format: .dateTime.month(.defaultDigits).day().locale(entry.locale))
                    .font(font(12)).foregroundStyle(muted)
            }
            if entry.sample {
                Text(label("sample")).font(font(10)).foregroundStyle(accent)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 5))
            }
        }
    }

    private func overview(_ metrics: WidgetSnapshot.Metrics) -> some View {
        VStack(alignment: .leading, spacing: small ? 4 : 7) {
            HStack(spacing: 4) {
                stamp
                if !small && !large {
                    Spacer(minLength: 0)
                    art("scene0").frame(width: 50, height: 31)
                }
            }
            HStack(spacing: 10) {
                Link(destination: historical ? WidgetDestination.yesterday.url : WidgetDestination.today.url) {
                    metric(historical ? "yesterday" : "today", metrics.today, highlighted: true).contentShape(Rectangle())
                }
                if historical {
                    if !small && !large {
                        Link(destination: WidgetDestination.throughYesterday.url) {
                            metric("previousWeek", metrics.weekly, highlighted: false).contentShape(Rectangle())
                        }
                    }
                } else if !small {
                    let destination: WidgetDestination = metrics.dailyAllowance == nil ? .month : .budget
                    Link(destination: destination.url) {
                        metric(metrics.dailyAllowance == nil ? "month" : "daily", metrics.dailyAllowance ?? metrics.monthly, highlighted: false)
                            .contentShape(Rectangle())
                    }
                }
            }
            if small && !historical, let daily = metrics.dailyAllowance {
                Link(destination: WidgetDestination.budget.url) {
                    HStack(spacing: 5) {
                        Text(label("daily")).font(font(11)).foregroundStyle(muted)
                        Text(daily).font(font(13))
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if large {
                art("scene0").frame(width: historical ? 82 : 62, height: historical ? 58 : 38)
                    .offset(x: 4, y: -6).allowsHitTesting(false)
            }
        }
    }

    private func metric(_ title: String, _ value: String?, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                Text(label(title)).font(font(13)).foregroundStyle(muted)
                if small {
                    Spacer(minLength: 0)
                    art("scene0").frame(width: 43, height: 26)
                }
            }
            Text(value ?? label("missing"))
                .font(font(small ? 24 : 23)).minimumScaleFactor(0.48)
                .background(alignment: .bottom) {
                    if highlighted {
                        RoundedRectangle(cornerRadius: 4).fill(butter.opacity(dark ? 0.32 : 0.75))
                            .frame(height: 8).rotationEffect(.degrees(-2)).offset(y: -2)
                    }
                }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    private func chart(_ metrics: WidgetSnapshot.Metrics) -> some View {
        VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label(historical ? "previousWeek" : "week")).font(font(13)).foregroundStyle(muted)
                Spacer(minLength: 0)
                Text(metrics.weekly ?? label("missing")).font(font(16))
            }
            if let direction = metrics.changeDirection, let amount = metrics.changeAmount {
                let change = direction == .flat ? label("flat") : String(format: label(direction.rawValue), amount)
                Text(change).font(font(11)).foregroundStyle(direction == .up ? accent : muted)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if metrics.dailyAmounts.count == 7 {
                let values = metrics.dailyAmounts.map(Double.init)
                let high = max(0, values.max() ?? 0)
                let low = min(0, values.min() ?? 0)
                let scale = max(1, high - low)
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        let value = values[i]
                        let day = Calendar.current.date(byAdding: .day, value: i - 6, to: entry.historicalCutoff ?? entry.date) ?? entry.date
                        VStack(spacing: 3) {
                            GeometryReader { box in
                                let range = max(0, box.size.height - 3)
                                let height = max(3, range * abs(value) / scale)
                                let baseline = high == 0 && low == 0 ? range : range * high / scale
                                let fill = value < 0 ? accent : (i == 6 ? butter : green)
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(value == 0 ? muted.opacity(0.25) : fill)
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(ink.opacity(0.75), lineWidth: 1.2))
                                    .frame(width: 19, height: height)
                                    .position(x: box.size.width / 2, y: baseline + 1.5 + (value < 0 ? 1 : -1) * (height - 3) / 2)
                            }
                            Text(day, format: .dateTime.day().locale(entry.locale)).font(font(11))
                                .foregroundStyle(i == 6 ? ink : muted)
                        }
                    }
                }.accessibilityHidden(true)
            }
        }
        .padding(11)
        .background(ink.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
    }

    private func payment(_ metrics: WidgetSnapshot.Metrics) -> some View {
        HStack(spacing: 8) {
            art("scene2").frame(width: 47)
            if let date = metrics.nextDate, let amount = metrics.nextAmount {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(label("next"))
                        Text(date, format: .dateTime.month(.defaultDigits).day().locale(entry.locale))
                    }.font(font(11)).foregroundStyle(muted)
                    Text(metrics.nextName ?? label("music")).font(font(15))
                }
                Spacer(minLength: 2)
                Text(amount).font(font(16)).foregroundStyle(accent).layoutPriority(1)
            } else if let category = metrics.leadingCategory, let amount = metrics.leadingAmount {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label("leading")).font(font(11)).foregroundStyle(muted)
                    Text(category).font(font(15))
                }
                Spacer(minLength: 2)
                Text(amount).font(font(16)).foregroundStyle(accent).layoutPriority(1)
            } else {
                Text(label("none")).font(font(13)).foregroundStyle(muted)
            }
        }.frame(height: 43)
    }

    private var privateView: some View {
        VStack(alignment: .leading, spacing: 4) {
            stamp
            if large {
                art("scene3").frame(maxWidth: .infinity, maxHeight: 140)
            }
            Text(label(entry.stale ? (small ? "update" : "refresh") : entry.protected ? "lock" : "hidden"))
                .font(font(small ? 15 : 19)).lineLimit(2).padding(.trailing, small ? 51 : (large ? 0 : 88))
            if !entry.protected && !entry.stale && !small {
                Text(label("hint")).font(font(12)).foregroundStyle(muted).lineLimit(2).padding(.trailing, large ? 0 : 88)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .trailing) {
            if !large { art("scene3").frame(width: small ? 58 : 90).offset(x: 4, y: 5) }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Link(destination: quick) {
                Text("＋ " + label("record")).font(font(small && historical ? 13 : 15)).foregroundStyle(Color(0x472C1C))
                    .padding(.horizontal, 5)
                    .frame(maxWidth: .infinity).frame(height: 35)
                    .background(butter, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(0x664027), lineWidth: 1.5))
            }
            if small && historical {
                refreshLink.frame(minHeight: 35)
            } else if !small {
                Link(destination: templates) {
                    HStack(spacing: 5) {
                        art("bookmark").frame(width: 17, height: 17)
                        Text(label("template")).font(font(14)).foregroundStyle(ink)
                    }.frame(maxWidth: .infinity).frame(height: 35)
                     .background(ink.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
                     .overlay(RoundedRectangle(cornerRadius: 12).stroke(muted.opacity(0.6), lineWidth: 1.3))
                }
            }
        }
    }
}

private extension Color {
    init(_ rgb: Int) {
        self.init(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

@main
struct NumiWidgets: WidgetBundle {
    var body: some Widget {
        NumiWidget()
        GrowthWidget()
    }
}

struct GrowthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NumiGrowth", provider: Provider()) { QuickView(companion: true, entry: $0) }
            .configurationDisplayName("growthTitle")
            .description("growthHint")
            .contentMarginsDisabled()
            .supportedFamilies([.systemSmall])
    }
}

struct NumiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NumiQuick", provider: Provider()) { QuickView(entry: $0) }
            .configurationDisplayName("Numi")
            .description("desc")
            .contentMarginsDisabled()
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
    }
}
