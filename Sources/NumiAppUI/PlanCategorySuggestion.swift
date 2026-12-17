import Foundation
import NumiCore

/// Resolve by catalog ID or exact product name. Search fragments and category
/// ordering are never evidence of the user's spending intent.
enum PlanCategorySuggestion {
    private static func key(_ value: String) -> String {
        value.filter { !$0.isWhitespace }.lowercased()
    }

    private static let named: [String: PlanBrand] = {
        var result: [String: PlanBrand] = [:]
        for brand in PlanLogoCatalog.brands {
            for name in [brand.name, brand.english, brand.traditional, brand.id].compactMap({ $0 }) {
                result[key(name)] = brand
            }
        }
        return result
    }()

    static func resolve(name: String, logo: PlanLogo?, installment: Bool, categories: [NumiCore.Category]) -> UUID? {
        let product: PlanBrand?
        if case .brand(let id) = logo { product = PlanLogoCatalog.byID[id] ?? named[key(name)] }
        else { product = named[key(name)] }
        let fallback = installment ? "shopping" : "subscription"
        let preferred: String
        switch product?.id {
        case "vodafone", "verizon": preferred = "telecom"
        case "strava", "fitbit", "nike", "adidas": preferred = "sports"
        case "starbucks", "mcdonalds", "kfc-legacy": preferred = "dining"
        case "uber-light", "china-railway": preferred = "transport"
        case "airbnb", "bookingdotcom", "tripdotcom", "china-eastern-airlines", "china-southern-airlines": preferred = "travel"
        case "tesla-dark", "honda": preferred = "vehicle"
        case "ikea": preferred = "home"
        default:
            switch product?.category {
            case "games": preferred = "gaming"
            case "music", "media", "live": preferred = "entertainment"
            case "ai", "dev", "gear", "tools": preferred = "digital"
            case "learn": preferred = "education"
            case "life": preferred = "shopping"
            default: preferred = fallback
            }
        }
        for suffix in [preferred, fallback, "other"] {
            if let match = categories.first(where: {
                !$0.isHidden && $0.kind == .expense && $0.builtInKey == "category.default.expense." + suffix
            }) { return match.id }
        }
        return nil
    }
}
