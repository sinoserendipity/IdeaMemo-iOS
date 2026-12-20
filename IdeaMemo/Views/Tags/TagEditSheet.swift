import SwiftUI

enum TagEditMode: String, Identifiable {
    case rename
    case hierarchy

    var id: String { rawValue }
}

struct TagEditTarget: Identifiable {
    let tag: String
    let mode: TagEditMode

    var id: String { mode.rawValue + "|" + tag }
}

/// Sheet for renaming a tag or adjusting its hierarchy.
/// Mirrors Android `TagRenameDialog` and `TagHierarchyDialog` (validation, preview and copy).
struct TagEditSheet: View {
    @Environment(NoteStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let tag: String
    let mode: TagEditMode

    @State private var input: String
    @State private var parent: String
    @State private var child: String
    @State private var touched = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name, parent, child
    }

    private static let tagNamePattern = "^[\\u4e00-\\u9fa5a-zA-Z0-9]+(?:/[\\u4e00-\\u9fa5a-zA-Z0-9]+)*$"
    private static let segmentPattern = "^[\\u4e00-\\u9fa5a-zA-Z0-9]+$"
    private let errorRed = Color(red: 0.827, green: 0.259, blue: 0.259)

    init(tag: String, mode: TagEditMode) {
        self.tag = tag
        self.mode = mode
        let current = TagParser.plain(tag).trimmingCharacters(in: .whitespaces)
        _input = State(initialValue: current)
        let parts = current.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        _parent = State(initialValue: parts.first ?? "")
        _child = State(initialValue: parts.dropFirst().joined(separator: "/"))
    }

    // MARK: - Derived values

    private var currentName: String {
        TagParser.plain(tag).trimmingCharacters(in: .whitespaces)
    }

    private var normalizedInput: String {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        return value.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private var renameIsBlank: Bool {
        normalizedInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var renameIsValid: Bool {
        !renameIsBlank && Self.matches(Self.tagNamePattern, normalizedInput)
    }

    private var renameCanConfirm: Bool {
        renameIsValid && normalizedInput != currentName
    }

    private var renameError: String? {
        if renameIsBlank { return "标签名称不能为空" }
        if !renameIsValid { return "只能包含文字、字母、数字和 /" }
        return nil
    }

    private var normalizedParent: String {
        parent.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var normalizedChild: String {
        child.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private var parentValid: Bool {
        Self.matches(Self.segmentPattern, normalizedParent)
    }

    private var childValid: Bool {
        normalizedChild.isEmpty
            || normalizedChild.split(separator: "/", omittingEmptySubsequences: false)
                .allSatisfy { Self.matches(Self.segmentPattern, String($0)) }
    }

    private var finalPath: String {
        var result = normalizedParent
        if !normalizedChild.isEmpty {
            result += "/" + normalizedChild
        }
        return result
    }

    private var hierarchyValid: Bool {
        parentValid && childValid && !finalPath.isEmpty
    }

    private var hierarchyCanConfirm: Bool {
        hierarchyValid && finalPath != currentName
    }

    private var hierarchyError: String? {
        if !parentValid || !childValid { return "只能包含文字、字母、数字和 /" }
        return nil
    }

    private var detents: Set<PresentationDetent> {
        mode == .rename ? [.medium] : [.large]
    }

    private static func matches(_ pattern: String, _ value: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if mode == .rename {
                        renameContent
                    } else {
                        hierarchyContent
                    }
                }
                .padding(16)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Text(LocalizedStringKey(mode == .rename ? "重命名标签" : "调整层级")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        submit()
                    } label: {
                        Text(LocalizedStringKey(mode == .rename ? "重命名" : "应用"))
                            .fontWeight(.semibold)
                    }
                    .disabled(mode == .rename ? !renameCanConfirm : !hierarchyCanConfirm)
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    focusedField = (mode == .rename ? Field.name : Field.parent)
                }
            }
        }
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Theme.card)
    }

    // MARK: - Rename

    private var renameContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("标签名称")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            TextField("标签名称", text: $input)
                .font(.system(size: 15))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .name)
                .submitLabel(.done)
                .onSubmit {
                    submit()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(fieldBackground)
                .onChange(of: input) { _, newValue in
                    touched = true
                    let cleaned = newValue
                        .replacingOccurrences(of: "#", with: "")
                        .replacingOccurrences(of: "\n", with: "")
                    if cleaned != newValue {
                        input = cleaned
                    }
                }

            Text("重命名后，所有笔记中的该标签及子标签都会同步更新。")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            if touched, let error = renameError {
                Text(LocalizedStringKey(error))
                    .font(.system(size: 12))
                    .foregroundStyle(errorRed)
            }
        }
    }

    // MARK: - Hierarchy

    private var hierarchyContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("分别编辑父标签和子标签，把这个标签及其所有子标签移动到新的层级。例如 #读书/小说 → #阅读/小说，或 #阅读 → #阅读/小说。")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            Text("父标签（一级）")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            TextField("例如：阅读", text: $parent)
                .font(.system(size: 15))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .parent)
                .submitLabel(.next)
                .onSubmit {
                    focusedField = .child
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(fieldBackground)
                .onChange(of: parent) { _, newValue in
                    touched = true
                    let cleaned = newValue
                        .replacingOccurrences(of: "#", with: "")
                        .replacingOccurrences(of: "\n", with: "")
                    if cleaned != newValue {
                        parent = cleaned
                    }
                }

            Text("子标签（二级，可选）")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            TextField("例如：小说，或 小说/科幻", text: $child)
                .font(.system(size: 15))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focusedField, equals: .child)
                .submitLabel(.done)
                .onSubmit {
                    submit()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(fieldBackground)
                .onChange(of: child) { _, newValue in
                    touched = true
                    let cleaned = newValue
                        .replacingOccurrences(of: "#", with: "")
                        .replacingOccurrences(of: "\n", with: "")
                    if cleaned != newValue {
                        child = cleaned
                    }
                }

            HStack(spacing: 4) {
                Text("调整后：")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text(finalPath.isEmpty ? "#" : "#" + finalPath)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(hierarchyValid ? Theme.accent : errorRed)
            }
            .padding(.top, 2)

            Text("所有笔记中的该标签会一次性同步更新。子标签留空则只保留父标签。")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            if touched, let error = hierarchyError {
                Text(LocalizedStringKey(error))
                    .font(.system(size: 12))
                    .foregroundStyle(errorRed)
            }
        }
    }

    // MARK: - Submit

    private func submit() {
        switch mode {
        case .rename:
            guard renameCanConfirm else { return }
            store.renameTag(from: tag, to: normalizedInput)
        case .hierarchy:
            guard hierarchyCanConfirm else { return }
            store.renameTag(from: tag, to: finalPath)
        }
        dismiss()
    }
}
