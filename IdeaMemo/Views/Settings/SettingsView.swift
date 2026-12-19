import SwiftUI
import UniformTypeIdentifiers

/// Minimal `FileDocument` wrapper used for both the JSON backup and the Markdown export.
struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .plainText, .text] }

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

    private var markdownType: UTType {
        UTType(filenameExtension: "md") ?? .plainText
    }

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section("外观") {
                    Picker("主题", selection: $settings.themeMode) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("正文字号", selection: $settings.fontScale) {
                        ForEach(AppSettings.fontScaleOptions, id: \.self) { scale in
                            Text("\(scale)%").tag(scale)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("数据") {
                    NavigationLink {
                        WebDAVSyncView()
                    } label: {
                        Label("WebDAV 同步", systemImage: "arrow.triangle.2.circlepath.icloud")
                    }
                    Button {
                        exportBackup()
                    } label: {
                        Label("导出备份（JSON）", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        exportMarkdown()
                    } label: {
                        Label("导出 Markdown", systemImage: "doc.text")
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("导入（备份 / Markdown / TXT）", systemImage: "square.and.arrow.down")
                    }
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
                        StatsView()
                    } label: {
                        Label("统计", systemImage: "chart.bar")
                    }
                }

                Section("关于") {
                    LabeledContent("版本", value: "3.2.0 (iOS 移植版)")
                    LabeledContent("数据存储", value: "仅保存在本机")
                    Text("移植自 Android 版 IdeaMemo 的核心功能：笔记增删改查、#标签、Markdown、搜索、回收站、评论、WebDAV 同步、导入导出。语音、日历、相册等见 README 路线图。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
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
                    showMessage("导出失败：\(error.localizedDescription)")
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json, .plainText, .text, markdownType]
            ) { result in
                handleImport(result)
            }
            .alert("提示", isPresented: $showAlert) {
                Button("好的", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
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

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            showMessage("导入失败：\(error.localizedDescription)")
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                let name = url.lastPathComponent
                if name.lowercased().hasSuffix(".json") {
                    let count = store.importBackup(data: data)
                    if count > 0 {
                        showMessage("已从备份导入 \(count) 条笔记")
                    } else {
                        showMessage(store.lastError ?? "没有可导入的笔记")
                    }
                } else {
                    let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                    let count = store.importPlainText(text, fileName: name)
                    if count > 0 {
                        showMessage("已导入 \(count) 条笔记")
                    } else {
                        showMessage("没有解析到笔记内容")
                    }
                }
            } catch {
                showMessage("读取文件失败：\(error.localizedDescription)")
            }
        }
    }

    private func showMessage(_ text: String) {
        alertMessage = text
        showAlert = true
    }
}
