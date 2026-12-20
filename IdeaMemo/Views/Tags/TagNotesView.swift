import SwiftUI

/// Notes carrying a given tag; pushed from `TagsView` / `HomeView` / `NoteDetailView`.
struct TagNotesView: View {
    @Environment(NoteStore.self) private var store
    let tag: String

    private var notes: [Note] {
        store.notes(taggedWith: tag)
    }

    var body: some View {
        Group {
            if notes.isEmpty {
                EmptyStateView(icon: "number", title: "暂无笔记", message: "没有包含该标签的笔记")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(notes) { note in
                            NavigationLink {
                                NoteDetailView(noteId: note.id)
                            } label: {
                                NoteCardView(note: note)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(TagParser.display(tag))
        .navigationBarTitleDisplayMode(.inline)
    }
}
