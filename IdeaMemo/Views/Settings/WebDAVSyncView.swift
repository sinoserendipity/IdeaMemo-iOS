import SwiftUI

struct WebDAVSyncView: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @State private var isBusy = false
    @State private var isError = false
    @State private var statusMessage: String?
    @State private var remoteItems: [WebDAVItem] = []
    @State private var showRemoteList = false

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                TextField("服务器地址", text: $settings.webdavServer)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("账号", text: $settings.webdavUser)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("密码 / 应用密码", text: $settings.webdavPassword)
                TextField("远程目录", text: $settings.webdavDir)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("WebDAV 配置")
            } footer: {
                Text("默认填入坚果云地址；坚果云需使用「应用密码」而非登录密码。备份以 JSON 文件保存在远程目录中，可在多台 iOS 设备间同步。")
            }

            Section {
                Button {
                    testConnection()
                } label: {
                    Label("测试连接", systemImage: "bolt.horizontal.circle")
                }
                Button {
                    backupToWebDAV()
                } label: {
                    Label("备份到 WebDAV", systemImage: "arrow.up.to.line.circle")
                }
                Button {
                    loadRemoteList()
                } label: {
                    Label("从 WebDAV 恢复", systemImage: "arrow.down.to.line.circle")
                }
            } header: {
                Text("操作")
            } footer: {
                Text("备份会上传当前全部笔记（含回收站、评论、标签置顶状态）；恢复会把远端备份合并导入本机，不会覆盖已有笔记。")
            }
            .disabled(isBusy || !settings.hasWebDAVConfig)

            if isBusy {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("处理中…")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if let message = statusMessage {
                Section("状态") {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(isError ? Color.red : Color.secondary)
                }
            }
        }
        .navigationTitle("WebDAV 同步")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showRemoteList) {
            remoteListSheet
        }
        .onChange(of: settings.webdavServer) { _, _ in settings.persist() }
        .onChange(of: settings.webdavUser) { _, _ in settings.persist() }
        .onChange(of: settings.webdavPassword) { _, _ in settings.persist() }
        .onChange(of: settings.webdavDir) { _, _ in settings.persist() }
    }

    // MARK: - Remote list sheet

    private var remoteListSheet: some View {
        NavigationStack {
            List {
                if remoteItems.isEmpty {
                    Text("远程目录中没有备份文件")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(remoteItems) { item in
                        Button {
                            restore(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                HStack(spacing: 8) {
                                    if let date = item.lastModified {
                                        Text(DateText.full(Int64(date.timeIntervalSince1970 * 1000)))
                                    }
                                    if let size = item.size {
                                        Text(WebDAVSyncView.sizeText(size))
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                deleteRemote(item)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle("选择要恢复的备份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        showRemoteList = false
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func prepareClient() -> WebDAVClient? {
        do {
            return try WebDAVClient(
                server: settings.webdavServer,
                username: settings.webdavUser,
                password: settings.webdavPassword,
                directory: settings.webdavDirectory
            )
        } catch {
            isError = true
            statusMessage = error.localizedDescription
            return nil
        }
    }

    private func testConnection() {
        guard !isBusy, let client = prepareClient() else { return }
        isBusy = true
        isError = false
        statusMessage = L("正在测试连接…")
        Task { @MainActor in
            do {
                try await client.testConnection()
                statusMessage = L("连接成功，账号认证通过")
                isError = false
            } catch {
                statusMessage = error.localizedDescription
                isError = true
            }
            isBusy = false
        }
    }

    private func backupToWebDAV() {
        guard !isBusy, let client = prepareClient() else { return }
        guard let data = store.exportBackupData() else {
            isError = true
            statusMessage = L("导出失败：无法生成备份数据")
            return
        }
        let name = "IdeaMemo-\(WebDAVSyncView.timestamp()).json"
        let count = store.notes.count
        let kilobytes = max(1, data.count / 1024)
        isBusy = true
        isError = false
        statusMessage = Lf("正在上传 %@…", name)
        Task { @MainActor in
            do {
                try await client.upload(name: name, data: data)
                statusMessage = Lf("备份成功：%@（%lld 条笔记，约 %lld KB）", name, count, kilobytes)
                isError = false
            } catch {
                statusMessage = error.localizedDescription
                isError = true
            }
            isBusy = false
        }
    }

    private func loadRemoteList() {
        guard !isBusy, let client = prepareClient() else { return }
        isBusy = true
        isError = false
        statusMessage = L("正在读取远程备份列表…")
        Task { @MainActor in
            do {
                let items = try await client.listBackups()
                remoteItems = items
                isBusy = false
                if items.isEmpty {
                    statusMessage = L("远程目录中还没有备份文件")
                    isError = false
                } else {
                    statusMessage = Lf("找到 %lld 个远程备份", items.count)
                    isError = false
                    showRemoteList = true
                }
            } catch {
                isBusy = false
                statusMessage = error.localizedDescription
                isError = true
            }
        }
    }

    private func restore(_ item: WebDAVItem) {
        guard !isBusy, let client = prepareClient() else { return }
        showRemoteList = false
        isBusy = true
        isError = false
        statusMessage = Lf("正在下载 %@…", item.name)
        Task { @MainActor in
            do {
                let data = try await client.download(href: item.href)
                let count = store.importBackup(data: data)
                if count > 0 {
                    statusMessage = Lf("已从 %@ 恢复 %lld 条笔记", item.name, count)
                    isError = false
                } else {
                    statusMessage = store.lastError ?? L("备份文件为空或格式不正确")
                    isError = true
                }
            } catch {
                statusMessage = error.localizedDescription
                isError = true
            }
            isBusy = false
        }
    }

    private func deleteRemote(_ item: WebDAVItem) {
        guard !isBusy, let client = prepareClient() else { return }
        isBusy = true
        isError = false
        statusMessage = Lf("正在删除 %@…", item.name)
        Task { @MainActor in
            do {
                try await client.delete(href: item.href)
                remoteItems.removeAll { $0.href == item.href }
                statusMessage = Lf("已删除远程备份 %@", item.name)
                isError = false
            } catch {
                statusMessage = error.localizedDescription
                isError = true
            }
            isBusy = false
        }
    }

    // MARK: - Formatting

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    private static func sizeText(_ bytes: Int64) -> String {
        if bytes < 1024 {
            return "\(bytes) B"
        }
        if bytes < 1024 * 1024 {
            return String(format: "%.1f KB", Double(bytes) / 1024)
        }
        return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
    }
}
