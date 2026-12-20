import SwiftUI
import UIKit
import Observation

/// Bridge to the underlying `UITextView` so the formatting toolbar can edit at the current
/// cursor / selection and drive undo / redo.
@Observable
final class MarkdownEditorController {
    @ObservationIgnored weak var textView: UITextView?
    @ObservationIgnored var onTextChange: ((String) -> Void)?

    private(set) var canUndo = false
    private(set) var canRedo = false
    private(set) var isFocused = false

    func refresh() {
        guard let tv = textView else {
            canUndo = false
            canRedo = false
            isFocused = false
            return
        }
        canUndo = tv.undoManager?.canUndo ?? false
        canRedo = tv.undoManager?.canRedo ?? false
        isFocused = tv.isFirstResponder
    }

    func dismissKeyboard() {
        textView?.resignFirstResponder()
        refresh()
    }

    func undo() {
        guard let tv = textView else { return }
        tv.becomeFirstResponder()
        tv.undoManager?.undo()
        onTextChange?(tv.text)
        refresh()
    }

    func redo() {
        guard let tv = textView else { return }
        tv.becomeFirstResponder()
        tv.undoManager?.redo()
        onTextChange?(tv.text)
        refresh()
    }

    /// Replaces a UTF-16 range through `UITextView.insertText` (so the edit participates in
    /// undo / redo and triggers the delegate) and restores the requested selection.
    @discardableResult
    func replace(range: NSRange, with replacement: String, selection: NSRange?) -> Bool {
        guard let tv = textView else { return false }
        let length = (tv.text as NSString).length
        let location = min(max(range.location, 0), length)
        let safeLength = min(max(range.length, 0), length - location)
        let safeRange = NSRange(location: location, length: safeLength)
        if !tv.isFirstResponder {
            tv.becomeFirstResponder()
        }
        tv.selectedRange = safeRange
        if replacement.isEmpty {
            if safeLength > 0 {
                tv.deleteBackward()
            }
        } else {
            tv.insertText(replacement)
        }
        if let selection {
            let newLength = (tv.text as NSString).length
            let selLocation = min(max(selection.location, 0), newLength)
            let selLength = min(max(selection.length, 0), newLength - selLocation)
            tv.selectedRange = NSRange(location: selLocation, length: selLength)
        }
        onTextChange?(tv.text)
        refresh()
        return true
    }
}

// MARK: - Markdown formatting operations

extension MarkdownEditorController {
    private static let checklistMarkers = ["- [ ] ", "- [x] ", "- [X] "]
    private static let bulletMarkers = ["- ", "* ", "+ "]
    private static let headingMarkers = (1...6).map { String(repeating: "#", count: $0) + " " }

    private func clampedRange(_ range: NSRange, length: Int) -> NSRange {
        let location = min(max(range.location, 0), length)
        let len = min(max(range.length, 0), length - location)
        return NSRange(location: location, length: len)
    }

    /// Wraps the selection with inline markers, or inserts `placeholder` between them.
    /// Tapping again on already wrapped text removes the markers.
    func wrap(prefix: String, suffix: String, placeholder: String) {
        guard let tv = textView else { return }
        let ns = tv.text as NSString
        let range = clampedRange(tv.selectedRange, length: ns.length)
        let prefixLen = (prefix as NSString).length
        let suffixLen = (suffix as NSString).length
        if range.length > 0 {
            let selected = ns.substring(with: range)
            if range.location >= prefixLen, range.location + range.length + suffixLen <= ns.length {
                let before = ns.substring(with: NSRange(location: range.location - prefixLen, length: prefixLen))
                let after = ns.substring(with: NSRange(location: range.location + range.length, length: suffixLen))
                if before == prefix && after == suffix {
                    let fullRange = NSRange(
                        location: range.location - prefixLen,
                        length: prefixLen + range.length + suffixLen
                    )
                    let newSelection = NSRange(location: range.location - prefixLen, length: range.length)
                    replace(range: fullRange, with: selected, selection: newSelection)
                    return
                }
            }
            let replacement = prefix + selected + suffix
            let newSelection = NSRange(location: range.location + prefixLen, length: range.length)
            replace(range: range, with: replacement, selection: newSelection)
        } else {
            let token = prefix + placeholder + suffix
            let newSelection = NSRange(
                location: range.location + prefixLen,
                length: (placeholder as NSString).length
            )
            replace(range: range, with: token, selection: newSelection)
        }
    }

