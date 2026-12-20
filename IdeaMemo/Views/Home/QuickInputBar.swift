import SwiftUI
import PhotosUI
import AVFoundation
import UIKit

/// Inline quick-capture bar pinned to the bottom of the home tab (mirrors Android `ChatInputDialog`).
/// Supports multi-line text, `#tag` suggestions, image picking, camera capture and voice recording.
struct QuickInputBar: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings
    var onSubmitted: () -> Void = {}

    @State private var text = ""
    @State private var attachments: [Attachment] = []
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var isLoadingImages = false
    @State private var showCamera = false
    @State private var alertMessage = ""
    @State private var showAlert = false
    @State private var recorder = AudioRecorder()
    @State private var showTagMenu = false
    @State private var tagQuery = ""
    @FocusState private var isFocused: Bool

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
    }

    private var imageAttachments: [Attachment] {
        attachments.filter { $0.type == .image }
    }

    private var audioAttachments: [Attachment] {
        attachments.filter { $0.type == .audio }
    }

    /// Text after the last `#` when it contains no whitespace (the user is typing a tag at the end).
    private var tagFragment: String? {
        guard let hashIndex = text.lastIndex(of: "#") else { return nil }
        let fragment = String(text[text.index(after: hashIndex)...])
        if fragment.contains(" ") || fragment.contains("\n") { return nil }
        return fragment
    }

    private var displayedTags: [String] {
        matchingTags(for: tagQuery)
    }

    /// Tags ordered by the "标签排序方式" setting (recently used first, or Chinese pinyin order).
    private var orderedTags: [String] {
        let summaries = store.allTags()
        let known = Set(summaries.map(\.tag))
        switch settings.tagSortMode {
        case .recent:
            let recent = store.recentTagOrder().filter { known.contains($0) }
            let recentSet = Set(recent)
            var list = recent
            for summary in summaries where !recentSet.contains(summary.tag) {
                list.append(summary.tag)
            }
            return list
        case .pinyin:
            let locale = Locale(identifier: "zh_CN")
            return summaries.map(\.tag).sorted { lhs, rhs in
                lhs.compare(rhs, options: [.caseInsensitive], range: nil, locale: locale) == .orderedAscending
            }
        }
    }

    private func matchingTags(for query: String) -> [String] {
        let list = orderedTags
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return Array(list.prefix(30)) }
        return list.filter { TagParser.plain($0).localizedCaseInsensitiveContains(keyword) }
    }

    var body: some View {
        Group {
            if recorder.isRecording {
                RecordingBar(
                    elapsedMs: recorder.elapsedMs,
                    onCancel: {
                        recorder.cancel()
                    },
                    onFinish: {
                        finishRecording()
                    }
                )
            } else {
                inputContent
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(
                onCapture: { image in
                    handleCaptured(image)
                    showCamera = false
                },
                onCancel: {
                    showCamera = false
                }
            )
            .ignoresSafeArea()
        }
        .alert("提示", isPresented: $showAlert) {
            Button("好的", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            Task { @MainActor in
                await loadPicked(items)
            }
        }
        .onChange(of: text) { _, newValue in
            guard !recorder.isRecording else { return }
            updateTagSuggestion(for: newValue)
        }
        .onDisappear {
            recorder.cancel()
        }
    }

    // MARK: - Input UI

    private var inputContent: some View {
        VStack(spacing: 8) {
            if showTagMenu && !displayedTags.isEmpty {
                tagSuggestionBar
            }

            if !attachments.isEmpty {
                attachmentStrip
            }

            TextField("✍️任何想法…", text: $text, axis: .vertical)
                .font(.system(size: 15))
                .lineLimit(1...5)
                .focused($isFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 16) {
                Button {
                    toggleTagMenu()
                } label: {
                    Image(systemName: "tag")
                        .font(.system(size: 18))
                        .foregroundStyle(showTagMenu ? Theme.accent : Color.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("标签")

                PhotosPicker(selection: $pickedItems, maxSelectionCount: 3, matching: .images) {
                    Image(systemName: "photo")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.secondary)
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("添加图片")

                Button {
                    openCamera()
                } label: {
                    Image(systemName: "camera")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("拍照")

                Button {
                    startRecording()
                } label: {
                    Image(systemName: "mic")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("录音")
                .disabled(recorder.isRecording)

                if isLoadingImages {
                    ProgressView()
                }

                Spacer(minLength: 0)

                Button {
                    handleSend()
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(canSend ? Color.white : Color.secondary)
                        .frame(width: 38, height: 38)
                        .background(canSend ? Theme.accent : Theme.field)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("发送")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private var tagSuggestionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(displayedTags, id: \.self) { tag in
                    Button {
                        applyTag(tag)
                    } label: {
                        Text(TagParser.display(tag))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.accentSoft)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
        .frame(height: 30)
    }

    private var attachmentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(imageAttachments) { attachment in
                    ZStack(alignment: .topTrailing) {
                        AttachmentImageView(attachment: attachment, height: 64)
                            .frame(width: 64)
                        Button {
                            removeAttachment(attachment)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.55))
                        }
                        .buttonStyle(.plain)
                        .padding(2)
                    }
                }
                ForEach(audioAttachments) { attachment in
                    AudioPlayerCard(attachment: attachment) {
                        removeAttachment(attachment)
                    }
                    .frame(width: 210)
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Tag completion

    private func updateTagSuggestion(for value: String) {
        guard let hashIndex = value.lastIndex(of: "#") else {
            showTagMenu = false
            tagQuery = ""
            return
        }
        let fragment = String(value[value.index(after: hashIndex)...])
        if fragment.contains(" ") || fragment.contains("\n") {
            showTagMenu = false
            tagQuery = ""
            return
        }
        tagQuery = fragment
        showTagMenu = !matchingTags(for: fragment).isEmpty
    }

    private func toggleTagMenu() {
        if let fragment = tagFragment {
            if showTagMenu && tagQuery == fragment {
                showTagMenu = false
            } else {
                tagQuery = fragment
                showTagMenu = !matchingTags(for: fragment).isEmpty
            }
        } else {
            if !text.isEmpty && !text.hasSuffix(" ") && !text.hasSuffix("\n") {
                text += " "
            }
            text += "#"
            tagQuery = ""
            showTagMenu = !orderedTags.isEmpty
        }
    }

    private func applyTag(_ tag: String) {
        let token = TagParser.display(tag)
        if let hashIndex = text.lastIndex(of: "#") {
            text = String(text[..<hashIndex]) + token + " "
        } else {
            text += token + " "
        }
        showTagMenu = false
        tagQuery = ""
    }

    // MARK: - Attachments

    private func showAlertMessage(_ message: String) {
        alertMessage = L(message)
        showAlert = true
    }

    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            showAlertMessage("当前设备不支持拍照。")
            return
        }
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .denied || status == .restricted {
            showAlertMessage("没有相机权限，请在系统「设置 → IdeaMemo」中允许使用相机。")
            return
        }
        showCamera = true
    }

    private func handleCaptured(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.85),
              let attachment = store.saveAttachmentData(data, type: .image, ext: "jpg") else {
            showAlertMessage("照片保存失败，请重试。")
            return
        }
        attachments.append(attachment)
    }

    @MainActor
    private func loadPicked(_ items: [PhotosPickerItem]) async {
        isLoadingImages = true
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let attachment = store.saveAttachmentData(data, type: .image, ext: "jpg") {
                attachments.append(attachment)
            }
        }
        pickedItems = []
        isLoadingImages = false
    }

    private func removeAttachment(_ attachment: Attachment) {
        if attachment.type == .audio {
            AudioPlayback.shared.stopIf(id: attachment.id)
        }
        attachments.removeAll { $0.id == attachment.id }
    }

    // MARK: - Voice recording

    private func startRecording() {
        guard !recorder.isRecording else { return }
        AudioPlayback.shared.stop()
        isFocused = false
        Task { @MainActor in
            let granted = await AudioRecorder.requestPermission()
            guard granted else {
                showAlertMessage("需要麦克风权限才能录音，请在系统「设置 → IdeaMemo」中允许使用麦克风。")
                return
            }
            if !recorder.start() {
                showAlertMessage("录音失败，请重试。")
            }
        }
    }

    private func finishRecording() {
        guard let result = recorder.stop() else {
            showAlertMessage("录音时间太短或录音失败，请重试。")
            return
        }
        defer {
            try? FileManager.default.removeItem(at: result.url)
        }
        guard let data = try? Data(contentsOf: result.url), !data.isEmpty else {
            showAlertMessage("录音保存失败，请重试。")
            return
        }
        guard var attachment = store.saveAttachmentData(data, type: .audio, ext: "m4a") else {
            showAlertMessage("录音保存失败，请重试。")
            return
        }
        attachment.description = L("语音 ") + DateText.full(Date.nowMillis)
        attachments.append(attachment)
    }

    // MARK: - Submit

    private func handleSend() {
        guard canSend else {
            isFocused = true
            return
        }
        submit()
    }

    private func submit() {
        AudioPlayback.shared.stop()
        let base = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = TagParser.applyingDefaultTag(base, defaultTag: settings.defaultTag)
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty else {
            return
        }
        store.addNote(title: nil, content: content, attachments: attachments)
        text = ""
        attachments = []
        pickedItems = []
        showTagMenu = false
        tagQuery = ""
        isFocused = false
        onSubmitted()
    }
}
