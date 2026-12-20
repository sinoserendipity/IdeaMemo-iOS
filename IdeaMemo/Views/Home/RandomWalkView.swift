import SwiftUI

/// Card-stack random walk (mirrors the Android `ExplorePage`): the active notes are shuffled
/// with a seed derived from today's date (so the order stays stable within a day), up to 50
/// cards are kept, and the top card can be swiped left / right to move on. The header offers
/// edit and move-to-trash actions.
struct RandomWalkView: View {
    @Environment(NoteStore.self) private var store

    @State private var queue: [Int64] = []
    @State private var totalCount = 0
    @State private var initialized = false
    @State private var dragOffset: CGFloat = 0
    @State private var editTarget: EditorTarget?
    @State private var deleteTarget: Note?
    @State private var selectedTag: String?

    private var currentNote: Note? {
        guard let id = queue.last, let note = store.note(id: id), !note.isDeleted else { return nil }
        return note
    }

    private var currentIndex: Int {
        max(1, totalCount - queue.count + 1)
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { newValue in
                if !newValue { deleteTarget = nil }
            }
        )
    }

    var body: some View {
        Group {
            if let note = currentNote {
                cardStack(note)
            } else if totalCount == 0 {
                EmptyStateView(
                    icon: "shuffle",
                    title: "还没有笔记",
                    message: "先记下几条灵感，再来随机漫步吧"
                )
            } else {
                EmptyStateView(
                    icon: "checkmark.circle",
                    title: "今天的随机漫步看完了",
                    message: "明天会换一批笔记，也可以先去写几条新的"
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("随机漫步")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            initializeIfNeeded()
        }
        .onDisappear {
            AudioPlayback.shared.stop()
        }
        .sheet(item: $editTarget) { target in
            NoteEditorView(existing: target.isNew ? nil : store.note(id: target.id))
        }
        .navigationDestination(item: $selectedTag) { tag in
            TagNotesView(tag: tag)
        }
        .confirmationDialog("移入回收站？", isPresented: deleteBinding, titleVisibility: .visible) {
            Button("移入回收站", role: .destructive) {
                if let target = deleteTarget {
                    store.moveToTrash([target.id])
                    removeTop()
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

    // MARK: - Card stack

    private func cardStack(_ note: Note) -> some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.card)
                    .scaleEffect(0.95)
                    .offset(y: 10)
                    .opacity(0.55)
                    .allowsHitTesting(false)

                cardContent(note)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)
                    .offset(x: dragOffset)
                    .rotationEffect(.degrees(rotationAngle))
                    .gesture(dragGesture)
                    .id(note.id)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            Text("左右滑动切换下一条")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 8)
        }
    }

    private var rotationAngle: Double {
        min(max(Double(dragOffset / 18), -10), 10)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                dragOffset = value.translation.width
            }
            .onEnded { value in
                if abs(value.translation.width) > 90 {
                    let direction: CGFloat = value.translation.width > 0 ? 1 : -1
                    withAnimation(.easeIn(duration: 0.2)) {
                        dragOffset = direction * 600
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        removeTop()
                        dragOffset = 0
                    }
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        dragOffset = 0
                    }
                }
            }
    }

    private func cardContent(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("\(currentIndex) / \(totalCount)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Button {
                    deleteTarget = note
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("移入回收站")
                Button {
                    editTarget = EditorTarget(id: note.id, isNew: false)
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("编辑")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let title = note.title, !title.isEmpty {
                        Text(title)
                            .font(.headline)
                    }
                    if !note.content.isEmpty {
                        MarkdownView(text: note.content) { tag in
                            selectedTag = tag
                        }
                    }
                    let images = note.attachments
                        .filter { $0.type == .image }
                        .compactMap { store.image(for: $0) }
                    if !images.isEmpty {
                        NoteImagePager(images: images, dateText: DateText.full(note.createTime))
                    }
                    let audios = note.attachments.filter { $0.type == .audio }
                    if !audios.isEmpty {
                        VStack(spacing: 8) {
                            ForEach(audios) { attachment in
                                AudioPlayerCard(attachment: attachment)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)

            VStack(alignment: .leading, spacing: 2) {
                Text(DateText.full(note.createTime))
                if note.updateTime - note.createTime > 1000 {
                    Text(Lf("更新于 %@", DateText.full(note.updateTime)))
                }
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Actions

    private func initializeIfNeeded() {
        guard !initialized else { return }
        initialized = true
        let active = store.activeNotes
        guard !active.isEmpty else {
            totalCount = 0
            return
        }
        let day = Calendar.current.startOfDay(for: Date())
        var generator = DailySeededGenerator(seed: UInt64(max(0, day.timeIntervalSince1970)))
        var ids = active.map(\.id)
        ids.shuffle(using: &generator)
        let limited = Array(ids.prefix(50))
        queue = limited
        totalCount = limited.count
    }

    private func removeTop() {
        guard !queue.isEmpty else { return }
        queue.removeLast()
        AudioPlayback.shared.stop()
    }
}

/// Small deterministic generator (SplitMix64) so the daily shuffle is reproducible.
private struct DailySeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E3779B97F4A7C15
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
