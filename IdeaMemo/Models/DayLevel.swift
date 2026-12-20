import SwiftUI

/// Activity level of a single day, shared by the calendar dots and the heatmap.
/// Thresholds mirror the Android app (`convertToLevelMap`):
/// 0 -> Zero, 1-2 -> One, 3-4 -> Two, 5-7 -> Three, 8+ -> Four.
enum DayLevel: Int, CaseIterable {
    case zero = 0
    case one = 1
    case two = 2
    case three = 3
    case four = 4

    init(count: Int) {
        if count < 1 {
            self = .zero
        } else if count < 3 {
            self = .one
        } else if count < 5 {
            self = .two
        } else if count < 8 {
            self = .three
        } else {
            self = .four
        }
    }

    /// Opacity of the small dot under a calendar day.
    var dotAlpha: Double {
        switch self {
        case .zero: return 0.4
        case .one: return 0.55
        case .two: return 0.7
        case .three: return 0.85
        case .four: return 1.0
        }
    }

    /// Heatmap cell color (GitHub-style greens from the Android version; `zero` adapts to dark mode).
    var color: Color {
        switch self {
        case .zero: return Color(uiColor: .tertiarySystemFill)
        case .one: return Color(red: 0.608, green: 0.914, blue: 0.659)
        case .two: return Color(red: 0.251, green: 0.769, blue: 0.388)
        case .three: return Color(red: 0.188, green: 0.631, blue: 0.306)
        case .four: return Color(red: 0.129, green: 0.431, blue: 0.227)
        }
    }
}
