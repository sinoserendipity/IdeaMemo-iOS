import SwiftUI

/// First-launch welcome page (mirrors the Android `WelcomePage`) and also reachable from
/// 设置 → 关于 → 欢迎页 for a second look.
struct WelcomeView: View {
    /// When non-nil the bottom "同意并继续" button is shown and calls this closure.
    var onContinue: (() -> Void)? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Spacer().frame(height: 44)

                Text("欢迎使用")
                    .font(.system(size: 42, weight: .black))
                    .foregroundStyle(.primary)
                Text("IdeaMemo")
                    .font(.system(size: 18, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 8)

                Spacer().frame(height: 40)

                featureRow(
                    icon: "sparkles",
                    title: "纯粹简洁",
                    desc: "0 广告，0 冗余，甚至连权限都不用开。"
                )
                Spacer().frame(height: 26)
                featureRow(
                    icon: "rectangle.stack",
                    title: "灵感卡片",
                    desc: "随手记下碎碎念，支持 #标签 分类，可以导出在电脑上用网页的形式打开。"
                )
                Spacer().frame(height: 26)
                featureRow(
                    icon: "lock.shield",
                    title: "隐私无忧",
                    desc: "代码开源，没有服务器，数据存本地，支持 WebDAV 同步。"
                )

                Spacer().frame(height: 36)

                reminderCard

                Spacer().frame(height: 28)

                Text("继续即表示你已了解：本应用以 GPL v3 开源，所有笔记、图片与录音仅保存在本机，不会上传到任何服务器。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)

                if let action = onContinue {
                    Button {
                        action()
                    } label: {
                        Text("同意并继续")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Theme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 28)
                }

                Spacer().frame(height: 44)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("欢迎页")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Subviews

    private func featureRow(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(title))
                    .font(.system(size: 17, weight: .bold))
                Text(LocalizedStringKey(desc))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var reminderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.accent)
                Text("温馨提示")
                    .font(.subheadline.weight(.bold))
            }
            Text("以 # 加空格区分标签。\n\n例如：\n\n#Life Less is more.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
