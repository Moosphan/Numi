import Foundation
import NumiCore

struct PlanBrand: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let aliases: String
    let category: String
    let english: String?
    let traditional: String?

    var displayName: String { label(in: NumiLocalized.currentLocale) }

    func label(in locale: Locale) -> String {
        guard locale.language.languageCode == .chinese else { return english ?? name }
        return locale.language.script?.identifier == "Hant" ? (traditional ?? name) : name
    }

    var url: URL? { Bundle.module.url(forResource: id, withExtension: "png", subdirectory: "PlanLogos") }

    func matches(_ text: String) -> Bool {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || [name, aliases, id, english ?? "", traditional ?? ""].contains { $0.localizedStandardContains(query) }
    }
}

enum PlanLogoCatalog {
    static let brands: [PlanBrand] = {
        guard let url = Bundle.module.url(forResource: "catalog", withExtension: "json", subdirectory: "PlanLogos"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([PlanBrand].self, from: data)) ?? []
    }()

    // Never resolve a file path directly from a restored backup.
    static let byID = Dictionary(uniqueKeysWithValues: brands.map { ($0.id, $0) })
    static let categories = brands.reduce(into: [String]()) { result, brand in
        if !result.contains(brand.category) { result.append(brand.category) }
    }
}