    /// Inserts plain text at the cursor (replacing any selection) and places the caret after it.
    func insertText(_ text: String) {
        guard let tv = textView else { return }
        let length = (tv.text as NSString).length
        let range = clampedRange(tv.selectedRange, length: length)
        let newLocation = range.location + (text as NSString).length
        replace(range: range, with: text, selection: NSRange(location: newLocation, length: 0))
    }

    func insertTag() {
        insertText("#")
    }

    func insertLink() {
        guard let tv = textView else { return }
        let ns = tv.text as NSString
        let range = clampedRange(tv.selectedRange, length: ns.length)
        let url = "https://"
        let label: String
        if range.length > 0 {
            label = ns.substring(with: range)
        } else {
            label = L("链接文字")
        }
        let replacement = "[\(label)](\(url))"
        let urlLocation = range.location + 1 + (label as NSString).length + 2
        replace(
            range: range,
            with: replacement,
            selection: NSRange(location: urlLocation, length: (url as NSString).length)
        )
    }

    func insertCodeBlock() {
        guard let tv = textView else { return }
        let ns = tv.text as NSString
        let range = clampedRange(tv.selectedRange, length: ns.length)
        if range.length > 0 {
            let selected = ns.substring(with: range)
            let replacement = "```\n\(selected)\n```"
            let innerLocation = range.location + 4
            replace(
                range: range,
                with: replacement,
                selection: NSRange(location: innerLocation, length: (selected as NSString).length)
            )
        } else {
            let needsLeadingNewline = range.location > 0 && ns.character(at: range.location - 1) != 10
            let prefix = needsLeadingNewline ? "\n" : ""
            let replacement = prefix + "```\n\n```"
            let cursorLocation = range.location + (prefix as NSString).length + 4
            replace(range: range, with: replacement, selection: NSRange(location: cursorLocation, length: 0))
        }
    }

    func insertDivider() {
        guard let tv = textView else { return }
        let ns = tv.text as NSString
        let range = clampedRange(tv.selectedRange, length: ns.length)
        let needsLeadingNewline = range.location > 0 && ns.character(at: range.location - 1) != 10
        let prefix = needsLeadingNewline ? "\n" : ""
        let replacement = prefix + "---\n"
        let cursorLocation = range.location + (replacement as NSString).length
        replace(range: range, with: replacement, selection: NSRange(location: cursorLocation, length: 0))
    }

    // MARK: - Line-based styles

    private struct LineBlock {
        let range: NSRange
        let lines: [String]
        let trailingNewline: Bool
        let collapsed: Bool
    }

    private func currentLineBlock() -> LineBlock? {
        guard let tv = textView else { return nil }
        let ns = tv.text as NSString
        let fullLength = ns.length
        let selection = clampedRange(tv.selectedRange, length: fullLength)
        var end = selection.location + selection.length
        if selection.length > 0, end > selection.location, end <= fullLength {
            if ns.character(at: end - 1) == 10 {
                end -= 1
            }
        }
        let effectiveLength = max(0, end - selection.location)
        let lineRange = ns.lineRange(for: NSRange(location: selection.location, length: effectiveLength))
        let block = ns.substring(with: lineRange)
        let trailingNewline = block.hasSuffix("\n")
        let body = trailingNewline ? String(block.dropLast()) : block
        return LineBlock(
            range: lineRange,
            lines: body.components(separatedBy: "\n"),
            trailingNewline: trailingNewline,
            collapsed: selection.length == 0
        )
    }

    private func applyLineBlock(_ newLines: [String], block: LineBlock) {
        var newBlock = newLines.joined(separator: "\n")
        if block.trailingNewline {
            newBlock += "\n"
        }
        let newSelection: NSRange
        if block.collapsed && newLines.count == 1 {
            let lineLength = (newLines[0] as NSString).length
            newSelection = NSRange(location: block.range.location + lineLength, length: 0)
        } else {
            newSelection = NSRange(location: block.range.location, length: (newBlock as NSString).length)
        }
        replace(range: block.range, with: newBlock, selection: newSelection)
    }

    /// Returns the markdown marker at the start of a line (e.g. `"- "`, `"1. "`, `"## "`).
    private func marker(of line: String) -> String? {
        for marker in Self.checklistMarkers + Self.bulletMarkers + Self.headingMarkers + ["> "] {
            if line.hasPrefix(marker) {
                return marker
            }
        }
        if let range = line.range(of: "^\\d+\\. ", options: .regularExpression) {
            return String(line[range])
        }
        return nil
    }

