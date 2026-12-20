import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Minimal `FileDocument` wrapper used for JSON / Markdown / HTML-ZIP / TXT-ZIP exports.
struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .plainText, .text, .zip, .html] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsView: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @State private var exportFile: ExportFile?
    @State private var exportType: UTType = .json
    @State private var exportName: String = "IdeaMemo-backup"
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var alertMessage: String?
    @State private var showAlert = false
    @State private var showDefaultTagEditor = false
    @State private var defaultTagDraft = ""
    @State private var isAuthenticatingBiometric = false
    @State private var isCheckingUpdate = false
    @State private var pendingUpdateURL: URL?

    private var markdownType: UTType {
        UTType(filenameExtension: "md") ?? .plainText
    }

    private var biometricBinding: Binding<Bool> {
        Binding(
            get: { settings.biometricLockEnabled },
            set: { newValue in handleBiometricToggle(newValue) }
        )
    }

    private var biometryIcon: String {
        BiometricAuth.isFaceID ? "faceid" : "touchid"
    }

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section("外观") {
                    Picker("主题", selection: $settings.themeMode) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(LocalizedStringKey(mode.label)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker(selection: $settings.language) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(LocalizedStringKey(lang.label)).tag(lang)
                        }
                    } label: {
                        Label("语言", systemImage: "globe")
                    }
                    .pickerStyle(.menu)

                    Picker("正文字号", selection: $settings.fontScale) {
                        ForEach(AppSettings.fontScaleOptions, id: \.self) { scale in
                            Text("\(scale)%").tag(scale)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Button {
                        defaultTagDraft = settings.defaultTag
                        showDefaultTagEditor = true
                    } label: {
                        HStack {
                            Label("默认标签", systemImage: "tag")
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(settings.defaultTag.isEmpty ? "未设置" : "#\(settings.defaultTag)")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $settings.autoLinkEnabled) {
                        Label("自动识别链接", systemImage: "link")
                    }
                    Picker(selection: $settings.tagSortMode) {
                        ForEach(TagSortMode.allCases) { mode in
                            Text(LocalizedStringKey(mode.label)).tag(mode)
                        }
                    } label: {
                        Label("标签排序方式", systemImage: "arrow.up.arrow.down")
                    }
                    .pickerStyle(.menu)
                } header: {
                    Text("记录")
                } footer: {
                    Text("新建笔记里没有写任何 #标签 时自动加上默认标签；开启自动识别后，正文里的网址、邮箱、电话号码会变成可点击链接。标签排序方式决定编辑页「快速插入标签」的排列顺序：最近使用或按拼音排序。")
                }

                Section {
                    Toggle(isOn: biometricBinding) {
                        Label("\(BiometricAuth.biometryName)解锁", systemImage: biometryIcon)
                    }
                    .disabled(isAuthenticatingBiometric)
                } header: {
                    Text("安全")
                } footer: {
                    Text(BiometricAuth.isAvailable
                         ? "开启后，每次启动或从后台回到应用都需要验证\(BiometricAuth.biometryName)；开启和关闭本开关同样需要验证。"
                         : "当前设备尚未录入\(BiometricAuth.biometryName)，请先在系统「设置」中录入后再开启。")
                }

                Section {
                    NavigationLink {
                        WebDAVSyncView()
                    } label: {
                        Label("WebDAV 同步", systemImage: "arrow.triangle.2.circlepath.icloud")
                    }
                    Button {
                        exportHTMLZip()
                    } label: {
                        Label("导出完整备份（ZIP，含图片）", systemImage: "shippingbox")
                    }
                    Button {
                        exportTXTZip()
                    } label: {
                        Label("导出 TXT（ZIP，含图片）", systemImage: "doc.zipper")
                    }
                    Button {
                        exportMarkdown()
                    } label: {
                        Label("导出 Markdown", systemImage: "doc.text")
                    }
                    Button {
                        exportBackup()
                    } label: {
                        Label("导出备份（JSON）", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("导入（备份 / Markdown / TXT / HTML-ZIP）", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("数据")
                } footer: {
                    Text("导入支持一次选择多个文件：JSON 备份、HTML-ZIP 完整备份、Markdown、TXT，以及含多篇笔记的 TXT / Markdown 压缩包。")
                }

                Section("工具") {
                    NavigationLink {
                        TrashView()
                    } label: {
                        HStack {
                            Label("回收站", systemImage: "trash")
                            Spacer()
                            if !store.trashedNotes.isEmpty {
                                Text("\(store.trashedNotes.count)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    NavigationLink {
                        GalleryView()
                    } label: {
                        Label("相册浏览", systemImage: "photo.on.rectangle.angled")
                    }
                    NavigationLink {
                        AISummaryView()
                    } label: {
                        Label("AI 摘要", systemImage: "sparkles")
                    }
                }

                Section("关于") {
                    Button {
                        checkForUpdates()
                    } label: {
                        HStack {
                            Label("检查更新", systemImage: "arrow.triangle.2.circlepath")
                                .foregroundStyle(.primary)
                            Spacer()
                            if isCheckingUpdate {
                                ProgressView()
                            } else {
                                Text("v\(UpdateChecker.currentVersion)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(isCheckingUpdate)
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("更多信息", systemImage: "info.circle")
                    }
                    NavigationLink {
                        WelcomeView()
                    } label: {
                        Label("欢迎页", systemImage: "hand.wave")
                    }
                    LabeledContent("数据存储") { Text("仅保存在本机") }
                    Text("移植自 Android 版 IdeaMemo 的核心功能：笔记增删改查、#标签、Markdown、搜索、回收站、评论、日历、热力图、相册浏览、列表排序、WebDAV 同步、导入导出、默认标签、分享为图片、语音笔记、多语言、AI 摘要、\(BiometricAuth.biometryName)锁、自动识别链接、首页瀑布流、随机漫步。更多功能见 README 路线图。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: settings.autoLinkEnabled) { _, _ in
                settings.persist()
            }
            .onChange(of: settings.tagSortMode) { _, _ in
                settings.persist()
            }
            .onChange(of: settings.language) { _, _ in
                settings.persist()
            }
            .sheet(isPresented: $showDefaultTagEditor) {
                defaultTagSheet
            }
            .fileExporter(
                isPresented: $showExporter,
                document: exportFile,
                contentType: exportType,
                defaultFilename: exportName
            ) { result in
                switch result {
                case .success:
                    showMessage("已导出")
                case .failure(let error):
                    showMessage(Lf("导出失败：%@", error.localizedDescription))
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json, .plainText, .text, markdownType, .zip, .html],
                allowsMultipleSelection: true
            ) { result in
                handleImport(result)
            }
            .alert("提示", isPresented: $showAlert) {
                if let url = pendingUpdateURL {
                    Button("前往下载") {
                        pendingUpdateURL = nil
                        UIApplication.shared.open(url)
                    }
                }
                Button("好的", role: .cancel) {
                    pendingUpdateURL = nil
                }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    // MARK: - Default tag / biometric lock

    private var defaultTagSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例如：收件箱 或 inbox/work", text: $defaultTagDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    Text("新建笔记的正文里没有写任何 #标签 时，会自动在开头加上这个标签。支持多级标签（如 inbox/work）。留空保存表示关闭。")
                }
            }
            .navigationTitle("默认标签")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        showDefaultTagEditor = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        settings.setDefaultTag(defaultTagDraft)
                        showDefaultTagEditor = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func handleBiometricToggle(_ enable: Bool) {
        guard !isAuthenticatingBiometric else { return }
        guard BiometricAuth.isAvailable else {
            showMessage(Lf("当前设备尚未设置%@，请先在系统「设置」中录入后再开启。", BiometricAuth.biometryName))
            return
        }
        isAuthenticatingBiometric = true
        Task { @MainActor in
            let success = await BiometricAuth.authenticate(reason: enable ? "开启应用锁" : "关闭应用锁")
            isAuthenticatingBiometric = false
            guard success else {
                showMessage(enable ? "验证未通过，未开启应用锁。" : "验证未通过，应用锁保持开启。")
                return
            }
            settings.biometricLockEnabled = enable
            settings.persist()
        }
    }

    // MARK: - Export

    private func exportBackup() {
        guard let data = store.exportBackupData() else {
            showMessage("导出失败：无法生成备份数据")
            return
        }
        exportFile = ExportFile(data: data)
        exportType = .json
        exportName = "IdeaMemo-backup-\(DateText.day(Date.nowMillis))"
        showExporter = true
    }

    private func exportHTMLZip() {
        guard let data = store.exportHTMLZip() else {
            showMessage("导出失败：无法生成完整备份")
            return
        }
        exportFile = ExportFile(data: data)
        exportType = .zip
        exportName = "IdeaMemo-html-\(DateText.day(Date.nowMillis))"
        showExporter = true
    }

    private func exportTXTZip() {
        guard let data = store.exportTXTZip() else {
            showMessage("导出失败：无法生成 TXT 压缩包")
            return
        }
        exportFile = ExportFile(data: data)
        exportType = .zip
        exportName = "IdeaMemo-txt-\(DateText.day(Date.nowMillis))"
        showExporter = true
    }

    private func exportMarkdown() {
        let markdown = store.exportMarkdown()
        guard let data = markdown.data(using: .utf8) else {
            showMessage("导出失败：无法编码文本")
            return
        }
        exportFile = ExportFile(data: data)
        exportType = markdownType
        exportName = "IdeaMemo-\(DateText.day(Date.nowMillis))"
        showExporter = true
    }

    // MARK: - Import

    /// Handles one or more selected files (JSON backup / HTML-ZIP / standalone HTML / Markdown / TXT),
    /// merging every import and reporting partial failures in a single alert.
    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            showMessage(Lf("导入失败：%@", error.localizedDescription))
        case .success(let urls):
            guard !urls.isEmpty else { return }
            var total = 0
            var failures: [String] = []
            for url in urls {
                let outcome = importSingleFile(url)
                total += outcome.count
                if let error = outcome.error {
                    failures.append("\(url.lastPathComponent)：\(error)")
                }
            }
            if failures.isEmpty {
                showMessage(Lf("已导入 %lld 条笔记", total))
            } else if total > 0 {
                showMessage(Lf("已导入 %lld 条笔记，%lld 个文件导入失败：%@", total, failures.count, failures[0]))
            } else {
                showMessage(Lf("导入失败：%@", failures[0]))
            }
        }
    }

    private func importSingleFile(_ url: URL) -> (count: Int, error: String?) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        do {
            let data = try Data(contentsOf: url)
            let name = url.lastPathComponent
            let lower = name.lowercased()
            if lower.hasSuffix(".json") {
                let count = store.importBackup(data: data)
                return (count, count > 0 ? nil : (store.lastError ?? L("没有可导入的笔记")))
            } else if lower.hasSuffix(".zip") {
                let count = store.importZipBackup(data)
                return (count, count > 0 ? nil : (store.lastError ?? L("压缩包中没有可导入的笔记")))
            } else if lower.hasSuffix(".html") || lower.hasSuffix(".htm") {
                let html = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                let baseDir = url.deletingLastPathComponent()
                let count = store.importHTMLBackupText(html) { src in
                    let relative = HTMLBackup.normalizeRelativePath(src, relativeTo: "")
                    guard !relative.isEmpty else { return nil }
                    return try? Data(contentsOf: baseDir.appendingPathComponent(relative))
                }
                return (count, count > 0 ? nil : (store.lastError ?? L("HTML 中没有可导入的笔记")))
            } else {
                let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                let count = store.importPlainText(text, fileName: name)
                return (count, count > 0 ? nil : L("没有解析到笔记内容"))
            }
        } catch {
            return (0, Lf("读取文件失败：%@", error.localizedDescription))
        }
    }

    private func showMessage(_ text: String) {
        pendingUpdateURL = nil
        alertMessage = L(text)
        showAlert = true
    }

    // MARK: - Update check

    private func checkForUpdates() {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        Task { @MainActor in
            let current = UpdateChecker.currentVersion
            do {
                let latest = try await UpdateChecker.fetchLatestRelease()
                isCheckingUpdate = false
                guard let latest else {
                    showMessage(L("还没有发布版本"))
                    return
                }
                if UpdateChecker.isNewer(latest.version, than: current) {
                    var message = Lf("发现新版本 %@（当前 %@）", latest.version, current)
                    let notes = latest.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !notes.isEmpty {
                        message += "\n\n" + String(notes.prefix(300))
                    }
                    pendingUpdateURL = latest.pageURL
                    alertMessage = message
                    showAlert = true
                } else {
                    showMessage(Lf("当前已是最新版本（%@）", current))
                }
            } catch {
                isCheckingUpdate = false
                showMessage(Lf("检查更新失败：%@", error.localizedDescription))
            }
        }
    }
}
