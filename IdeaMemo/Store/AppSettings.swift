import Foundation
import Observation
import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// App-wide preferences persisted in `UserDefaults`.
@Observable
final class AppSettings {
    static let fontScaleOptions = [85, 100, 115, 130]
    private static let themeKey = "settings.themeMode"
    private static let fontKey = "settings.fontScale"
    private static let historyKey = "settings.searchHistory"
    private static let maxHistory = 12

    var themeMode: ThemeMode
    var fontScale: Int
    var searchHistory: [String]

    init() {
        let defaults = UserDefaults.standard
        themeMode = ThemeMode(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
        let storedScale = defaults.integer(forKey: Self.fontKey)
        fontScale = Self.fontScaleOptions.contains(storedScale) ? storedScale : 100
        searchHistory = defaults.stringArray(forKey: Self.historyKey) ?? []
    }

    /// Persists the current values. Call after changing `themeMode` / `fontScale`.
    func persist() {
        let defaults = UserDefaults.standard
        defaults.set(themeMode.rawValue, forKey: Self.themeKey)
        defaults.set(fontScale, forKey: Self.fontKey)
        defaults.set(searchHistory, forKey: Self.historyKey)
    }

    var dynamicTypeSize: DynamicTypeSize {
        switch fontScale {
        case 85: return .small
        case 115: return .xLarge
        case 130: return .xxxLarge
        default: return .large
        }
    }

    func recordSearch(_ raw: String) {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        var updated = searchHistory.filter { $0 != query }
        updated.insert(query, at: 0)
        if updated.count > Self.maxHistory {
            updated = Array(updated.prefix(Self.maxHistory))
        }
        searchHistory = updated
        persist()
    }

    func removeSearch(_ query: String) {
        searchHistory.removeAll { $0 == query }
        persist()
    }

    func clearSearchHistory() {
        searchHistory = []
        persist()
    }
}
