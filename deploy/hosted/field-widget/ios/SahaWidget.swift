import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: Date())], policy: .never))
    }
}

@main
struct SahaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GudeFieldActions", provider: Provider()) { _ in
            ShortcutsRow(isWidget: true)
                .padding(10)
                .containerBackground(for: .widget) { FieldAction.visit.tint }
        }
        .configurationDisplayName("Güde Saha")
        .description("Servis oluşturun, fiş çekin veya satış teklifi hazırlayın.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}
