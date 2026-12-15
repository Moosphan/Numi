import WidgetKit
import SwiftUI

private struct Entry: TimelineEntry {
    let date = Date()
    var values: [String: String] = [:]
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry() }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let defaults = UserDefaults(suiteName: "group.com.numi.shared")
        let now = Date()
        let day = Calendar.current.startOfDay(for: now)
        let current = defaults?.object(forKey: "widget.day") as? Date == day
        let values = defaults?.dictionary(forKey: "widget.info") as? [String: String] ?? [:]
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: day) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: [Entry(values: current ? values : [:])], policy: .after(midnight)))
    }
}

private struct QuickView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var scheme
    let entry: Entry
    let quick = URL(string: "numi://quick")!
    var body: some View {
        Group {
            if family == .accessoryCircular {
                Image(systemName: "plus.circle.fill").font(.title)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image("picnic-sticker1").resizable().scaledToFit().frame(width: 40, height: 40)
                        Spacer()
                        Text(entry.date, format: .dateTime.month().day()).font(.caption.bold())
                    }
                    Text(family == .systemMedium ? (entry.values["plans"] ?? "Numi  ••••") : (entry.values["today"] ?? "Numi  ••••")).font(.headline).privacySensitive()
                    if family == .systemLarge {
                        Text(entry.values["plans"] ?? "···").privacySensitive()
                        if let trend = entry.values["trend"] { Text(trend).font(.title2).privacySensitive() }
                        Spacer()
                    }
                    HStack {
                        Link(entry.values["quick"] ?? "＋ Numi", destination: quick)
                            .padding(8).background(Color(red: 1, green: 0.85, blue: 0.49), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(.black)
                        if family != .systemSmall {
                            Spacer()
                            Link(entry.values["templates"] ?? "☆", destination: URL(string: "numi://templates")!)
                        }
                    }
                }.font(.system(.subheadline, design: .rounded, weight: .bold)).minimumScaleFactor(0.65)
            }
        }.widgetURL(quick)
        .containerBackground(for: .widget) {
            scheme == .dark ? Color(red: 0.14, green: 0.13, blue: 0.12) : Color(red: 1, green: 0.97, blue: 0.9)
        }
    }
}

@main
struct NumiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NumiQuick", provider: Provider()) { QuickView(entry: $0) }
            .configurationDisplayName("Numi")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
    }
}
