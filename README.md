# IdeaMemo for iOS（非官方 SwiftUI 移植版）

把 Android 开源笔记应用 [IdeaMemo](https://github.com/sinoserendipity/IdeaMemo)（Kotlin + Jetpack Compose）的核心功能，用 **SwiftUI + Observation** 原生重写为 iOS 17+ 应用。

> 为什么是重写而不是「打包」：原项目是纯 Android 工程（AGP + Room KSP + Hilt + Compose Android），没有任何 iOS target，APK 无法转换成 IPA。本工程按原项目的数据模型与业务规则逐模块移植，**零第三方依赖**（Markdown 渲染用系统 `AttributedString`，图片用 `PhotosUI`，持久化用 JSON 文件），因此在没有 Mac 的环境下也能靠 GitHub Actions 云端编译出 IPA。

## 已移植功能

| 模块 | 状态 | 说明 |
|---|---|---|
| 笔记 CRUD | ✅ | 卡片列表、置顶、标题（可选）、Markdown 正文、图片附件 |
| #标签系统 | ✅ | 正则与原版一致；多级标签 `#A/B/C` 自动展开为 `#A`、`#A/B`、`#A/B/C`；标签置顶 / 重命名 / 删除 |
| Markdown 渲染 | ✅ | 标题、段落、无序/有序列表、待办清单（`- [ ]` / `- [x]`，完成项带勾选与删除线）、引用、代码块、分割线、行内样式（粗体/斜体/删除线/链接/行内代码） |
| 搜索 | ✅ | 标题 + 正文 + 标签全文检索，搜索历史（最近 12 条，本地持久化）；结果卡片内关键词橙色高亮（不区分大小写） |
| 回收站 | ✅ | 批量移入、恢复、彻底删除、一键清空（同时清理图片文件） |
| 评论 | ✅ | 详情页发表 / 长按删除评论 |
| 随机漫步 | ✅ | 首页右上角骰子按钮随机打开一条旧笔记 |
| 主题 / 字号 | ✅ | 跟随系统 / 浅色 / 深色；85% / 100% / 115% / 130% |
| 统计分析 | ✅ | 底部第四个 Tab「统计」（在日历与设置之间）：诗意头部（已记录 N 天的时光 / 始于日期 / 寄语）、总览（笔记、字数、标签、图片 + 评论/置顶/回收站）、年度热力图、最近 7 天活跃度柱状图、本月小结（活跃天数、本月记录、写下字数、单日最多记录、笔记长度最值、最活跃的一天）、年度分析（活跃天数、累计记录、单日最多记录、笔记长度最值、最高产月份、记录最多的一天、熬夜修仙记录 + 作息偏好 晨曦派/午后党/深夜党）、所有标签 Top 5 占比条 |
| 导入导出 | ✅ | JSON 备份导出/导入；Markdown 导出；导入 Markdown / TXT 自动按时间分段；**一次可选择多个文件**批量导入，全部完成后汇总提示（「已导入 N 条笔记，M 个文件导入失败：…」） |
| 完整备份（HTML-ZIP） | ✅ | 导出 `IdeaMemo-html-yyyy-MM-dd.zip`：`IdeaMemo.html`（带年月/标签筛选的网页）+ `file/yyyy-MM-dd/<id>/<图片、录音>`，格式与原版完全一致；可从 ZIP 或单个 HTML 导入，图片/录音一并还原 |
| 导出 TXT | ✅ | 导出 `IdeaMemo-txt-yyyy-MM-dd.zip`：每篇笔记一个 `.txt`（首行 `yyyy/MM/dd HH:mm`，可选 `Title:` 行）+ 图片目录，与原版目录结构一致；导入 ZIP 时也能识别其中的 TXT |
| WebDAV 同步 | ✅ | 测试连接 / 备份到 WebDAV / 从远端备份列表恢复 / 删除远端备份；默认坚果云地址，远程目录默认 `IdeaMemo` |
| 默认标签 | ✅ | 设置里可指定默认标签（支持多级如 `inbox/work`）；新建笔记正文未写任何 `#标签` 时自动加在开头，已有标签则不干预 |
| 自动识别链接 | ✅ | 默认开启，可关闭；正文中的网址、邮箱、电话号码自动变成可点击链接 |
| 生物识别锁 | ✅ | 面容 ID / 触控 ID 应用锁：启动及从后台返回时验证，开启/关闭开关也需验证 |
| 分享为图片 | ✅ | 详情页菜单「分享为图片」，把标题、Markdown 正文、前 3 张图片、标签渲染成橙色卡片长图，经系统分享面板发送或保存 |
| 详情页体验 | ✅ | 图片横向轮播（`1 / N` 角标）、点击全屏查看器（左右翻页、日期、保存到相册）、正文可长按选中复制、正文内 `#标签` 与标签 chip 可点击跳转对应笔记列表 |
| 卡片与长按菜单 | ✅ | 超过 200 字显示「全文 / 收起」；标签 chip 可点；显示「更新于 …」；长按卡片弹出菜单：批注、复制、分享为图片、导出单篇 Markdown、移入回收站 |
| 编辑页增强 | ✅ | 已有标签横向快捷插入（去重、最多 20 个）、实时字数统计、拍照添加图片（首次使用会请求相机权限） |
| 编辑工具栏 | ✅ | 新建 / 编辑笔记页底部常驻 Markdown 格式工具栏（基于 `UITextView`，支持光标与选区操作）：撤销 / 重做、加粗、斜体、删除线、H1 / H2 标题、无序列表、有序列表、待办清单、引用、行内代码、代码块、分割线、链接、`#` 标签、相册多选图片、拍照、录音、收起键盘；选中文字后点击可包裹 / 再次点击取消，空选区插入占位文字并自动选中；列表 / 标题 / 引用按行整行切换、有序列表自动编号；工具栏随键盘自动上移，录音时切换为录音条 |
| 日历 Tab | ✅ | 底部第三个 Tab「日历」：月历卡片（上/下月切换、今天按钮、选中/今天样式、有笔记的日期显示圆点、当天有图时显示首图缩略图）、选中日期标题与条数、当日笔记卡片（时间、标题、摘要、图片缩略图点击全屏查看）、长按菜单（复制 / 分享为图片 / 移入回收站）、点击进入详情 |
| 年度热力图 | ✅ | 统计 Tab 顶部：GitHub 风格近 12 个月热力图（等级阈值与原版一致：1-2 / 3-4 / 5-7 / 8+ 条），横向滑动自动定位到最近日期，点格子显示该日日期与条数，底部「少 … 多」图例 |
| 相册浏览 | ✅ | 设置 → 工具 → 相册浏览：全部笔记图片按 `yyyy-MM` 倒序分组，双列瀑布流（按图片比例自适应高度），点击进入全屏查看器（左右翻页、每张图各自的时间、保存到相册） |
| 排序菜单 | ✅ | 首页右上角排序菜单：更新时间倒序/正序、创建时间倒序/正序（置顶笔记始终在前，顺序持久化）；设置 → 记录 → 标签排序方式：最近使用 / 拼音排序，决定编辑页快捷标签顺序 |
| 应用图标 | ✅ | 1024×1024 不透明 PNG（`tools/make_icon.py` 可重新生成） |
| 语音笔记 | ✅ | 编辑页底部「录音」按钮：首次使用请求麦克风权限，底部弹出录音条（闪烁红点、等宽计时、动态波形、取消 / 完成），时长不足 600ms 自动丢弃；录音以 AAC `.m4a` 保存为音频附件（详情页、首页卡片、日历当日卡片、编辑页均可直接播放/暂停，显示 `mm:ss / mm:ss` 进度，编辑页可删除）。全局单播放器，同一时间只播一段，离开页面自动停止 |
| 多语言 | ✅ | 设置 → 外观 → 语言：跟随系统 / 简体中文 / English，切换即时生效无需重启；界面文案、日历与统计日期格式、提示弹窗、错误信息均随语言切换（English 翻译表在 `IdeaMemo/en.lproj/Localizable.strings`） |
| AI 摘要（DeepSeek） | ✅ | 设置 → 工具 → AI 摘要：DeepSeek API Key 保存在系统钥匙串（可保存 / 替换 / 移除 / 测试连通，不写入任何备份）；时间范围 最近 7 天 / 最近一个月 / 最近三个月 / 最近半年；「生成总结」输出「内容总结 + 思考与洞察」两段 Markdown；「自己输入内容」可对所选范围笔记自由提问；会话内按笔记内容 SHA-256 缓存避免重复扣费 |
| 首页速记输入框 | ✅ | 首页底部常驻输入框（`✍️任何想法…`，多行自适应），不用进编辑页即可记录：输入 `#` 实时弹出标签建议（按「最近使用 / 拼音排序」设置排序，点击替换为 `#标签 `）；支持相册多选图片（最多 3 张）、拍照、录音（录音时输入区切换为录音条）；已选图片缩略图 / 音频播放条可预览与删除；发送后自动附加默认标签、保存为新笔记并清空，多选模式下隐藏 |
| 标签页分组层级 | ✅ | 标签 Tab 顶部「标签 / 分类」统计卡（标签总数、一级分类数）；「年份」卡列出所有有笔记的年份；标签按一级标签分组为卡片（左侧蓝色竖条 + 父标签名，子标签以可换行胶囊展示：短名 + 数量，按数量降序）；长按胶囊菜单：置顶 / 取消置顶、调整层级、重命名、删除标签。重命名与调整层级弹窗按原版规则校验（空 →「标签名称不能为空」，非法 →「只能包含文字、字母、数字和 /」），调整层级实时预览 `#父/子`（非法红色），确认后一次性同步所有笔记中的该标签及子标签 |
| 年份详情与日期区间 | ✅ | 标签 Tab 点击年份进入年份详情：按创建时间倒序列出该年笔记，右上角筛选按钮弹出月份面板（全年 / 01–12，选中后标题变为 `yyyy/MM`）；首页工具栏日历按钮打开「时间区间」选择器（开始 / 结束日期，含起止当天），确认后进入按创建时间筛选的笔记列表，标题 `yyyyMMdd-yyyyMMdd` |
| 多选全选 | ✅ | 首页「选择」进入多选后，底部工具栏新增「全选 / 取消全选」，按当前筛选结果（标签筛选或搜索）一键选择；计数文案为「已选择 N 条」 |
| 首页列表 / 瀑布流切换 | ✅ | 首页标签栏右侧胶囊按钮一键切换「列表 / 瀑布」（选择持久化）：瀑布模式为双列瀑布流，只展示带图片的笔记，卡片显示封面图（按图片比例自适应）、标题、正文摘要、时间、置顶与图片数量标记；点击进入详情，长按可移入回收站；多选或搜索时自动回到列表 |
| 随机漫步卡片页 | ✅ | 首页右上角骰子按钮进入「随机漫步」：按当天日期做种子的每日洗牌（每天顺序一致，最多 50 条），一次只显示一张卡片（序号 `n / 总数`、标题、Markdown 正文且 `#标签` 可点、图片轮播、语音播放条、时间与「更新于」）；左右拖动超过阈值即飞出切换到下一条，否则回弹；卡片右上角可编辑或移入回收站；看完显示「今天的随机漫步看完了」 |
| 检查更新 | ✅ | 设置 → 关于 → 检查更新：请求 GitHub `releases/latest` 与当前版本号按数字段比较（`3.10.0 > 3.9.1`）；有新版本弹出更新说明并可「前往下载」打开 Release 页面；已是最新或仓库暂无 Release 时给出对应提示 |
| 欢迎页 | ✅ | 首次启动全屏展示欢迎页（欢迎使用 / 纯粹简洁 / 灵感卡片 / 隐私无忧 / 温馨提示 / 同意并继续），点「同意并继续」后记录状态不再出现；设置 → 关于 → 欢迎页可随时重新查看 |
| 更多信息页 | ✅ | 设置 → 关于 → 更多信息：应用图标、名称与版本，GitHub 仓库 / 原版 Android 项目 / GPL v3 协议链接，分享应用，界面框架与致谢，以及关于说明 |

### 暂未移植（见路线图）

- 系统分享接收（Share Extension）、局域网查看（原版内嵌 Ktor 服务端）
- 悬浮速记球（iOS 系统限制，无同类能力，可用 Widget / 快捷指令替代）
- JSON 备份暂不包含图片二进制，仅含笔记、评论、标签与附件文件名

## 目录结构

```
IdeaMemo-iOS/
├─ project.yml                     # XcodeGen 工程描述（.xcodeproj 由它生成，不入库）
├─ .github/workflows/build-unsigned-ipa.yml
└─ IdeaMemo/
   ├─ IdeaMemoApp.swift            # @main 入口，注入 NoteStore / AppSettings
  ├─ Models/
  │  ├─ Models.swift              # Note / NoteComment / Attachment / TagSummary / BackupFile
  │  ├─ TagParser.swift           # 标签解析、重命名、删除（对齐 Android TopicUtils）
  │  ├─ DayLevel.swift            # 单日活跃等级（日历圆点 / 热力图色块共用）
  │  ├─ Statistics.swift          # 统计分析聚合（总览 / 7 天 / 月度 / 年度 / 作息 / 标签分布）
  │  └─ AISummary.swift           # AI 摘要：时间范围、笔记源拼装、DeepSeek 提示词（中/英）
  ├─ Store/
  │  ├─ NoteStore.swift           # 唯一数据源：JSON 持久化、CRUD、备份、导入导出、按日统计
  │  └─ AppSettings.swift         # 主题 / 字号 / 语言 / 搜索历史 / 默认标签 / 自动链接 / 应用锁 / 排序 / 标签排序 / 首页视图模式 / 欢迎页状态
   ├─ Utilities/
   │  ├─ DateText.swift            # 时间格式化（含原版 Markdown 头的 yyyy/MM/dd HH:mm、今天/昨天、年份/月份/yyyyMMdd）
   │  ├─ L10n.swift                # 运行时本地化（L / Lf + 当前语言 bundle）
   │  ├─ MarkdownParser.swift      # 块级 Markdown 解析 + 行内渲染 + 自动识别链接
   │  ├─ SearchHighlight.swift     # 搜索关键词高亮（AttributedString 区间着色）
   │  ├─ ImportParser.swift        # Markdown / TXT 导入规则（对齐 Android BackUp）
   │  ├─ ZipArchive.swift          # 零依赖 ZIP 读写（stored/deflate、CRC32、Compression 框架）
   │  └─ HTMLBackup.swift          # HTML 备份生成/解析、TXT 导出格式（对齐 Android BackUp）
   ├─ Theme/Theme.swift            # 语义色板（自动适配深浅色）
   ├─ Services/
   │  ├─ WebDAVClient.swift        # WebDAV 客户端（Basic 认证 + PROPFIND/MKCOL/PUT/GET/DELETE）
   │  ├─ AudioRecorder.swift       # AVAudioRecorder 录音（AAC m4a、计时、最短时长校验）
   │  ├─ AudioPlayback.swift       # 全局单例播放器（AVAudioPlayer、进度、同一时间只播一段）
   │  ├─ DeepSeekService.swift     # DeepSeek Chat Completions 客户端（总结 / 提问 / 连通测试 / 内存缓存）
   │  ├─ DeepSeekKeychain.swift    # DeepSeek API Key 的钥匙串读写（仅本机、不进备份）
   │  ├─ BiometricAuth.swift       # LocalAuthentication 封装（面容 ID / 触控 ID）
   │  └─ UpdateChecker.swift       # 检查更新（GitHub Releases API、版本号数字段比较）
   ├─ Views/
  │  ├─ RootView.swift            # TabView：笔记 / 标签 / 日历 / 统计 / 设置 + 应用锁门禁 + 首次启动欢迎页 + locale 注入
  │  ├─ WelcomeView.swift         # 欢迎页（首次启动全屏 / 设置内重新查看）
  │  ├─ LockScreenView.swift      # 锁定界面
  │  ├─ Home/                     # HomeView（搜索、标签筛选、列表/瀑布切换、多选/全选、长按菜单、排序菜单、日期区间入口、搜索高亮）、NoteCardView、QuickInputBar（底部速记输入框）、HomeWaterfallView（双列瀑布流）、RandomWalkView（随机漫步卡片页）
  │  ├─ Editor/                   # NoteEditorView（编辑页）、MarkdownEditor（UITextView 封装 + 格式化/撤销控制器）、EditorToolbar（Markdown 格式工具栏）
  │  ├─ Detail/                   # NoteDetailView、MarkdownView、ImagePagerView（轮播/全屏查看/存图）、ShareCardView（分享为图片）
  │  ├─ Calendar/CalendarView.swift  # 日历 Tab（月历 + 当日笔记）
  │  ├─ Tags/                     # TagsView（统计/年份/分组卡片）、TagEditSheet（重命名 / 调整层级）、TagNotesView、YearDetailView（月份筛选）、DateRangeView（日期区间列表与选择器）
  │  ├─ Settings/                 # SettingsView、AboutView（更多信息）、WebDAVSyncView、TrashView、StatsView、HeatMapView（热力图）、GalleryView（相册瀑布流）、AISummaryView（AI 摘要）
  │  └─ Components/               # Components.swift、CameraPicker.swift（相机封装）、AudioPlayerCard.swift、RecordingBar.swift、FlowLayout.swift（自动换行布局）
   ├─ en.lproj/Localizable.strings  # 英文翻译表（键为简体中文源文案）
   └─ Assets.xcassets/             # AccentColor、AppIcon（1024×1024）
tools/make_icon.py                 # 用 Pillow 重新生成 AppIcon.png
```

### WebDAV 同步说明

- 入口：**设置 → 数据 → WebDAV 同步**。填写服务器地址（默认 `https://dav.jianguoyun.com/dav/`）、账号、应用密码、远程目录（默认 `IdeaMemo`）。
- 备份：把当前全部笔记（含回收站、评论、标签置顶）编码为 `IdeaMemo-yyyyMMdd-HHmmss.json` 上传到 `<服务器>/<远程目录>/`，目录不存在会自动 `MKCOL` 创建。
- 恢复：`PROPFIND Depth:1` 列出远端 `.json` 备份（按名称倒序），点选后下载并**合并**导入本机（不覆盖已有笔记），左滑可删除远端备份。
- 仅支持 Basic 认证（坚果云、Nextcloud/ownCloud 应用密码、群晖等均可）；两台 iOS 设备之间可通过同一个 WebDAV 目录互相备份/恢复。Android 版的 WebDAV 备份是 HTML-ZIP 格式，iOS 版暂不解析该格式，跨平台迁移请用 Markdown 导出/导入。
- WebDAV 密码按原版做法保存在本机 `UserDefaults`，未写入系统钥匙串。

### 备份与导出格式说明

- **完整备份（HTML-ZIP）**：设置 → 数据 → 导出完整备份。ZIP 内 `IdeaMemo.html` 每个 `.memo` 含 `data-date`（yyyy-MM）、`data-tags`（`#标签`）、`.time`、`.title`、`.content`（每行一个 `<p>`）、`.files`（`img` / `audio`），附件位于 `file/yyyy-MM-dd/<noteId>/<文件名>`。网页自带年月/标签筛选。导入时同时支持该 ZIP 和单独的 HTML 文件；Android 版导出的同名 ZIP 也可直接导入。
- **TXT（ZIP）**：每篇笔记一个 `IdeaMemo/<标题或摘要>_<createTime>.txt`（首行 `yyyy/MM/dd HH:mm`，可选 `Title:` 行，后接正文），图片/录音在 `IdeaMemo/file/...`。导入 ZIP 时会识别其中的 `.txt` / `.md` 文件。
- **JSON 备份**：仅 iOS 端之间快速备份（不含图片二进制）；需要连图片一起迁移请用 HTML-ZIP。
- **Markdown 导出**：单个 `.md` 文件，与 Android 版导出格式一致。

数据目录（App 沙盒内）：

```
Application Support/IdeaMemo/
├─ store.json          # 全部笔记、评论、置顶标签
└─ attachments/        # 图片与录音附件（图片 .jpg，录音 .m4a）
```

## 语音笔记说明

- 入口：**新建 / 编辑笔记 → 底部「录音」**。首次点击会弹出系统麦克风授权；未授权时提示到「设置 → IdeaMemo」开启。
- 录音中底部出现录音条：闪烁红点、`mm:ss` 计时、22 根动态波形条，左侧 ✕ 取消并丢弃，右侧 ✓ 完成并保存为音频附件。
- 时长不足 600ms 视为误触，自动丢弃并提示；录音文件为 AAC（44.1kHz、单声道、128kbps）`.m4a`。
- 播放：首页卡片、详情页、日历当日卡片、编辑页都会把音频附件显示为播放条，点击圆形按钮播放/暂停，显示 `mm:ss / mm:ss` 进度。同一时间只播放一段，离开编辑页/详情页自动停止。
- 录音会随 JSON 备份、HTML-ZIP 完整备份、TXT 压缩包一起导出/导入（原版导出的 HTML-ZIP 里的 `audio` 也能导入）。

## 多语言说明

- 入口：**设置 → 外观 → 语言**：跟随系统 / 简体中文 / English，切换后界面立即刷新，无需重启。
- 源码以简体中文为源文案：`Text("…")` 等 SwiftUI 字面量由系统按 `RootView` 注入的 `.locale` 查 `en.lproj/Localizable.strings`；动态拼接与弹窗文案用 `L(_:)` / `Lf(_:_:)` 按当前语言查表。
- 日历、热力图、统计里的日期格式也分中英文两套（如 `12月19日 周六` / `Dec 19 · Sat`）。
- 目前未做繁体中文；用户笔记内容、欢迎示例笔记保持原文不翻译。

## AI 摘要说明

- 入口：**设置 → 工具 → AI 摘要**。首次使用需在页面底部的「DeepSeek API Key」卡片粘贴 Key（`sk-…`），点「保存」后写入系统钥匙串；已保存时可「更新」或「移除」，也可点绿色「测试连通」用一次极小请求验证 Key（输入框里有未保存的新 Key 时优先测试它）。
- 生成总结：选时间范围（最近 7 天 / 最近一个月 / 最近三个月 / 最近半年）→ 点「生成总结」。只取该范围内未删除、正文非空的笔记（按创建时间倒序，最多 120 条，每条截断 800 字），拼成 `【yyyy/MM/dd】标题 + 正文` 发给 DeepSeek（模型 `deepseek-v4-flash`，`thinking: disabled`，`max_tokens: 1200`），输出「内容总结 / 思考与洞察」两段 Markdown，在结果卡片里用应用内 Markdown 渲染器展示。
- 自己输入内容：在「自己输入内容」里写问题（如“这周我最常焦虑的是什么？”），点「发送给 AI」，模型只依据所选范围的笔记回答；结果标题为「AI 回答（参考 N 条笔记）」。
- 隐私：Key 只存在本机钥匙串（`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`），不写入 `UserDefaults`、不参与 JSON / HTML-ZIP / TXT 任何导出备份；只有点「生成总结」或「发送给 AI」时才会把所选范围的笔记发送给 DeepSeek；同一份笔记内容在一次会话内会按 SHA-256 缓存总结结果，避免重复点击重复扣费（提问不缓存）。
- 错误提示与原版一致：Key 无效、余额不足、请求过频、服务不可用等都会在结果卡片里显示对应中文/英文说明；接口返回的原始错误信息不会直接暴露。
- 界面语言为 English 时，提示词也会切换为英文，并要求模型用英文输出。

## 构建：Windows 写代码 → 云端出 IPA → 本地自签

### 1. 推到 GitHub 触发云编译

1. 把 `IdeaMemo-iOS` 目录作为一个仓库推到 GitHub（`.github/workflows` 必须在仓库根目录）。
2. 仓库页 **Actions → Build unsigned IPA → Run workflow**（推送到 `master`/`main` 且改动 `IdeaMemo/**`、`project.yml` 时也会自动触发）。
3. 流程：`brew install xcodegen` → `xcodegen generate` → `xcodebuild`（`CODE_SIGNING_ALLOWED=NO`，Release / iphoneos）→ 打包 `Payload/IdeaMemo.app` 为 `IdeaMemo-unsigned.ipa` → 上传 artifact。
4. 在 Actions 运行记录底部下载 **IdeaMemo-unsigned-ipa** 工件，解压得到未签名 IPA。

> 默认 runner 是 `macos-15`（Xcode 16.x）。若该镜像下线，把 workflow 里 `runs-on` 改成 `macos-latest` 即可。

### 2. 自签安装（Windows 即可）

- **Sideloadly**：拖入 `IdeaMemo-unsigned.ipa`，填 Apple ID，按提示签名并安装到连接的 iPhone（需在 iPhone 上信任开发者证书）。
- **AltStore / SideStore**：把 IPA 放进其指定目录后从设备端安装。
- 免费 Apple ID 签名有效期 7 天，到期用同一份 IPA 重签即可；付费开发者账号 1 年。
- Bundle ID 默认是 `com.ldlywt.note`，如果与已有 App 冲突，在 Sideloadly 里改一个唯一 ID 或在 `project.yml` 改 `PRODUCT_BUNDLE_IDENTIFIER`。
- 首次打开若提示「未受信任的开发者」，到 **设置 → 通用 → VPN 与设备管理** 信任证书。

### 3. 本地编译（可选，需要 macOS + Xcode 15+）

```bash
brew install xcodegen
cd IdeaMemo-iOS
xcodegen generate
open IdeaMemo.xcodeproj        # 选真机/模拟器运行
```

## 从 Android 版迁移数据

1. Android IdeaMemo：**设置 → 导出 Markdown**（得到 `.md` 文件，格式为 `### yyyy/MM/dd HH:mm` + 可选 `<!-- title: ... -->`）。
2. iOS IdeaMemo：**设置 → 导入（备份 / Markdown / TXT）**，选择该文件。多篇笔记会按时间头自动分段，标签从正文 `#xxx` 重新解析，标题写入 `title` 字段。
3. TXT 导出同理（首行时间 + `Title:` 行）。JSON 备份仅用于 iOS 端之间的完整备份/恢复。

## 与原版的差异与注意点

- 数据模型字段一一对应：`id`、`title`、`content`、`tags`、`createTime`/`updateTime`（epoch 毫秒）、`isPinned`、`isDeleted`、`attachments`、`comments`；标签保留 `#` 前缀。
- 原版用 Room 存 SQLite；iOS 版用 JSON 文件 + 内存缓存（笔记量级下性能足够），后续可平滑替换为 SwiftData。
- 原版 `isCollected` 字段在本工程中命名为 `isPinned`（笔记置顶 / 标签置顶）。
- 原版悬浮球、动态取色、系统级权限（WorkManager、悬浮窗）在 iOS 上不存在，未做对应实现。
- 原仓库为 **GPL v3**，本移植版属于衍生作品，分发时请同样遵循 GPL v3。

## 路线图

1. Share Extension 接收系统分享、局域网查看
2. SwiftData 替换 JSON 存储
3. 繁体中文
4. 统计增强（自定义时间范围等）
5. 系统集成：小组件 / 快捷指令（App Intents）
6. iCloud 自动备份、大列表性能优化
