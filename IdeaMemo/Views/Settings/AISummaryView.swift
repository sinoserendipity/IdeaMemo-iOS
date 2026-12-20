import SwiftUI

/// AI 摘要 page: choose a time range, ask DeepSeek to summarize the notes in that range,
/// or ask a free-form question answered only from those notes. Mirrors Android `AiSummaryPage`.
struct AISummaryView: View {
    @Environment(NoteStore.self) private var store

    private enum TestState: Equatable {
        case idle
        case testing
        case success
        case failure(String)
    }

    @State private var range: SummaryRange = .days7
    @State private var userInput = ""
    @State private var summary: String?
    @State private var summaryNoteCount = 0
    @State private var isUserAsk = false
    @State private var isGenerating = false
    @State private var errorText: String?

    @State private var hasKey = false
    @State private var keyDraft = ""
    @State private var testState: TestState = .idle

    private var isConfigured: Bool { hasKey }
    private var isTesting: Bool { testState == .testing }
    private var canSaveKey: Bool { !keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var canAsk: Bool {
        isConfigured && !isGenerating && !userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var canTest: Bool { !isTesting && (canSaveKey || isConfigured) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                heroCard
                rangeCard
                generateSection
                askCard
                resultCard
                keyCard
            }
            .padding(16)
        }
        .background(Theme.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("AI 摘要")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            hasKey = DeepSeekKeychain.hasKey
        }
    }

