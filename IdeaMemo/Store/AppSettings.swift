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

/// In-app language preference. `system` follows the device language.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, zhHans, en

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }

    var locale: Locale? {
        switch self {
        case .system: return nil
        case .zhHans: return Locale(identifier: "zh-Hans")
        case .en: return Locale(identifier: "en")
        }
    }
}

/// Sort order of the note list (mirrors Android `SortTime`).
enum SortTime: String, CaseIterable, Identifiable {
    case updateTimeDesc, updateTimeAsc, createTimeDesc, createTimeAsc

    var id: String { rawValue }

    var label: String {
        switch self {
        case .updateTimeDesc: return "更新时间倒序"
        case .updateTimeAsc: return "更新时间正序"
        case .createTimeDesc: return "创建时间倒序"
        case .createTimeAsc: return "创建时间正序"
        }
    }

    /// Whether heatmap / calendar activity is bucketed by `updateTime` (Android does this
    /// when the list is sorted by update time).
    var usesUpdateTime: Bool {
        self == .updateTimeDesc || self == .updateTimeAsc
    }
}

/// Order of tags offered when adding tags (mirrors Android `TagSortMode`).
enum TagSortMode: String, CaseIterable, Identifiable {
    case recent, pinyin

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recent: return "最近使用"
        case .pinyin: return "拼音排序"
        }
    }
}

/// Presentation of the home list (mirrors the Android "列表 / 瀑布" switch).
enum HomeViewMode: String, CaseIterable, Identifiable {
    case list, waterfall

    var id: String { rawValue }

    var label: String {
        switch self {
        case .list: return "列表"
        case .waterfall: return "瀑布"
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
    private static let davServerKey = "settings.webdavServer"
    private static let davUserKey = "settings.webdavUser"
    private static let davPasswordKey = "settings.webdavPassword"
    private static let davDirKey = "settings.webdavDir"
    private static let defaultTagKey = "settings.defaultTag"
    private static let autoLinkKey = "settings.autoLink"
    private static let biometricLockKey = "settings.biometricLock"
    private static let sortTimeKey = "settings.sortTime"
    private static let tagSortModeKey = "settings.tagSortMode"
    private static let languageKey = "settings.language"
    private static let homeViewModeKey = "settings.homeViewMode"
    private static let welcomeSeenKey = "settings.welcomeSeen"
    static let defaultWebDAVServer = "https://dav.jianguoyun.com/dav/"
    static let defaultWebDAVDir = "IdeaMemo"

    var themeMode: ThemeMode
    var fontScale: Int
    var searchHistory: [String]
    var webdavServer: String
    var webdavUser: String
    var webdavPassword: String
    var webdavDir: String
    /// Tag automatically prepended to new notes that contain no `#tag`. Stored without `#`.
    var defaultTag: String
    var autoLinkEnabled: Bool
    var biometricLockEnabled: Bool
    var sortTime: SortTime
    var tagSortMode: TagSortMode
    var language: AppLanguage
    var homeViewMode: HomeViewMode
    /// Whether the first-launch welcome page has been dismissed.
    var welcomeSeen: Bool

    init() {
        let defaults = UserDefaults.standard
        themeMode = ThemeMode(rawValue: defaults.string(forKey: Self.themeKey) ?? "") ?? .system
        let storedScale = defaults.integer(forKey: Self.fontKey)
        fontScale = Self.fontScaleOptions.contains(storedScale) ? storedScale : 100
        searchHistory = defaults.stringArray(forKey: Self.historyKey) ?? []
        webdavServer = defaults.string(forKey: Self.davServerKey) ?? Self.defaultWebDAVServer
        webdavUser = defaults.string(forKey: Self.davUserKey) ?? ""
        webdavPassword = defaults.string(forKey: Self.davPasswordKey) ?? ""
        webdavDir = defaults.string(forKey: Self.davDirKey) ?? Self.defaultWebDAVDir
        defaultTag = Self.normalizeTag(defaults.string(forKey: Self.defaultTagKey) ?? "")
        autoLinkEnabled = defaults.object(forKey: Self.autoLinkKey) as? Bool ?? true
        biometricLockEnabled = defaults.bool(forKey: Self.biometricLockKey)
        sortTime = SortTime(rawValue: defaults.string(forKey: Self.sortTimeKey) ?? "") ?? .updateTimeDesc
        tagSortMode = TagSortMode(rawValue: defaults.string(forKey: Self.tagSortModeKey) ?? "") ?? .recent
        language = AppLanguage(rawValue: defaults.string(forKey: Self.languageKey) ?? "") ?? .system
        homeViewMode = HomeViewMode(rawValue: defaults.string(forKey: Self.homeViewModeKey) ?? "") ?? .list
        welcomeSeen = defaults.bool(forKey: Self.welcomeSeenKey)
    }

    /// Persists the current values. Call after changing any setting.
    func persist() {
        let defaults = UserDefaults.standard
        defaults.set(themeMode.rawValue, forKey: Self.themeKey)
        defaults.set(fontScale, forKey: Self.fontKey)
        defaults.set(searchHistory, forKey: Self.historyKey)
        defaults.set(webdavServer, forKey: Self.davServerKey)
        defaults.set(webdavUser, forKey: Self.davUserKey)
        defaults.set(webdavPassword, forKey: Self.davPasswordKey)
        defaults.set(webdavDir, forKey: Self.davDirKey)
        defaults.set(defaultTag, forKey: Self.defaultTagKey)
        defaults.set(autoLinkEnabled, forKey: Self.autoLinkKey)
        defaults.set(biometricLockEnabled, forKey: Self.biometricLockKey)
        defaults.set(sortTime.rawValue, forKey: Self.sortTimeKey)
        defaults.set(tagSortMode.rawValue, forKey: Self.tagSortModeKey)
        defaults.set(language.rawValue, forKey: Self.languageKey)
        defaults.set(homeViewMode.rawValue, forKey: Self.homeViewModeKey)
        defaults.set(welcomeSeen, forKey: Self.welcomeSeenKey)
    }

    func completeWelcome() {
        welcomeSeen = true
        persist()
    }

    /// Locale injected into SwiftUI so `Text` literals resolve against the chosen language.
    var effectiveLocale: Locale {
        language.locale ?? Locale.current
    }

    /// Strips `#`, whitespace and leading / trailing slashes, mirroring the Android normalization.
    static func normalizeTag(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasPrefix("#") {
            value.removeFirst()
        }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func setDefaultTag(_ raw: String) {
        defaultTag = Self.normalizeTag(raw)
        persist()
    }

    /// Remote directory used on the WebDAV server; falls back to `IdeaMemo` when blank.
    var webdavDirectory: String {
        let trimmed = webdavDir.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.defaultWebDAVDir : trimmed
    }

    var hasWebDAVConfig: Bool {
        !webdavServer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !webdavUser.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !webdavPassword.isEmpty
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
