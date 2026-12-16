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

    fileprivate func searchRank(_ query: String) -> Int? {
        let names = [name, english, traditional].compactMap { $0?.filter { !$0.isWhitespace } }
        if names.contains(where: { $0.localizedCaseInsensitiveCompare(query) == .orderedSame }) { return 0 }
        if names.contains(where: { $0.localizedStandardContains(query) }) { return 1 }
        return aliases.localizedStandardContains(query) || id.localizedStandardContains(query) ? 2 : nil
    }
}

enum PlanLogoCatalog {
    static let brands: [PlanBrand] = {
        guard let url = Bundle.module.url(forResource: "catalog", withExtension: "json", subdirectory: "PlanLogos"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([PlanBrand].self, from: data)) ?? []
    }()

    // Keep a product ahead of related plans, e.g. QQ before QQ Music and 抖音 before 抖音音乐.
    static func search(_ text: String) -> [PlanBrand] {
        let query = text.filter { !$0.isWhitespace }
        guard !query.isEmpty else { return brands }
        var groups = [[PlanBrand]](repeating: [], count: 3)
        for brand in brands {
            if let rank = brand.searchRank(query) { groups[rank].append(brand) }
        }
        return groups.flatMap { $0 }
    }

    // Never resolve a file path directly from a restored backup.
    static let byID = Dictionary(uniqueKeysWithValues: brands.map { ($0.id, $0) })
    static let categories = brands.reduce(into: [String]()) { result, brand in
        if !result.contains(brand.category) { result.append(brand.category) }
    }
}
