import Foundation

/// Lightweight runtime localization helper.
///
/// Keys are the Simplified Chinese source strings. `en.lproj/Localizable.strings` holds the
/// English translations; when the selected language is Chinese (or a translation is missing)
/// the key itself is returned. SwiftUI `Text("…")` literals are localized automatically via
/// the `\.locale` environment set in `RootView`; `L(_:)` / `Lf(_:_:)` cover dynamic strings.
func L(_ key: String) -> String {
    guard let bundle = L10n.bundle else { return key }
    return NSLocalizedString(key, bundle: bundle, comment: "")
}

/// Localized format string, e.g. `Lf("%lld 条笔记", 3)` -> "3 notes".
func Lf(_ key: String, _ args: CVarArg...) -> String {
    String(format: L(key), arguments: args)
}

enum L10n {
    /// Same key as `AppSettings.languageKey`.
    static let languageKey = "settings.language"

    /// Effective language code ("en" or "zh-Hans") derived from the stored preference.
    static var languageCode: String {
        let stored = UserDefaults.standard.string(forKey: languageKey) ?? ""
        switch stored {
        case "en":
            return "en"
        case "zhHans":
            return "zh-Hans"
        default:
            let preferred = Locale.preferredLanguages.first ?? "zh-Hans"
            return preferred.hasPrefix("en") ? "en" : "zh-Hans"
        }
    }

    static var bundle: Bundle? {
        guard let path = Bundle.main.path(forResource: languageCode, ofType: "lproj") else {
            return nil
        }
        return Bundle(path: path)
    }

    /// `true` when the effective language is English.
    static var isEnglish: Bool {
        languageCode == "en"
    }
}
