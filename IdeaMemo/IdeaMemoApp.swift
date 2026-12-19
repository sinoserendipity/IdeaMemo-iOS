import SwiftUI

@main
struct IdeaMemoApp: App {
    @State private var store = NoteStore()
    @State private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(settings)
        }
    }
}
