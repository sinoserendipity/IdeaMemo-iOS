import SwiftUI

struct RootView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("笔记", systemImage: "note.text") }
            TagsView()
                .tabItem { Label("标签", systemImage: "number") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
        .tint(Theme.accent)
        .dynamicTypeSize(settings.dynamicTypeSize)
        .preferredColorScheme(settings.themeMode.colorScheme)
        .onChange(of: settings.themeMode) { _, _ in
            settings.persist()
        }
        .onChange(of: settings.fontScale) { _, _ in
            settings.persist()
        }
    }
}
