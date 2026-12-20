import SwiftUI

/// "统计分析" page: poetic header, overview, yearly heatmap, last-7-days chart, monthly
/// summary, yearly analysis with habit preference, and top-tag distribution.
/// Mirrors Android `StatisticsPage.kt`.
struct StatsView: View {
    @Environment(NoteStore.self) private var store

    private var stats: StatisticsSnapshot {
        StatisticsSnapshot(notes: store.activeNotes)
    }

    var body: some View {
        let snapshot = stats
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    poeticHeader(snapshot)
                    overviewSection(snapshot)
                    HeatMapView()
                    weeklySection(snapshot)
                    monthlySection(snapshot)
                    yearlySection(snapshot)
                    tagSection(snapshot)
                }
                .padding(16)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("统计分析")
        }
    }

    // MARK: - Shared pieces

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(L(label))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Poetic header

    private func poeticHeader(_ s: StatisticsSnapshot) -> some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                (Text("已记录 ").font(.headline)
                    + Text("\(s.daysPassed)").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.accent)
                    + Text(" 天的时光").font(.headline))
                Text("始于 \(s.firstNoteDateText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Divider()
                    .padding(.vertical, 4)
                Text("时光飞逝。每一条记录都是成长的印记，藏着当时的欢笑与沉思。\n\n愿笔耕不辍，在岁月的长河里，用文字捕捉每一寸微光，不负时光，记录美好。")
                    .font(.subheadline)
                    .italic()
                    .foregroundStyle(.secondary)
                    .lineSpacing(4)
            }
        }
    }

    // MARK: - Overview

    private func overviewSection(_ s: StatisticsSnapshot) -> some View {
        card {
            VStack(spacing: 16) {
                HStack(spacing: 0) {
                    overviewItem(title: "笔记", value: "\(s.totalNotes)")
                    overviewItem(title: "字数", value: "\(s.totalChars)")
                }
                HStack(spacing: 0) {
                    overviewItem(title: "标签", value: "\(s.totalTags)")
                    overviewItem(title: "图片", value: "\(s.totalAttachments)")
                }
                Text("评论 \(s.commentCount) · 置顶 \(s.pinnedCount) · 回收站 \(store.trashedNotes.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func overviewItem(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.accent)
            Text(L(title))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Weekly activity

    private func weeklySection(_ s: StatisticsSnapshot) -> some View {
        let items = s.weeklyActivity
        let maxCount = max(items.map(\.count).max() ?? 0, 1)
        return card {
            VStack(alignment: .leading, spacing: 16) {
                Text("最近 7 天活跃度")
                    .font(.subheadline.weight(.bold))
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(items) { item in
                        weeklyBar(item, maxCount: maxCount)
                    }
                }
                .frame(height: 140)
            }
        }
    }

    private func weeklyBar(_ item: StatisticsSnapshot.DayActivity, maxCount: Int) -> some View {
        let ratio = max(CGFloat(item.count) / CGFloat(maxCount), 0.05)
        let barHeight = max(ratio * 100, 5)
        return VStack(spacing: 4) {
            if item.count > 0 {
                Text("\(item.count)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            UnevenRoundedRectangle(
                topLeadingRadius: 4,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 4
            )
            .fill(item.count > 0 ? Theme.accent : Theme.accent.opacity(0.1))
            .frame(width: 24, height: barHeight)
            Text(item.label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Monthly summary

    private func monthlySection(_ s: StatisticsSnapshot) -> some View {
        let m = s.monthly
        return card {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(m.month)月 月度小结")
                    .font(.system(size: 16, weight: .bold))
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("活跃天数")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(m.activeDays) 天")
                            .font(.subheadline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .center, spacing: 4) {
                        Text("本月记录")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(m.totalNotes) 条笔记")
                            .font(.subheadline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, alignment: .center)

                    VStack(alignment: .trailing, spacing: 4) {
                        Text("写下字数")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(m.charCount) 字")
                            .font(.subheadline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                VStack(spacing: 0) {
                    detailRow("单日最多记录", Lf("%lld 条笔记 / %lld 字", m.maxDayNotes, m.maxDayChars))
                    detailRow("笔记长度最值", Lf("最长 %lld 字 / 最短 %lld 字", m.maxNoteChars, m.minNoteChars))
                    detailRow("最活跃的一天", m.busiestDay)
                }
            }
        }
    }

    // MARK: - Yearly analysis

    private func yearlySection(_ s: StatisticsSnapshot) -> some View {
        let y = s.yearly
        let monthText = y.busiestMonth > 0 ? Lf("%lld月", y.busiestMonth) : "N/A"
        return card {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(y.year) 年度分析")
                    .font(.system(size: 18, weight: .bold))
                VStack(spacing: 0) {
                    detailRow("活跃天数", Lf("%lld 天", y.activeDays))
                    detailRow("累计记录", Lf("%lld 条笔记", y.totalNotes))
                    detailRow("单日最多记录", Lf("%lld 条笔记 / %lld 字", y.maxDayNotes, y.maxDayChars))
                    detailRow("笔记长度最值", Lf("最长 %lld 字 / 最短 %lld 字", y.maxNoteChars, y.minNoteChars))
                    detailRow("最高产月份", monthText)
                    detailRow("记录最多的一天", y.busiestDay)
                    detailRow("熬夜修仙记录", y.latestNoteTime)
                }
                Divider()
                Text("作息偏好")
                    .font(.system(size: 14, weight: .bold))
                HStack(alignment: .top, spacing: 0) {
                    habitItem(label: "晨曦派", count: y.morningNotes)
                    habitItem(label: "午后党", count: y.afternoonNotes)
                    habitItem(label: "深夜党", count: y.nightNotes)
                }
            }
        }
    }

    private func habitItem(label: String, count: Int) -> some View {
        VStack(spacing: 4) {
            Text(L(label))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.subheadline.weight(.bold))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Tag distribution

    private func tagSection(_ s: StatisticsSnapshot) -> some View {
        let tags = s.topTags
        let maxCount = tags.map(\.count).max() ?? 0
        return card {
            VStack(alignment: .leading, spacing: 12) {
                Text("所有标签")
                    .font(.subheadline.weight(.bold))
                if tags.isEmpty {
                    Text("还没有标签")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(tags) { item in
                        tagBar(item, maxCount: maxCount)
                    }
                }
            }
        }
    }

    private func tagBar(_ item: StatisticsSnapshot.TagCount, maxCount: Int) -> some View {
        let ratio: CGFloat = maxCount > 0 ? CGFloat(item.count) / CGFloat(maxCount) : 0
        return HStack(spacing: 8) {
            Text(TagParser.display(item.tag))
                .font(.system(size: 14))
                .lineLimit(1)
                .frame(width: 88, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Theme.accent.opacity(0.1))
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Theme.accent)
                        .frame(width: geo.size.width * ratio)
                }
            }
            .frame(height: 8)
            Text("\(item.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}
