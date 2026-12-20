import Foundation

/// Time range options for AI summaries (mirrors Android `SummaryRange`).
enum SummaryRange: String, CaseIterable, Identifiable {
    case days7, month1, months3, halfYear

    var id: String { rawValue }

    /// Natural days counted back from now.
    var days: Int {
        switch self {
        case .days7: return 7
        case .month1: return 30
        case .months3: return 90
        case .halfYear: return 180
        }
    }

    /// Chip label shown in the UI (Simplified Chinese source key).
    var label: String {
        switch self {
        case .days7: return "最近 7 天"
        case .month1: return "最近一个月"
        case .months3: return "最近三个月"
        case .halfYear: return "最近半年"
        }
    }

    /// Phrase inserted into the prompt, e.g. "以下是我最近 7 天记录的笔记".
    var promptLabel: String {
        if L10n.isEnglish {
            switch self {
            case .days7: return "the last 7 days"
            case .month1: return "the last month"
            case .months3: return "the last 3 months"
            case .halfYear: return "the last half year"
            }
        }
        return label
    }
}

/// Builds the plain-text notes source sent to DeepSeek (mirrors Android `AiSummaryViewModel`).
enum AISummarySource {
    static let maxNotes = 120
    static let maxNoteChars = 800

    /// Active notes with non-empty content created within `range`, newest first, at most 120.
    static func notes(from all: [Note], range: SummaryRange, now: Int64 = Date.nowMillis) -> [Note] {
        let cutoff = now - Int64(range.days) * 24 * 60 * 60 * 1000
        let filtered = all.filter { note in
            !note.isDeleted
                && note.createTime >= cutoff
                && !note.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let sorted = filtered.sorted { $0.createTime > $1.createTime }
        return Array(sorted.prefix(maxNotes))
    }

    /// `【yyyy/MM/dd】 title\ncontent` entries joined by blank lines; each note truncated to 800 chars.
    static func text(for notes: [Note]) -> String {
        notes.map { note in
            var entry = "【\(DateText.slashDay(note.createTime))】"
            if let title = note.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                entry += " " + title
            }
            entry += "\n" + String(note.content.prefix(maxNoteChars))
            return entry
        }.joined(separator: "\n\n")
    }
}

/// Prompts sent to DeepSeek. The Chinese prompts are identical to the Android app; English
/// prompts are used when the interface language is English.
enum AIPrompt {
    static var summarySystem: String {
        if L10n.isEnglish {
            return """
            You are the private note assistant of IdeaMemo. Summarize and reflect only on the notes the user provides; do not add outside facts and do not guess intent that is not written in the notes.
            Use English, stay neutral, accurate and concise, keep key numbers and conclusions, and present the result as short Markdown bullet points within 500 words.
            Always output two sections with level-2 headings:
            ## Summary
            Outline the main topics, events and progress recorded during this period.
            ## Thoughts & Insights
            Identify recurring concerns, moods or tendencies from the notes and give gentle, actionable suggestions; if there are few notes or not enough information, say so honestly and do not make things up.
            """
        }
        return """
        你是 IdeaMemo 私人笔记助手。只根据用户提供的笔记内容总结与思考，不补充外部事实，不猜测未写明的意图。
        使用简体中文，保持中立、准确、紧凑，保留关键数字与结论。使用简短 Markdown 分点呈现，控制在 500 字以内。
        固定输出两部分，使用二级标题：
        ## 内容总结
        概括这段时间主要记录的主题、事件与进展。
        ## 思考与洞察
        基于笔记内容归纳反复出现的关注点、情绪或倾向，并给出温和、可执行的建议；若笔记较少或信息不足，如实说明，不要编造。
        """
    }

    static var askSystem: String {
        if L10n.isEnglish {
            return """
            You are the private note assistant of IdeaMemo. The user provides their own notes and a question.
            Answer only from the notes provided; do not add outside facts and do not guess intent that is not written in the notes.
            Use English, stay accurate, concise and well organized, and use short Markdown bullet points when helpful.
            If the notes do not contain enough information to answer, say so honestly and do not make things up; you may end by suggesting the user check the original notes.
            """
        }
        return """
        你是 IdeaMemo 私人笔记助手。用户会提供自己的笔记和一个问题。
        只根据用户提供的笔记内容回答问题，不补充外部事实，不猜测笔记未写明的意图。
        使用简体中文，保持准确、简洁、有条理，可用简短 Markdown 分点。
        若笔记中没有足够信息回答，如实说明，不要编造；最后可提示用户参考笔记原文。
        """
    }

    static func summaryUser(notesText: String, rangeLabel: String) -> String {
        if L10n.isEnglish {
            return "Here are the notes I recorded during \(rangeLabel). Please summarize and reflect on them as instructed:\n\n\(notesText)"
        }
        return "以下是我 \(rangeLabel) 记录的笔记，请按系统要求进行总结与思考：\n\n\(notesText)"
    }

    static func askUser(userText: String, notesText: String, rangeLabel: String) -> String {
        if L10n.isEnglish {
            return "Here are the notes I recorded during \(rangeLabel). Please answer my question using only these notes:\n\n\(notesText)\n\nMy question is: \(userText)"
        }
        return "以下是我 \(rangeLabel) 记录的笔记，请只依据这些笔记回答我的问题：\n\n\(notesText)\n\n我的问题是：\(userText)"
    }

    static var testMessage: String {
        if L10n.isEnglish {
            return "Reply with exactly two letters: OK"
        }
        return "请只回复 OK 两个字母。"
    }
}
