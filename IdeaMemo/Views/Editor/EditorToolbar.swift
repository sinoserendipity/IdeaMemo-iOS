import SwiftUI
import PhotosUI

/// Horizontally scrollable markdown formatting bar pinned to the bottom of the note editor
/// (undo / redo, inline styles, headings, lists, quote, code, link, tag, image, camera, mic).
struct EditorToolbar: View {
    let controller: MarkdownEditorController
    @Binding var pickedItems: [PhotosPickerItem]
    var isLoadingImages: Bool = false
    var onCamera: () -> Void = {}
    var onRecord: () -> Void = {}

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                toolButton(icon: "arrow.uturn.backward", label: "撤销") {
                    controller.undo()
                }
                .disabled(!controller.canUndo)
                .opacity(controller.canUndo ? 1 : 0.3)

                toolButton(icon: "arrow.uturn.forward", label: "重做") {
                    controller.redo()
                }
                .disabled(!controller.canRedo)
                .opacity(controller.canRedo ? 1 : 0.3)

                separator

                toolButton(icon: "bold", label: "加粗") {
                    controller.wrap(prefix: "**", suffix: "**", placeholder: L("加粗文字"))
                }
                toolButton(icon: "italic", label: "斜体") {
                    controller.wrap(prefix: "*", suffix: "*", placeholder: L("斜体文字"))
                }
                toolButton(icon: "strikethrough", label: "删除线") {
                    controller.wrap(prefix: "~~", suffix: "~~", placeholder: L("删除线文字"))
                }

                separator

                textButton("H1", label: "一级标题") {
                    controller.toggleHeading(level: 1)
                }
                textButton("H2", label: "二级标题") {
                    controller.toggleHeading(level: 2)
                }

                separator

                toolButton(icon: "list.bullet", label: "无序列表") {
                    controller.toggleBulletList()
                }
                toolButton(icon: "list.number", label: "有序列表") {
                    controller.toggleNumberedList()
                }
                toolButton(icon: "checklist", label: "待办") {
                    controller.toggleChecklist()
                }
                toolButton(icon: "text.quote", label: "引用") {
                    controller.toggleQuote()
                }

                separator

                toolButton(icon: "chevron.left.forwardslash.chevron.right", label: "行内代码") {
                    controller.wrap(prefix: "`", suffix: "`", placeholder: "code")
                }
                toolButton(icon: "curlybraces", label: "代码块") {
                    controller.insertCodeBlock()
                }
                toolButton(icon: "minus", label: "分割线") {
                    controller.insertDivider()
                }

                separator

                toolButton(icon: "link", label: "链接") {
                    controller.insertLink()
                }
                toolButton(icon: "number", label: "标签") {
                    controller.insertTag()
                }

                separator

                PhotosPicker(selection: $pickedItems, maxSelectionCount: 9, matching: .images) {
                    toolbarIcon("photo")
                }
                .accessibilityLabel("添加图片")

                toolButton(icon: "camera", label: "拍照") {
                    onCamera()
                }
                toolButton(icon: "mic", label: "录音") {
                    onRecord()
                }

                if isLoadingImages {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 32, height: 34)
                }

                separator

                toolButton(icon: "keyboard.chevron.compact.down", label: "收起键盘") {
                    controller.dismissKeyboard()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.2))
            .frame(width: 1, height: 20)
            .padding(.horizontal, 4)
    }

    private func toolbarIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 16))
            .foregroundStyle(Color.primary)
            .frame(width: 36, height: 34)
            .contentShape(Rectangle())
    }

    private func toolButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            toolbarIcon(icon)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(label)))
    }

    private func textButton(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.primary)
                .frame(width: 36, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(label)))
    }
}
