import SwiftUI
import UIKit

/// "更多信息" page: app identity, repository / license links, share entry and credits
/// (mirrors the Android `MoreInfoPage` + `AboutComposeScreen`).
struct AboutView: View {
    private let repoURL = URL(string: "https://github.com/sinoserendipity/IdeaMemo-iOS")!
    private let androidURL = URL(string: "https://github.com/sinoserendipity/IdeaMemo")!
    private let licenseURL = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!

    private var iconImage: UIImage? {
        if let icon = UIImage(named: "AppIcon") {
            return icon
        }
        if let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
           let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
           let files = primary["CFBundleIconFiles"] as? [String],
           let name = files.last {
            return UIImage(named: name)
        }
        return nil
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    Group {
                        if let icon = iconImage {
                            Image(uiImage: icon)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ZStack {
                                Theme.accent
                                Image(systemName: "lightbulb.fill")
                                    .font(.system(size: 36))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .frame(width: 88, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Text("IdeaMemo")
                        .font(.title3.weight(.semibold))
                    Text(Lf("版本 %@（iOS 移植版）", UpdateChecker.currentVersion))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }

            Section("链接") {
                Link(destination: repoURL) {
                    Label("GitHub 仓库（iOS 版）", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Link(destination: androidURL) {
                    Label("原版 Android 项目", systemImage: "link")
                }
                Link(destination: licenseURL) {
                    Label("开源协议 GPL v3", systemImage: "doc.text")
                }
            }

            Section("分享") {
                ShareLink(item: repoURL) {
                    Label("分享应用", systemImage: "square.and.arrow.up")
                }
            }

            Section("致谢") {
                LabeledContent("界面框架") { Text("SwiftUI") }
                LabeledContent("图标") { Text("SF Symbols · 自绘") }
                LabeledContent("参考项目") { Text("IdeaMemo (Android)") }
                LabeledContent("AI 摘要") { Text("DeepSeek") }
            }

            Section {
                Text("IdeaMemo 是一款纯粹简洁的灵感笔记应用：没有账号、没有服务器，笔记、图片与录音全部保存在本机。代码以 GPL v3 开源，欢迎查阅与反馈。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("关于")
            }
        }
        .navigationTitle("更多信息")
        .navigationBarTitleDisplayMode(.inline)
    }
}
