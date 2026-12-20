import SwiftUI

/// Notes created in a given year, optionally filtered to a single month
/// (mirrors Android `YearDetailPage`).
struct YearDetailView: View {
    @Environment(NoteStore.self) private var store
    let year: String

    @State private var selectedMonth: String?
    @State private var showMonthSheet = false

    private var allNotes: [Note] {
        store.notes(inYear: year)
    }

    private var notes: [Note] {
        guard let month = selectedMonth else { return allNotes }
        return allNotes.filter { DateText.month($0.createTime) == month }
    }

    private var title: String {
        if let month = selectedMonth {
            return "\(year)/\(month)"
        }
        return year
    }

    private var emptyMessage: String {
        selectedMonth == nil ? "这一年还没有笔记" : "这个月还没有笔记"
    }

    var body: some View {
        Group {
            if notes.isEmpty {
                EmptyStateView(icon: "calendar", title: "暂无笔记", message: emptyMessage)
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
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showMonthSheet = true
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
                .accessibilityLabel("筛选月份")
            }
        }
        .sheet(isPresented: $showMonthSheet) {
            MonthFilterSheet(year: year, selectedMonth: $selectedMonth)
                .presentationDetents([.height(300)])
                .presentationDragIndicator(.visible)
        }
    }
}

/// Bottom sheet listing the whole year plus months 01…12.
struct MonthFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    let year: String
    @Binding var selectedMonth: String?

    private let months = (1...12).map { String(format: "%02d", $0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                selectedMonth = nil
                dismiss()
            } label: {
                HStack {
                    Text(year)
                        .font(.body.weight(.medium))
                    Spacer()
                    if selectedMonth == nil {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Theme.accent)
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(months, id: \.self) { month in
                    let isSelected = selectedMonth == month
                    Button {
                        selectedMonth = month
                        dismiss()
                    } label: {
                        Text(month)
                            .font(.system(size: 13))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(isSelected ? Theme.accent : Theme.card)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
    }
}
