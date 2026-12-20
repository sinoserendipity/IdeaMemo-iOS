import SwiftUI

/// Notes whose `createTime` falls within `[start, end]` (mirrors Android `DateRangePage`).
struct DateRangeView: View {
    @Environment(NoteStore.self) private var store
    let start: Int64
    let end: Int64

    private var notes: [Note] {
        store.notes(from: start, to: end)
    }

    private var title: String {
        "\(DateText.compactDay(start))-\(DateText.compactDay(end))"
    }

    var body: some View {
        Group {
            if notes.isEmpty {
                EmptyStateView(icon: "calendar", title: "暂无笔记", message: "没有符合条件的笔记")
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
    }
}

/// Sheet for choosing the start / end dates of a date range filter (mirrors Android
/// `ModernDateRangePicker`). Confirms with millisecond bounds covering whole days.
struct DateRangePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onConfirm: (Int64, Int64) -> Void

    @State private var startDate: Date
    @State private var endDate: Date

    init(onConfirm: @escaping (Int64, Int64) -> Void) {
        self.onConfirm = onConfirm
        let today = Calendar.current.startOfDay(for: Date())
        _startDate = State(initialValue: today)
        _endDate = State(initialValue: today)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 0) {
                    HStack {
                        Text("开始日期")
                            .font(.subheadline)
                        Spacer()
                        DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                            .labelsHidden()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    Divider()
                        .padding(.leading, 14)

                    HStack {
                        Text("结束日期")
                            .font(.subheadline)
                        Spacer()
                        DatePicker("结束日期", selection: $endDate, in: startDate..., displayedComponents: .date)
                            .labelsHidden()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                Text("将显示创建时间在所选日期区间内的笔记（含起止当天）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    confirm()
                } label: {
                    Text("确定")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("时间区间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .onChange(of: startDate) { _, newValue in
                if endDate < newValue {
                    endDate = newValue
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private func confirm() {
        let calendar = Calendar.current
        let startOfStart = calendar.startOfDay(for: startDate)
        let startOfEnd = calendar.startOfDay(for: endDate)
        let startMillis = Int64((startOfStart.timeIntervalSince1970 * 1000).rounded())
        let nextDay = calendar.date(byAdding: .day, value: 1, to: startOfEnd)
            ?? startOfEnd.addingTimeInterval(86_400)
        let endMillis = Int64((nextDay.timeIntervalSince1970 * 1000).rounded()) - 1
        onConfirm(startMillis, endMillis)
        dismiss()
    }
}
