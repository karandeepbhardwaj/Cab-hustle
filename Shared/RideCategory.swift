import Foundation

/// Lines up products that are really the same ride, so UberX is only ever compared with a standard Lyft.
enum RideCategory: String, CaseIterable, Codable, Identifiable {
    case standard, saver, priority, comfort, xl, green, pet, shared, premium, premiumXL

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Standard"
        case .saver: "Wait & Save"
        case .priority: "Priority"
        case .comfort: "Comfort"
        case .xl: "XL"
        case .green: "Electric"
        case .pet: "Pet"
        case .shared: "Shared"
        case .premium: "Black"
        case .premiumXL: "Black SUV"
        }
    }

    init?(rideName: String) {
        let name = rideName
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_CA"))
            .lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }

        if has("save", "attend", "economis") { self = .saver }
        else if has("share", "partag") { self = .shared }
        else if has("black", "premier") { self = has("suv", "xl") ? .premiumXL : .premium }
        else if has("electric", "electrique", "green") { self = .green }
        else if has("pet", "animaux") { self = .pet }
        else if has("priorit") { self = .priority }
        else if has("comfort", "confort") { self = .comfort }
        else if has("xl") { self = .xl }
        else if name == "uber" || name == "lyft" || has("uberx", "uber x", "standard") { self = .standard }
        else { return nil }
    }
}