    // MARK: - Shared pieces

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func sectionHeader(icon: String, title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 32, height: 32)
                .background(Theme.accentSoft)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            Spacer(minLength: 0)
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        card {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Theme.accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("AI 摘要")
                        .font(.headline)
                    Text("借助 DeepSeek 总结并思考你最近的笔记。只有点击「生成总结」时才会发送所选范围的笔记。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Range

    private var rangeCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                sectionHeader(icon: "calendar", title: L("时间范围"))
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ],
                    spacing: 8
                ) {
                    ForEach(SummaryRange.allCases) { item in
                        let selected = range == item
                        Button {
                            range = item
                        } label: {
                            Text(LocalizedStringKey(item.label))
                                .font(.system(size: 13, weight: selected ? .bold : .regular))
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(selected ? Theme.accent : Theme.field)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Generate

    private var generateSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                generate()
            } label: {
                HStack(spacing: 8) {
                    if isGenerating {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text(LocalizedStringKey(isGenerating ? "正在生成…" : "生成总结"))
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(isConfigured && !isGenerating ? Theme.accent : Theme.accent.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!isConfigured || isGenerating)

            if !isConfigured {
                Text("请先在本页配置 DeepSeek API Key。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Ask

    private var askCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                sectionHeader(icon: "square.and.pencil", title: L("自己输入内容"))
                ZStack(alignment: .topLeading) {
                    if userInput.isEmpty {
                        Text("输入你的问题，AI 会结合所选时间范围内的笔记回答…")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $userInput)
                        .font(.subheadline)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 84, maxHeight: 140)
                }
                .padding(4)
                .background(Theme.field)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    ask()
                } label: {
                    Text("发送给 AI")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(canAsk ? Theme.accent : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Theme.field)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canAsk)

                if !isConfigured {
                    Text("请先在本页配置 DeepSeek API Key。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Result

    private var resultCard: some View {
        card {
            if isGenerating {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(Theme.accent)
                    Text("正在阅读你的笔记并思考…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 150)
            } else if let errorText {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader(icon: "sparkles", title: L("生成失败"))
                    Text(errorText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let summary {
                VStack(alignment: .leading, spacing: 14) {
                    sectionHeader(
                        icon: "sparkles",
                        title: isUserAsk
                            ? Lf("AI 回答（参考 %lld 条笔记）", summaryNoteCount)
                            : Lf("已总结 %lld 条笔记", summaryNoteCount)
                    )
                    MarkdownView(text: summary)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 24))
                        .foregroundStyle(.tertiary)
                    Text("选择时间范围并点击「生成总结」，即可查看总结与思考。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
            }
        }
    }

    // MARK: - API Key

    private var keyCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                sectionHeader(icon: "key", title: L("DeepSeek API Key"))
                Text(isConfigured ? L("已安全保存在本机") : L("用于手动生成笔记总结"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                SecureField(LocalizedStringKey(isConfigured ? "输入新 Key 可替换" : "sk-…"), text: $keyDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Theme.field)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .onChange(of: keyDraft) { _, _ in
                        if testState != .idle {
                            testState = .idle
                        }
                    }

                HStack(spacing: 10) {
                    Button {
                        saveKey()
                    } label: {
                        Text(LocalizedStringKey(isConfigured ? "更新" : "保存"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(canSaveKey ? Color.white : Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(canSaveKey ? Theme.accent : Theme.field)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSaveKey)

                    if isConfigured {
                        Button {
                            removeKey()
                        } label: {
                            Text("移除")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Theme.field)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    testConnection()
                } label: {
                    HStack(spacing: 8) {
                        if isTesting {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(LocalizedStringKey(isTesting ? "测试中…" : "测试连通"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color(red: 0.18, green: 0.62, blue: 0.36).opacity(canTest ? 1 : 0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canTest)

                switch testState {
                case .success:
                    Text("连接成功，API Key 可用")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                case .failure(let message):
                    Text(Lf("连接失败：%@", message))
                        .font(.caption)
                        .foregroundStyle(Color(red: 0.83, green: 0.26, blue: 0.26))
                        .fixedSize(horizontal: false, vertical: true)
                case .idle, .testing:
                    EmptyView()
                }

                Text("Key 仅保存在本机，不参与任何备份。只有点击「生成总结」时，所选时间范围内的笔记才会发送给 DeepSeek。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Actions

    private func saveKey() {
        let value = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        DeepSeekKeychain.save(value)
        keyDraft = ""
        hasKey = DeepSeekKeychain.hasKey
        testState = .idle
    }

    private func removeKey() {
        DeepSeekKeychain.remove()
        keyDraft = ""
        hasKey = DeepSeekKeychain.hasKey
        testState = .idle
    }

    private func testConnection() {
        guard !isTesting else { return }
        let draft = keyDraft
        testState = .testing
        Task { @MainActor in
            do {
                _ = try await DeepSeekService.shared.testConnection(keyOverride: draft)
                testState = .success
            } catch {
                testState = .failure(error.localizedDescription)
            }
        }
    }

    private func generate() {
        guard isConfigured, !isGenerating else { return }
        let selectedRange = range
        let notes = AISummarySource.notes(from: store.notes, range: selectedRange)
        guard !notes.isEmpty else {
            summary = nil
            summaryNoteCount = 0
            isUserAsk = false
            errorText = L("该时间段内没有可总结的笔记")
            return
        }
        let source = AISummarySource.text(for: notes)
        isGenerating = true
        errorText = nil
        isUserAsk = false
        Task { @MainActor in
            do {
                let result = try await DeepSeekService.shared.summarize(
                    notesText: source,
                    rangeLabel: selectedRange.promptLabel
                )
                summary = result
                summaryNoteCount = notes.count
                errorText = nil
                isGenerating = false
            } catch {
                errorText = error.localizedDescription
                isGenerating = false
            }
        }
    }

    private func ask() {
        guard isConfigured, !isGenerating else { return }
        let input = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }
        let selectedRange = range
        let notes = AISummarySource.notes(from: store.notes, range: selectedRange)
        guard !notes.isEmpty else {
            summary = nil
            summaryNoteCount = 0
            isUserAsk = true
            errorText = L("该时间段内没有可供参考的笔记")
            return
        }
        let source = AISummarySource.text(for: notes)
        isGenerating = true
        errorText = nil
        isUserAsk = true
        Task { @MainActor in
            do {
                let answer = try await DeepSeekService.shared.ask(
                    userText: input,
                    notesText: source,
                    rangeLabel: selectedRange.promptLabel
                )
                summary = answer
                summaryNoteCount = notes.count
                errorText = nil
                isGenerating = false
            } catch {
                errorText = error.localizedDescription
                isGenerating = false
            }
        }
    }
}
