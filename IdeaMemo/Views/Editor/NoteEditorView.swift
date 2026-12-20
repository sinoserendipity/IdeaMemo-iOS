import SwiftUI
import PhotosUI
import AVFoundation
import UIKit

/// Create / edit sheet. New notes are created with `existing == nil`.
struct NoteEditorView: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    private let existingId: Int64?
    @State private var title: String
    @State private var content: String
    @State private var attachments: [Attachment]
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var isLoadingImages = false
    @State private var showCamera = false
    @State private var cameraAlertMessage = ""
    @State private var showCameraAlert = false

    init(existing: Note?) {
        existingId = existing?.id
        _title = State(initialValue: existing?.title ?? "")
        _content = State(initialValue: existing?.content ?? "")
        _attachments = State(initialValue: existing?.attachments ?? [])
    }

    private var liveTags: [String] {
        TagParser.tags(in: content)
    }

    private var imageAttachments: [Attachment] {
        attachments.filter { $0.type == .image }
    }

    /// Existing tags not yet used in this note, offered as quick-insert chips.
    /// Order follows the "标签排序方式" setting: recently used first, or Chinese pinyin order.
    private var insertableTags: [String] {
        let used = Set(liveTags)
        let summaries = store.allTags()
        let known = Set(summaries.map(\.tag))
        let ordered: [String]
        switch settings.tagSortMode {
        case .recent:
            let recent = store.recentTagOrder().filter { known.contains($0) }
            let recentSet = Set(recent)
            var list = recent
            for summary in summaries where !recentSet.contains(summary.tag) {
                list.append(summary.tag)
            }
            ordered = list
        case .pinyin:
            let locale = Locale(identifier: "zh_CN")
            ordered = summaries.map(\.tag).sorted { lhs, rhs in
                lhs.compare(rhs, options: [.caseInsensitive], range: nil, locale: locale) == .orderedAscending
            }
        }
        return Array(ordered.filter { !used.contains($0) }.prefix(20))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TextField("标题（可选）", text: $title, axis: .vertical)
                        .font(.title3.weight(.semibold))
                        .lineLimit(1...3)

                    Divider()

                    ZStack(alignment: .topLeading) {
                        if content.isEmpty {
                            Text("此刻在想什么？支持 Markdown 与 #标签")
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                        }
                        TextEditor(text: $content)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 220)
                    }

                    if !insertableTags.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("快速插入标签")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(insertableTags, id: \.self) { tag in
                                        Button {
                                            insertTag(tag)
                                        } label: {
                                            TagChip(text: TagParser.display(tag))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    if !liveTags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(liveTags, id: \.self) { tag in
                                    TagChip(text: TagParser.display(tag))
                                }
                            }
                        }
                    } else if existingId == nil && !settings.defaultTag.isEmpty {
                        Label("保存时将自动添加 #\(settings.defaultTag)", systemImage: "tag")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if !imageAttachments.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(imageAttachments) { attachment in
                                    ZStack(alignment: .topTrailing) {
                                        AttachmentImageView(attachment: attachment, height: 120)
                                            .frame(width: 120)
                                        Button {
                                            removeAttachment(attachment)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.title3)
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, .black.opacity(0.55))
                                        }
                                        .padding(4)
                                    }
                                }
                            }
                        }
                    }

                    HStack(spacing: 16) {
                        PhotosPicker(selection: $pickedItems, maxSelectionCount: 9, matching: .images) {
                            Label("添加图片", systemImage: "photo.on.rectangle.angled")
                                .font(.subheadline)
                        }
                        Button {
                            openCamera()
                        } label: {
                            Label("拍照", systemImage: "camera")
                                .font(.subheadline)
                        }
                        if isLoadingImages {
                            ProgressView()
                        }
                        Spacer(minLength: 0)
                        Text("\(content.count) 字")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(existingId == nil ? "新建笔记" : "编辑笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        save()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: pickedItems) { _, items in
                guard !items.isEmpty else { return }
                Task { @MainActor in
                    await loadPicked(items)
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
            .alert("提示", isPresented: $showCameraAlert) {
                Button("好的", role: .cancel) {}
            } message: {
                Text(cameraAlertMessage)
            }
        }
    }

    private func insertTag(_ tag: String) {
        let token = TagParser.display(tag)
        if content.isEmpty || content.hasSuffix("\n") || content.hasSuffix(" ") {
            content += token + " "
        } else {
            content += " " + token + " "
        }
    }

    private func openCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            cameraAlertMessage = "当前设备不支持拍照。"
            showCameraAlert = true
            return
        }
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .denied || status == .restricted {
            cameraAlertMessage = "没有相机权限，请在系统「设置 → IdeaMemo」中允许使用相机。"
            showCameraAlert = true
            return
        }
        showCamera = true
    }

    private func handleCaptured(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.85),
              let attachment = store.saveAttachmentData(data, type: .image, ext: "jpg") else {
            cameraAlertMessage = "照片保存失败，请重试。"
            showCameraAlert = true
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
        attachments.removeAll { $0.id == attachment.id }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasBody = !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard !trimmedTitle.isEmpty || hasBody || !attachments.isEmpty else {
            dismiss()
            return
        }
        let finalTitle: String? = trimmedTitle.isEmpty ? nil : trimmedTitle
        if let id = existingId {
            store.updateNote(id: id, title: finalTitle, content: content, attachments: attachments)
        } else {
            let finalContent = TagParser.applyingDefaultTag(content, defaultTag: settings.defaultTag)
            store.addNote(title: finalTitle, content: finalContent, attachments: attachments)
        }
        dismiss()
    }
}