    private func isBlank(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func toggleLineStyle(markers: [String], target: String) {
        guard let block = currentLineBlock() else { return }
        let nonEmpty = block.lines.filter { !isBlank($0) }
        let allStyled = !nonEmpty.isEmpty && nonEmpty.allSatisfy { line in
            guard let m = marker(of: line) else { return false }
            return markers.contains(m)
        }
        let newLines: [String] = block.lines.map { line in
            if isBlank(line) && block.lines.count > 1 {
                return line
            }
            let content: String
            if let m = marker(of: line) {
                content = String(line.dropFirst(m.count))
            } else {
                content = line
            }
            return allStyled ? content : target + content
        }
        applyLineBlock(newLines, block: block)
    }

    func toggleBulletList() {
        toggleLineStyle(markers: Self.bulletMarkers, target: "- ")
    }

    func toggleChecklist() {
        toggleLineStyle(markers: Self.checklistMarkers, target: "- [ ] ")
    }

    func toggleQuote() {
        toggleLineStyle(markers: ["> "], target: "> ")
    }

    func toggleHeading(level: Int) {
        guard let block = currentLineBlock() else { return }
        let prefix = String(repeating: "#", count: max(1, min(level, 6))) + " "
        let nonEmpty = block.lines.filter { !isBlank($0) }
        let allMatch = !nonEmpty.isEmpty && nonEmpty.allSatisfy { $0.hasPrefix(prefix) }
        let newLines: [String] = block.lines.map { line in
            if isBlank(line) && block.lines.count > 1 {
                return line
            }
            let content: String
            if let m = marker(of: line) {
                content = String(line.dropFirst(m.count))
            } else {
                content = line
            }
            return allMatch ? content : prefix + content
        }
        applyLineBlock(newLines, block: block)
    }

    func toggleNumberedList() {
        guard let block = currentLineBlock() else { return }
        let nonEmpty = block.lines.filter { !isBlank($0) }
        let allNumbered = !nonEmpty.isEmpty && nonEmpty.allSatisfy { line in
            line.range(of: "^\\d+\\. ", options: .regularExpression) != nil
        }
        var number = 1
        let newLines: [String] = block.lines.map { line in
            if isBlank(line) && block.lines.count > 1 {
                return line
            }
            let content: String
            if let m = marker(of: line) {
                content = String(line.dropFirst(m.count))
            } else {
                content = line
            }
            if allNumbered {
                return content
            }
            let prefixed = "\(number). " + content
            number += 1
            return prefixed
        }
        applyLineBlock(newLines, block: block)
    }
}

// MARK: - SwiftUI wrapper

/// Markdown source editor backed by `UITextView` (exposes selection + undo manager).
struct MarkdownEditor: UIViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat = 17
    var minHeight: CGFloat = 220
    let controller: MarkdownEditorController

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.textColor = UIColor.label
        textView.tintColor = UIColor(Theme.accent)
        textView.font = UIFont.systemFont(ofSize: fontSize)
        textView.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        textView.textContainer.lineFragmentPadding = 0
        textView.isScrollEnabled = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsEditingTextAttributes = false
        textView.dataDetectorTypes = []
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.autocapitalizationType = .sentences
        textView.autocorrectionType = .default
        textView.spellCheckingType = .no
        textView.keyboardDismissMode = .interactive
        textView.text = text
        controller.textView = textView
        controller.onTextChange = { [weak coordinator = context.coordinator] newValue in
            coordinator?.applyTextFromController(newValue)
        }
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        controller.textView = uiView
        if uiView.font?.pointSize != fontSize {
            uiView.font = UIFont.systemFont(ofSize: fontSize)
        }
        if uiView.text != text {
            uiView.text = text
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(minHeight, ceil(fitting.height)))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MarkdownEditor

        init(_ parent: MarkdownEditor) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            if parent.text != textView.text {
                parent.text = textView.text
            }
            parent.controller.refresh()
            DispatchQueue.main.async { [weak self] in
                self?.parent.controller.refresh()
            }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            parent.controller.refresh()
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.controller.refresh()
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.controller.refresh()
        }

        func applyTextFromController(_ newValue: String) {
            if parent.text != newValue {
                parent.text = newValue
            }
        }
    }
}
