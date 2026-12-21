import Foundation

enum PlannerApplicationLanguage: String, CaseIterable, Identifiable {
    case followDevice = "system"
    case dutch = "nl"
    case english = "en"
    case french = "fr"
    case german = "de"
    case spanish = "es"

    var id: String { rawValue }

    var localeIdentifier: String? {
        switch self {
        case .followDevice: return nil
        case .dutch: return "nl"
        case .english: return "en"
        case .french: return "fr"
        case .german: return "de"
        case .spanish: return "es"
        }
    }

    var nativeName: String {
        switch self {
        case .followDevice: return "Follow device"
        case .dutch: return "Nederlands"
        case .english: return "English"
        case .french: return "Français"
        case .german: return "Deutsch"
        case .spanish: return "Español"
        }
    }

    static func locale(forPreference value: String) -> Locale {
        guard let language = Self(rawValue: value),
              let identifier = language.localeIdentifier else {
            return .autoupdatingCurrent
        }
        return Locale(identifier: identifier)
    }

    static var currentLocale: Locale {
        let preference = UserDefaults.standard.string(forKey: "applicationLanguage")
            ?? followDevice.rawValue
        return locale(forPreference: preference)
    }
}
