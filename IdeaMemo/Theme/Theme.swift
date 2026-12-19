import SwiftUI
import UIKit

/// Colors are semantic (UIKit system colors) so light / dark mode adapt automatically.
enum Theme {
    static let accent = Color(red: 0.93, green: 0.45, blue: 0.24)
    static let accentSoft = Color(red: 0.93, green: 0.45, blue: 0.24).opacity(0.14)
    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let field = Color(uiColor: .tertiarySystemFill)
    static let codeBackground = Color(uiColor: .tertiarySystemFill)
}
