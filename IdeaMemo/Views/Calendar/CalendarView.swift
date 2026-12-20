import SwiftUI
import UIKit

/// Calendar tab: month card with activity dots / day thumbnails on top, then the notes
/// created on the selected day. Mirrors Android `CalenderPage` + `CardCalender`.
struct CalendarView: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @State private var path: [Int64] = []
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var visibleMonth: Date = CalendarView.startOfMonth(Date())
    @State private var viewerTarget: ImageViewerTarget?
    @State private var shareImage: ShareImageItem?
    @State private var deleteTarget: Note?
    @State private var toastText: String?

    private let calendar = Calendar.current
    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    // MARK: - Formatters

    private static let zhLocale = Locale(identifier: "zh_CN")

    private static func makeFormatter(_ format: String, locale: String = "zh_CN") -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        return formatter
    }

    private static let fullDateFormatter = makeFormatter("yyyy年M月d日")
    private static let weekdayFormatter = makeFormatter("EEEE")
    private static let headerDateFormatter = makeFormatter("M月d日")
    private static let shortWeekdayFormatter = makeFormatter("EEE")
    private static let monthTitleFormatter = makeFormatter("yyyy年M月")
    private static let timeFormatter = makeFormatter("HH:mm", locale: "en_US_POSIX")

    private static let enFullDateFormatter = makeFormatter("MMMM d, yyyy", locale: "en_US_POSIX")
    private static let enWeekdayFormatter = makeFormatter("EEEE", locale: "en_US_POSIX")
    private static let enHeaderDateFormatter = makeFormatter("MMM d", locale: "en_US_POSIX")
    private static let enShortWeekdayFormatter = makeFormatter("EEE", locale: "en_US_POSIX")
    private static let enMonthTitleFormatter = makeFormatter("MMMM yyyy", locale: "en_US_POSIX")

    private static func startOfMonth(_ date: Date) -> Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: date)
        return cal.date(from: comps) ?? date
    }

    private var isEnglish: Bool {
        switch settings.language {
        case .en: return true
        case .zhHans: return false
        case .system: return Locale.preferredLanguages.first?.hasPrefix("en") == true
        }
    }

    private var fullDateText: String {
        if isEnglish {
            let day = Self.enFullDateFormatter.string(from: selectedDate)
            let weekday = Self.enWeekdayFormatter.string(from: selectedDate)
            return "\(day) · \(weekday)"
        }
        let day = Self.fullDateFormatter.string(from: selectedDate)
        let weekday = Self.weekdayFormatter.string(from: selectedDate)
        return "\(day) · \(weekday)"
    }

    private var selectedHeaderDateText: String {
        if isEnglish {
            let day = Self.enHeaderDateFormatter.string(from: selectedDate)
            let weekday = Self.enShortWeekdayFormatter.string(from: selectedDate)
            return "\(day) · \(weekday)"
        }
        let day = Self.headerDateFormatter.string(from: selectedDate)
        let weekday = Self.shortWeekdayFormatter.string(from: selectedDate)
        return "\(day) · \(weekday)"
    }

    private var monthTitleText: String {
        if isEnglish {
            return Self.enMonthTitleFormatter.string(from: visibleMonth)
        }
        return Self.monthTitleFormatter.string(from: visibleMonth)
    }

    // MARK: - Derived data

    private var dayCounts: [Date: Int] {
        store.dayCounts(useUpdateTime: settings.sortTime.usesUpdateTime)
    }

    private var firstImages: [Date: Attachment] {
        store.firstImageByDay(useUpdateTime: settings.sortTime.usesUpdateTime)
    }

    private var selectedNotes: [Note] {
        store.notes(on: selectedDate)
    }

    private var weekdayOrder: [Int] {
        let first = calendar.firstWeekday
        return (0..<7).map { ((first - 1 + $0) % 7) + 1 }
    }

    private var weekdaySymbols: [String] {
        let symbols = isEnglish
            ? ["S", "M", "T", "W", "T", "F", "S"]
            : calendar.veryShortWeekdaySymbols
        return weekdayOrder.map { symbols[$0 - 1] }
    }

    private var monthDays: [Date?] {
        let first = visibleMonth
        guard let range = calendar.range(of: .day, in: .month, for: first) else { return [] }
        let firstWeekday = calendar.component(.weekday, from: first)
        let leading = (firstWeekday - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: first) {
                days.append(calendar.startOfDay(for: date))
            }
        }
        while days.count % 7 != 0 {
            days.append(nil)
        }
        return days
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { newValue in
                if !newValue { deleteTarget = nil }
            }
        )
    }

    // MARK: - Body

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: 10) {
                        monthCard
                        selectedHeader
                        if selectedNotes.isEmpty {
                            EmptyStateView(
                                icon: "calendar",
                                title: "这一天还没有笔记",
                                message: "换个日期看看，或回到首页点 + 记录此刻"
                            )
                            .frame(minHeight: 220)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(selectedNotes) { note in
                                    calendarNoteCard(note)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 24)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onDisappear {
                AudioPlayback.shared.stop()
            }
            .navigationDestination(for: Int64.self) { id in
                NoteDetailView(noteId: id)
            }
            .fullScreenCover(item: $viewerTarget) { target in
                ImageViewer(target: target)
            }
            .sheet(item: $shareImage) { item in
                ActivityView(items: [item.image])
            }
            .overlay(alignment: .bottom) {
                toastOverlay
            }
            .animation(.easeInOut(duration: 0.2), value: toastText)
            .confirmationDialog("移入回收站？", isPresented: deleteBinding, titleVisibility: .visible) {
                Button("移入回收站", role: .destructive) {
                    if let target = deleteTarget {
                        store.moveToTrash([target.id])
                        showToast("已移入回收站")
                    }
                    deleteTarget = nil
                }
                Button("取消", role: .cancel) {
                    deleteTarget = nil
                }
            } message: {
                Text("之后可在「设置 → 回收站」中恢复")
            }
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("日历")
                    .font(.system(size: 22, weight: .bold))
                Text(fullDateText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                goToToday()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.system(size: 13, weight: .semibold))
                    Text("今天")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.card)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    // MARK: - Month card

    private var monthCard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                Text(monthTitleText)
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button {
                    shiftMonth(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                Button {
                    shiftMonth(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 8)
            .padding(.trailing, 2)

            HStack(spacing: 0) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 2)

            LazyVGrid(columns: gridColumns, spacing: 0) {
                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        dayCell(date)
                    } else {
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func dayCell(_ date: Date) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(date)
        let count = dayCounts[date] ?? 0
        let level = DayLevel(count: count)
        let attachment = firstImages[date]

        ZStack {
            if let attachment, let image = store.image(for: attachment) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.35)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Text("\(calendar.component(.day, from: date))")
                    .font(.system(size: 14, weight: (isSelected || isToday) ? .bold : .medium))
                    .foregroundStyle(dayTextColor(isSelected: isSelected, isToday: isToday, hasImage: attachment != nil))
                    .shadow(color: attachment != nil ? Color.black.opacity(0.55) : Color.clear, radius: 3)
                if level != .zero {
                    Circle()
                        .fill(dayDotColor(isSelected: isSelected, hasImage: attachment != nil))
                        .opacity(level.dotAlpha)
                        .frame(width: 4, height: 4)
                        .padding(.top, 3)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
        }
        .aspectRatio(1, contentMode: .fit)
        .background(dayBackground(isSelected: isSelected, isToday: isToday))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isToday && !isSelected ? Theme.accent.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .padding(.horizontal, 3)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            selectedDate = date
        }
    }

    private func dayTextColor(isSelected: Bool, isToday: Bool, hasImage: Bool) -> Color {
        if isSelected { return Color.white }
        if hasImage { return Color.white }
        if isToday { return Theme.accent }
        return Color.primary
    }

    private func dayDotColor(isSelected: Bool, hasImage: Bool) -> Color {
        if isSelected || hasImage { return Color.white }
        return Theme.accent
    }

    private func dayBackground(isSelected: Bool, isToday: Bool) -> Color {
        if isSelected { return Theme.accent }
        if isToday { return Theme.accent.opacity(0.10) }
        return Color.clear
    }

    // MARK: - Selected date header

    private var selectedHeader: some View {
        let notes = selectedNotes
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selectedHeaderDateText)
                    .font(.system(size: 15, weight: .bold))
                Text(notes.isEmpty ? L("这一天还没有笔记") : Lf("%lld 条笔记", notes.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    // MARK: - Note card

    private func calendarNoteCard(_ note: Note) -> some View {
        let images = note.attachments.filter { $0.type == .image }
        let card = VStack(alignment: .leading, spacing: 8) {
            Text(Self.timeFormatter.string(from: Date(millis: note.createTime)))
                .font(.subheadline.weight(.semibold))
            if let title = note.title, !title.isEmpty {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
            }
            if !note.content.isEmpty {
                MarkdownPreviewText(text: note.content, lineLimit: 5)
            }
            if !images.isEmpty {
                imagesRow(note: note, images: images)
            }
            let audios = note.attachments.filter { $0.type == .audio }
            if !audios.isEmpty {
                VStack(spacing: 6) {
                    ForEach(audios) { attachment in
                        AudioPlayerCard(attachment: attachment)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            path.append(note.id)
        }
        return card.contextMenu {
            Button {
                copyNote(note)
            } label: {
                Label("复制", systemImage: "doc.on.doc")
            }
            Button {
                shareAsImage(note)
            } label: {
                Label("分享为图片", systemImage: "photo.on.rectangle")
            }
            Button(role: .destructive) {
                deleteTarget = note
            } label: {
                Label("移入回收站", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func imagesRow(note: Note, images: [Attachment]) -> some View {
        if images.count == 1 {
            imageThumb(note: note, images: images, index: 0, size: 80)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { index, _ in
                        imageThumb(note: note, images: images, index: index, size: 60)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func imageThumb(note: Note, images: [Attachment], index: Int, size: CGFloat) -> some View {
        if let image = store.image(for: images[index]) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture {
                    openViewer(note: note, images: images, index: index)
                }
        } else {
            Theme.field
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toastText {
            Text(toastText)
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.78))
                .clipShape(Capsule())
                .padding(.bottom, 24)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Actions

    private func goToToday() {
        let now = Date()
        selectedDate = calendar.startOfDay(for: now)
        visibleMonth = Self.startOfMonth(now)
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: visibleMonth) {
            visibleMonth = Self.startOfMonth(next)
        }
    }

    private func openViewer(note: Note, images: [Attachment], index: Int) {
        let uiImages = images.compactMap { store.image(for: $0) }
        guard !uiImages.isEmpty else { return }
        let safeIndex = min(max(index, 0), uiImages.count - 1)
        viewerTarget = ImageViewerTarget(
            images: uiImages,
            startIndex: safeIndex,
            dateText: DateText.full(note.createTime)
        )
    }

    private func copyNote(_ note: Note) {
        var parts: [String] = []
        if let title = note.title, !title.isEmpty {
            parts.append(title)
        }
        if !note.content.isEmpty {
            parts.append(note.content)
        }
        let text = parts.joined(separator: "\n\n")
        guard !text.isEmpty else { return }
        UIPasteboard.general.string = text
        showToast("已复制到剪贴板")
    }

    private func shareAsImage(_ note: Note) {
        let images = note.attachments
            .filter { $0.type == .image }
            .compactMap { store.image(for: $0) }
        if let image = ShareImageRenderer.render(note: note, images: images, autoLink: settings.autoLinkEnabled) {
            shareImage = ShareImageItem(image: image)
        } else {
            showToast("生成图片失败")
        }
    }

    private func showToast(_ text: String) {
        let message = L(text)
        toastText = message
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if toastText == message {
                toastText = nil
            }
        }
    }
}
