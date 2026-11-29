import Foundation

/// Language preference shared by the app root and the Settings language picker.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case spanish = "es"
    case english = "en"

    static let storageKey = "appLanguage"

    var id: String { rawValue }

    var locale: Locale {
        switch self {
        case .system: .autoupdatingCurrent
        case .spanish: Locale(identifier: "es")
        case .english: Locale(identifier: "en")
        }
    }

    var title: String {
        switch self {
        case .system: "Seguir idioma del sistema"
        case .spanish: "Español"
        case .english: "English"
        }
    }

    static var selectedLocale: Locale {
        let selected = UserDefaults.standard.string(forKey: storageKey) ?? system.rawValue
        return AppLanguage(rawValue: selected)?.locale ?? .autoupdatingCurrent
    }

    static func localized(_ key: String) -> String {
        let selected = UserDefaults.standard.string(forKey: storageKey) ?? system.rawValue
        guard selected != system.rawValue,
              let path = Bundle.main.path(forResource: selected, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return NSLocalizedString(key, comment: "")
        }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}
