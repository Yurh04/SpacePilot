# 当前工作与交接

## 0.2.0 界面重构（2026-12-26）

- 从远端 `codex/global-interactive-hover` 的 `b267ddc` 同步至新工作分支，先完成 `5ccfb1b` 的 0.1.4 修复，再迭代 0.2.0（5）。
- 概览与储存空间共用容量条，单列应用本体并链接至应用程序。当分类合计高于已用容量时提示可能重叠，图例仍展示原始数值。概览采用自然高度的排行、趋势和清理历史，清理建议集中为一个入口。
- 清理中心展示应用和可展开的依据。运行中应用的缓存按原始身份分组，分别报告受阻与可继续项的数量和占用。应用详情区分物理占用和 Finder 大小，重置和卸载收纳到更多操作。
- 储存空间保持单个原生选择器，窄窗将操作位移到标题同行。七天摘要和筛选投影在主线程外生成，过期任务不再回写。开发与 AI 先列诊断和占用，桌面应用内置 Codex 且没有独立 CLI 时也纳入产品族的 .codex 元数据，按根目录去重，不增加清理权限。
- 实机预览确认从排行进入 Docker 详情以及清理建议中的应用图标和名称。实机只到检查阶段，未清理、重置或卸载。AppKit 同窗回归在 1200 和 806 pt 各循环切换 20 轮，窄窗包含警告。尚未覆盖全套物理鼠标、键盘与 VoiceOver 朗读组合。
- 48 项定向测试通过。全量 `swift test --parallel` 开启只读本机 AI 盘点，禁用联网版本探测，705 项通过。
- `./script/test_release.sh` 完成 Release 构建、启动、资源、签名结构和 ZIP 验证。Gatekeeper 拒绝临时签名，外部分发仍需 Developer ID 签名及公证。已重新启动 Apple Development 签名的 Debug 预览，并确认运行路径、版本和构建 UUID。最后一次启动时设备锁屏，未复核最后的图例和 AI 布局截图。

## 0.1.4 稳定性（2026-12-26）

- 定向测试 26 项通过。全量发布检查执行 709 项（本机 AI 清单测试按开关跳过），Release 启动、资源、签名结构与 ZIP 通过，正式外部分发仍需 Developer ID 和公证。

- 基于 b267ddc。储存分类改用固定宽度，单个原生分段控件在同窗切换模式。实机通过辅助功能双向切换最大项目与最近变化，原进程保持运行。
- 过滤后只提交可见选择。Chrome 实机回归显示 1 项 89.7 MB、筛选外 32 项，检查仅提示 Chrome，取消后未清理。
- 清理历史保留旧字段以兼容已有记录，新记录另存内置磁盘前后净变化，可能受其他进程影响。


## 清理中心底部操作栏可见性（2026-11-20）

- 修复“安全清理建议”项目较多且全局错误提示条出现时，列表按内容撑高并把右下角“检查所选项目”按钮推到窗口底部之外的问题。
- 清理中心现在明确约束分区内容占用剩余高度；推荐列表可压缩并在内部滚动，底部操作栏保持固定高度，不会被扫描/错误状态条遮挡。
- 新增架构回归覆盖剩余高度约束、列表布局优先级和操作栏不可压缩规则；定向架构测试 4 项、AppKit 窄窗口布局测试 8 项通过。
- 完整 `swift test` 执行 707 项（1 项跳过、0 项失败）；`./script/test_release.sh` 的全量测试、Release 构建、临时应用启动、资源、签名结构和 ZIP 生成通过。真实 Debug 应用在 27 个安全清理候选的列表下抽查，右下角“检查所选项目”完整可见并可打开确认页；验证期间未执行清理。

## 统一清理中心（2026-11-09）

- 主侧栏将原“应用缓存”改为“清理中心”，并移除独立“开发工具”入口。清理中心使用稳定的“推荐清理 / 应用缓存 / 开发工具”分区，集中承载所有选择、检查和清理动作。
- “推荐清理”展示快照中全部 `.safe` 项并默认选中；涉及应用缓存时继续执行运行中应用检查。应用缓存仍使用专用精确路径策略，开发缓存仍默认不选中并使用专用双重路径复核，扫描器和安全边界没有因界面合并而放宽。
- 开发工具分区完整保留固定缓存、模拟器设备和模拟器运行时。模拟器仍只读并引导在 Xcode 中管理，不进入清理计划，也不调用永久删除接口。
- 概览页不再重复展示若干清理文件和直接维护选择状态，只显示安全清理总量与进入清理中心的按钮；从概览进入时定位到“推荐清理”。
- 顶部工具栏刷新会根据当前分区选择 `.full`、`.applicationCaches` 或 `.developerTools` 范围，避免为了刷新单个缓存分区而递归扫描整个用户目录。
- 定向架构、投影、本地化与 AppKit 布局回归已通过 109 项测试；完整 `swift test` 执行 706 项（1 项跳过、0 项失败）。`./script/test_release.sh` 的全量测试、Release 构建、临时应用启动、资源、签名结构和 ZIP 生成通过；Gatekeeper 仍按预期拒绝 ad-hoc 开发签名。
- Debug 应用已真实启动抽查：侧栏只保留一个“清理中心”入口，安全清理建议、应用缓存、开发工具三个分区可切换；开发工具分区显示 6 个缓存/组件、1 台模拟器设备和 2 个模拟器运行时。1180×760 与 806×760 窗口均无横向裁切，验证期间未执行清理。

## 顶层开发工具入口与模拟器清单（2026-11-07）

- 当时“开发工具”从“开发与 AI”的能力列表提升为主侧栏一级入口；2026-11-09 已进一步并入统一“清理中心”，原独立入口不再保留。
- 开发工具扫描新增独立 `.developerTools` 范围，只刷新固定工具缓存与模拟器清单，并保留应用、AI、Plugin、Skill 等既有快照；不会因进入页面而递归扫描用户目录。
- CoreSimulator 不再只显示为一个粗粒度目录。扫描器通过有界、固定参数的 `/usr/bin/xcrun simctl` JSON 接口分别列出模拟器设备和运行时；设备命令不可用时，可从设备目录的 `device.plist` 回退读取元数据。界面分组显示设备名称、iOS 版本、状态、最近启动时间，以及运行时版本、构建号、最近使用时间和是否仍被设备使用。
- 模拟器设备与运行时当前只读，默认不可选择，并明确显示“在 Xcode 中管理”。原因是 SpacePilot 的清理规则要求统一移入废纸篓，而 Apple 的运行时卸载接口属于永久删除；本轮不以命令行永久删除绕过产品安全边界。普通开发缓存继续使用既有双重路径复核和废纸篓流程。
- 本机只读验证识别到 1 台 `iPhone 17 · iOS 26.5` 模拟器（约 1.74 GB）和 2 个 iOS 运行时（各约 8.49 GB），其中 iOS 26.5 仍被 1 台设备使用。未执行任何清理。
- 2026-11-07 验证：完整 `swift test` 执行 705 项（1 项跳过、0 项失败）；`./script/test_release.sh` 的测试、Release 构建、临时应用启动、资源、签名结构和 ZIP 生成通过。Debug 应用构建并启动成功；AppKit 运行时布局回归覆盖 806 pt 与 1200 pt 窗口。当前 Mac 锁屏，真实桌面视觉抽查仍需解锁后补做。

## 完整窗口与灵动岛显示方式（2026-10-19）

- 设置新增“显示方式”，用户可在“完整窗口”和“灵动岛”之间切换；偏好通过 `UserDefaults` 保存，默认仍为完整窗口，避免改变既有启动体验。
- 灵动岛由独立 `NSPanel` 承载并保持 AppKit 边界最小化，业务数据继续直接观察同一个 `AppModel`。面板固定在当前主屏顶部中央，支持跨 Space、全屏辅助层和显示器配置变化后重新定位。
- 收起态显示可用空间或当前扫描状态；点击展开后显示可用空间、安全清理空间、重新扫描和“完整窗口”入口。切换模式时完整窗口和灵动岛互斥显示，点击 Dock 也会恢复当前选定模式。
- 中英文 String Catalog 与 `.lproj` 回退资源已同步；新增偏好往返、源码边界和 AppKit 运行时窗口切换测试。
- 2026-10-19 验证：`swift test` 执行 703 项（1 项跳过、0 项失败）；`./script/test_release.sh` 的测试、Release 构建、临时应用启动、资源、签名结构和 ZIP 生成通过。Debug 应用构建并启动成功；当前 Mac 锁屏，桌面自动化无法取得收起/展开截图，解锁后仍需快速人工视觉抽查。

## 应用缓存清理中心（2026-10-18）

- 新增独立“应用缓存”主页，支持全部/可安全清理/先检查筛选、容量或名称排序、按应用聚合普通与沙盒缓存、系统应用图标、默认选择安全项、Finder 定位和既有清理确认流程。
- `ApplicationCacheScanner` 扫描 `~/Library/Caches/<bundle-id>`、沙盒容器缓存，以及与已安装应用名称或少量精确 Bundle ID 规则匹配的 `Application Support` 根；后者只接受 `Cache`、`Code Cache`、`GPUCache`、`ShaderCache`、Crashpad completed 和 Chromium profile cache 等固定叶子。未知应用根、普通支持数据、软链接和受保护身份不进入结果。
- 候选项保存 `.applicationCache` 清理策略、Bundle ID 和扫描时批准的精确相对路径。`CleanupCandidateRefresher` 与 `CleanupExecutor` 都会再次校验固定缓存形态、准确路径和文件身份；关联应用仍在运行时，界面拒绝开始清理。
- 缓存目录大小优先复用 SQLite 目录统计，缺失时才在后台遍历；“扫描缓存”使用独立 `.applicationCaches` 范围，只刷新应用清单和有界缓存根，不递归用户目录，也不重跑开发与 AI 扫描。
- 已新增扫描边界、权限、软链接、保护身份、清理二次校验、同路径聚合优先级、按应用聚合、导航、页面架构、悬停审计、中英文资源，以及 806 pt / 1200 pt AppKit 运行时边界测试。
- 真实 Debug 应用重新扫描后显示 49 个应用、111 个带专用策略的精确缓存位置、7.13 GB；相比扩展前同一界面的 42 个应用、43 个位置、3.28 GB，已覆盖 Chrome/Edge/VS Code 等 Chromium profile 缓存和精确应用支持根。安全项默认选中，新增的可重建项默认不选中；受限位置在页面明确提示。验证期间未执行清理。
- 2026-10-18 验证：完整 `swift test` 执行 701 项（1 项跳过、0 项失败）；`./script/test_release.sh` 的测试、Release 构建、临时应用启动、资源、签名结构和 ZIP 生成通过。Gatekeeper 仍按预期拒绝 ad-hoc 开发签名。

## 开发工具清理入口（2026-10-18）

- “开发与 AI”能力侧栏在 Plugin 与 CLI 之间新增“开发工具”，集中展示 Xcode DerivedData/Device Support/文档缓存，以及 Homebrew、npm/npx、pnpm、Yarn、Gradle、Maven、pip、Playwright、Puppeteer、CocoaPods、SwiftPM、Cargo、Go、Deno 和 Bun 的固定缓存位置。
- 所有开发工具候选均标为“可重新生成/先检查”且默认不选中；Xcode Archives 和 CoreSimulator 设备数据继续参与空间统计，但不进入该清理入口。
- 每项保存 `.developerStorage` 策略与批准的相对路径；计划生成和真正移入废纸篓前会两次复核目录仍是清单中的准确位置。没有增加永久删除、`simctl` 或包管理器清理命令。
- 真实 Debug 扫描显示 11 个可重建的开发工具项，合计约 9.8 GB，默认 0 项选中；正常窗口与 806×760 窄窗口已验证，未见横向裁切。定向扫描、安全策略、投影、默认选择、侧栏路由与中英文资源均有回归覆盖，并经上述 701 项全量测试和发布检查验证。

## 非缓存安全清理：过期诊断日志（2026-10-08）

- 新增 `StaleDiagnosticScanner`，仅扫描当前用户的 `Library/Logs`、`.npm/_logs`、`.codex/logs` 和 `.claude/debug`；只读文件元数据，将超过 30 天未修改、占用空间大于 0 的普通文件标记为 `.log / .safe`。软链接、package、活跃日志、空文件和范围外路径不进入候选。
- 完整扫描刷新过期诊断项；频繁的“开发与 AI”刷新复用最近结果，不重复递归日志目录。如果日志已被应用或 AI 数据目录聚合项覆盖，保留聚合项而不另行加入安全文件，避免空间重复计算。
- 概览仍最多保留 8 个清理建议，但会先为每种安全内容类型保留一个最大项，使非缓存日志不会因为单文件较小而被 8 个缓存全部挤出。
- 新增扫描边界、时间阈值、软链接、权限缺口、扫描协调、去重、概览类型多样性和中英文说明回归。
- 2026-10-08 验证：完整 `swift test` 执行 677 项（1 项跳过、0 项失败）；`./script/test_release.sh` 的测试、Release 构建、临时应用启动、资源、签名结构和 ZIP 生成通过。Gatekeeper 仍按预期拒绝 ad-hoc 开发签名。

## 概览信息层级重构（2026-10-04）

- 概览顶部使用独立储存状态卡，重新扫描收进状态区；最大项目、最近变化、安装包和应用占用组成状态卡下方的全宽快捷操作条，宽窗口单行展示、窄窗口回落为 2×2。
- 覆盖范围不足使用与快捷操作并排的紧凑权限卡；不可访问数量和“打开完全磁盘访问设置”保持可见，详细说明移入悬停提示，不再单独占据整行。
- 从完全磁盘访问设置返回时会自动触发一次后台完整复查；若授权后重新打开应用，会先轻量探测旧的受限路径，仅在确认权限发生变化时复查，避免继续显示旧快照中的权限缺口。
- 本地 Debug 应用优先使用钥匙串中现有的 Apple Development 身份签名，使 macOS 完全磁盘访问授权在重新构建后保持同一应用身份；没有开发身份时才回落到 ad-hoc。Release 检查仍默认 ad-hoc，公开分发要求不变。
- 主工作区拆分为“安全清理摘要”和“空间详情”两栏；宽窗口两栏等宽、等高且同步扩展，左栏仍保持“安全清理与优先建议”“最近 7 天变化”“最近清理”三张独立卡片。
- 最近 7 天变化继续使用“新增 / 变大 / 已释放”横向三列摘要，不使用竖向时间线；窄窗口自动回落为上下布局。
- 已补充概览结构、等比例等高双栏、顶部快捷操作、紧凑权限条和横向变化摘要回归，并保留 806 pt 与 1200 pt 运行时边界测试。2026-10-04 完整 `swift test` 执行 668 项（1 项跳过、0 项失败）；实际启动宽窗口确认快捷操作位置、权限条高度和两栏底边对齐正常。

## 下载目录安装包识别（2026-09-30）

- 新增独立“安装包”储存类别，扫描当前用户 `Downloads` 第一层的 `.dmg`、`.pkg`、`.mpkg`。候选必须与 `/Applications` 或当前用户 `Applications` 中的一个已安装产品唯一匹配；支持版本号、架构和 macOS/installer 等常见文件名后缀，但拒绝额外未知后缀、普通 ZIP、嵌套文件和应用支持目录中的注册 helper。
- 命中的安装包标记为可安全清理，记录对应应用 owner，并进入既有选择确认、路径保护、文件身份复核和“移到废纸篓”事务，不新增永久删除入口。下载目录不可读时继续报告覆盖不足。
- 使用独立的 `Downloads` 目录监听器触发应用范围后台刷新，并过滤 `.dmg`、`.pkg`、`.mpkg` 及其常见下载中间文件；另行监听 `/Applications`，安装完成后无需重启即可刷新应用清单和安装包判断。开发与 AI 范围刷新保留已有安装包结果，不重复扫描下载目录。
- 已用真实 `Ghostty-1.3.1.dmg` 验证：文件落入下载目录后无需点击刷新，约 6 秒内自动进入“安装包”分类，并显示为 34.7 MB、可安全清理；测试文件仍保留在下载目录供界面复核。
- 概览“快捷操作”新增“查看安装包”，点击后直接进入储存空间的“安装包”分类；储存分类选择提升为窗口模型状态，跳转后仍可继续使用原有排序、选择和安全清理流程。
- 已添加扫描器、歧义/误报、权限、本地化、扫描协调、增量刷新规划和首页入口回归测试。`swift test` 通过 629 项测试（1 项跳过、0 项失败）；`./script/test_release.sh` 的测试、Release 构建、临时启动、资源、签名结构和 ZIP 检查通过。Gatekeeper 仍按预期拒绝 ad-hoc 开发签名。

## Dock 图标尺寸修正（2026-09-25）

- 用户截图显示运行时图标明显偏大：Icon Composer 的紧边 PNG 被直接传给 `applicationIconImage`，没有系统图标画布留白。
- 控制器在加载时将深浅两版居中绘制到 1024×1024 透明画布的 824×824 区域，四周 100；两张结果缓存复用，自动切换不变，原生 Assets.car 不额外缩放。
- 新增两版 alpha 边界回归测试，修复前边界为 0–100% 而失败，修复后约为 9.77–90.23%。外观切换测试继续通过；运行时输出与系统设置图标同画布对比，主体尺寸一致。
- `./script/test_release.sh` 通过：573 项测试、Release 构建、启动、签名结构及 ZIP。已重新启动修正版；Gatekeeper 仍拒绝 ad-hoc 签名。

## 图标自动切换（2026-09-25，替代下方固定图标方案）

- 新增 `ApplicationIconController`，启动时选取图标，并观察 `NSApplication.effectiveAppearance` 实时更新 Dock；终止时释放观察。仅记录图标外观名称。
- `Artwork/AppIcon.icon` 保存深浅色图层，Xcode 26+ 打包生成原生 `Assets.car`，通过 `CFBundleIconName` 接入 Finder 和未运行应用；旧系统保留浅色 ICNS 回退，运行中的 Dock 自动切换支持 macOS 15+。
- 系统“图标与小组件样式”独立于窗口外观；Finder 自动切换需选择“深色 → 自动”。本机验证过程中该设置从自动回到默认，保留用户当前选择，不继续覆盖。运行中 Dock 通过应用外观监听独立更新。
- 新增测试覆盖浅→深→浅、资源实际加载和停止观察。最终 `./script/test_release.sh` 通过：572 项测试、Release 构建、启动、签名结构与 ZIP；Gatekeeper 仍拒绝 ad-hoc 签名。
- 真机通过系统设置执行浅→深→浅，并恢复原“自动”窗口外观；同一 PID 的 AppIcon 日志确认逐次应用 light/dark/light，无需重启。Dock 截图工具超时，未完成 Dock 像素级截图验收；原生图标两种 rendition 均已导出检查，Assets.car 内存在 Aqua/DarkAqua 外观。

## 浅色正式图标（2026-09-25）

- 按用户要求将浅色版设为正式默认图标，更新 `AppIcon/AppIcon-1024.png` 与 `AppIcon.icns` 的 16–1024 px 表示。正式原稿保存为 `output/imagegen/SpacePilot-light-production.png`，深色稿保留。
- 使用满幅浅色原稿，避免透明边缘生成杂点；已检查本机 macOS 26 的 `NSWorkspace.icon(forFile:)` 渲染结果，显示干净的浅色圆角图标。当前为固定浅色图标，不随系统外观自动切换。
- `./script/test_release.sh` 通过：571 项测试、Release 构建、启动、签名结构校验与 ZIP 生成；Gatekeeper 仍拒绝 ad-hoc 签名。已确认打包图标与源码一致，刷新 Launch Services 和 Dock 并重新启动应用。

## 图标替换（2026-09-24）

- 正式应用图标替换为简化的深色容量圆环与领航箭头，更新 `AppIcon/AppIcon-1024.png` 和含 16–1024 px 表示的 `AppIcon.icns`；沿用现有应用包图标加载方式。
- 深浅色生成稿保存在 `output/imagegen/`。浅色稿仍带浅灰背景，未接入应用；当前不按系统外观切换图标。
- `./script/test_release.sh` 通过：571 项测试、Release 构建、应用启动、签名结构校验和 ZIP 生成。Gatekeeper 仍拒绝现有 ad-hoc 开发签名。
- 图标显示跟进：Dock 固定项指向当前 `dist/SpacePilot.app`，包内 ICNS 与源码哈希一致，`NSWorkspace.icon(forFile:)` 返回新版。已 touch 应用包、强制重新注册 Launch Services、重启 Dock 并重新打开应用。Computer Use 检查 Dock 时超时，尚未确认用户屏幕上的最终显示；若仍显示旧图标，需先确认具体显示位置。

最后更新：2026-09-30

## 仓库检查点

- 当前分支为 `main`，跟踪 `origin/main`。
- 本轮开始时基线为 `main` 的 `34c2369`（PR #5）；当前批次包含 Xcode 容量口径修复和自适应应用图标。
- 当前预览版本：0.1.3。
- 开始工作前仍必须运行 `git status --short --branch` 检查实时状态，不能只依赖本文档。

## 本轮完成

- 追加修复应用大小显示口径：ApplicationRecord 分别保存可选 logicalSize 与 allocatedSize。应用详情和列表的“总大小”使用 Finder 应用大小加关联项当前占用，Xcode 因此约为 15.8 GB；详情另列“磁盘占用”约 10.65 GB，磁盘分类与清理估算继续只使用 allocatedSize。旧快照缺失 logicalSize 时正常解码，按需分析补齐；应用清单缓存版本升级，快照压缩、后台刷新和清理后的记录复制保留新字段。
- 应用大小读取优先使用 Spotlight 的逻辑/物理大小；无索引时完整遍历应用包，包含隐藏文件与内嵌 bundle，保留硬链接去重和取消检查。旧实现会跳过内嵌 package，现已修正。本机无 Spotlight 大小字段时复算 Xcode：logical=9,450,671,065 字节、allocated=4,311,171,072 字节，界面应分别显示 9.45 GB 与计入总占用的 4.31 GB。
- 当前本机快照中，Xcode 的 35 个关联项物理占用为 6,324,056,064 字节；新的“总大小”为 15,774,727,129 字节（约 15.77 GB），“磁盘占用”为 10,635,227,136 字节（约 10.64 GB）。

- 修复 Xcode 详情漏关联 `Library/Developer/Xcode` 开发数据：知识库 1.9.0 使用精确 `com.apple.dt.Xcode` + `59GAB85EFG` 签名 Team，分别关联 DerivedData、iOS DeviceSupport、Archives、UserData。前两项可重建，后两项敏感且不进入默认重置；不把整个 Developer 或共享 CoreSimulator 目录归为 Xcode 专属。
- 组件发现补充 `Contents/Applications` 与 `Contents/Developer/Applications` 两个有界根目录，覆盖 Instruments、Simulator、Icon Composer 等；保持原有深度、数量与符号链接限制，不扫描整个 SDK/Toolchains。身份缓存 token 升级，旧缓存自动重新解析。
- 差异证据：本机 `mdls` 报告 Xcode 逻辑大小 9,450,863,849 字节、物理大小 4,311,171,072 字节，分别对应 App Cleaner 的 9.45 GB 和 SpacePilot 的 4.31 GB。App Cleaner 实际明细中的 `Library/Developer/Xcode` 为 6.33 GB；缺失主体为 iOS DeviceSupport 6,078,169,088 字节、DerivedData 224,808,960 字节、UserData 24,473,600 字节。
- 2026-09-20 本机只读分析器验证：35 个关联项，总磁盘占用 10,648,133,632 字节（约 10.65 GB）。该结果使用真实身份读取、Spotlight、临时目录与知识库分析，不改写用户快照，不清理用户文件。一次性本机探针测试已移除，保留可移植回归测试。
- 2026-09-20 最终 `swift test`：571 项通过，0 失败。新增测试先在旧代码上复现失败，再验证目录容量、敏感数据重置排除、精确身份匹配、伴随应用发现，以及总大小与磁盘占用分离。
- `./script/test_release.sh`：571 项测试、Release 构建、临时启动、签名结构和 ZIP 生成通过；Gatekeeper 仍按预期拒绝 ad-hoc 签名。
- 界面验收限制：构建启动成功，但应用重启后 Computer Use 持续返回 `Sky Computer Use native pipe closed before response`，重置连接仍未恢复；尚未通过真实界面确认刷新后的 Xcode 数值。下一次可用时重新打开 Xcode 详情触发分析，检查新增开发数据与约 10.65 GB 的磁盘占用（缓存和后续文件变化可能带来小幅差异）。

## 上一轮完成（2026-09-18）

- 修复 Spotlight 名称片段(`nameFragment`)查询的跨应用误归因:`SpotlightApplicationCandidateFinder` 新增 `isTrustworthyNameFragmentLocation` 守卫,只有当 artifact 根目录正下方的一级组件本身包含应用名时才接受低置信度名称匹配。拒绝了深埋于别家应用沙箱目录中、仅因文件名含目标应用名子串而被误匹配的文件(如 Stats 应用误归因 Doubao/TRAE 沙箱里的 `pstats.py`、`_stats`)。
- 真机验证:点开 Stats 详情触发重分析后,关联项从 35 项降至 12 项,总空间从 12.29 GB 降至 36.5 MB,所有跨应用误匹配文件全部消失,仅保留 Stats 真实拥有的路径。
- 新增 `testRejectsCrossApplicationNameFragmentMismatches` 定向测试,覆盖真实的 Stats/pstats.py 场景。
- 2026-09-18 验证:`swift test` 561 项通过;4 项 `SafeCLIVersionProbeTests` 失败为本机全局安装 `codex` npm 包干扰 fnm 隔离测试所致,与本改动无关。

## 上一轮完成

- 补充应用关联知识库规则(`contentVersion` 升至 1.8.0,规则数 18 → 20),覆盖此前仅靠低置信度名称匹配归因的两个字节系大体积应用:
  - `product.bytedance.trae-solo-data.v1`:TRAE SOLO CN(`cn.trae.solo.app` + team `CG2SCM6AV5`),覆盖 `Library/Application Support/TRAE SOLO CN`(约 3.6GB)与 `Library/Caches/TRAE SOLO CN`。
  - `product.bytedance.doubaowork-data.v1`:DoubaoWork(`com.work.pc.doubao` + team `96L78H6LMH`),覆盖 `Library/Application Support/DoubaoWork` 与 `Library/Caches/DoubaoWork`。
- 两条规则均用 bundle id + team id 双重匹配防同名冒充;DoubaoWork 与 Doubao 共享 team id,测试断言两条规则严格互斥。
- 真机验证:TRAE SOLO CN 与 DoubaoWork 的主数据目录归因从 `vendorAndNameMatch`(confidence 60)提升为 `knownRule`(confidence 90, ownership owned)。
- 架构确认:知识库规则仅在 `ApplicationDetailAnalyzer.analyze()`(用户点开应用详情)时执行,全量重新扫描走标准解析器、不触发知识库规则,这是既有的性能权衡而非缺陷。
- 2026-09-17 验证:`swift test` 560 项通过;4 项 `SafeCLIVersionProbeTests` 失败同上。

## 更早完成

- 收敛应用发现层对沙箱环境的处理：`RegisteredApplicationDiscovery` 新增 UUID 目录组件判定，Application Support 下路径若含 UUID 形态（8-4-4-4-12 十六进制）的祖先目录，判定为应用生成的临时/隔离运行环境并排除；语义化版本号与 `current` 命名的稳定安装布局不受影响。此规则用结构信号泛化覆盖各类 UUID 沙箱，替代逐个补字符串片段。
- 修复上一轮记录的 DoubaoWork 沙箱环境 `RPADevLocal.app`（`sandbox_envs_dir/envs/<uuid>/override_dlcs/`）被误列为已安装应用的问题。
- 真机验证：重新扫描后 RPADevLocal 从应用清单消失，三个合法 Application Support 应用（Claude Code `.../2.1.260/`、GoogleUpdater `.../152.0.7933.0/`、JetBrains Toolbox Daemon `.../current/`）保留；应用清单从 36 项降为 35 项。
- 新增 `RegisteredApplicationDiscoveryTests` 的 UUID 沙箱排除定向测试，同时断言版本号/current 布局不被误伤。
- 2026-09-17 验证：`swift test` 557 项通过；4 项 `SafeCLIVersionProbeTests` 失败为本机全局安装 `codex` npm 包干扰 fnm 隔离测试所致，与本改动无关，`main` 干净树同样失败。

## 更早完成

- 修复应用发现层把其他应用内嵌工具链里的 `.app` 误当作已安装应用的问题：`RegisteredApplicationDiscovery` 新增两类排除——嵌套在 `.framework`/`.xpc`/`.plugin`/`.appex`/`.bundle` 等 macOS bundle 容器内的 `.app`（如 Python.framework 自带的 Python.app），以及位于 Homebrew 工具链 `/opt/`、`/cellar/` 布局下的 `.app`（如内嵌 Homebrew 环境里的 IDLE、Python Launcher）。
- 真机验证：重新扫描后 TRAE SOLO CN 内嵌 Python 工具链的三个幻影应用（Python、IDLE、Python Launcher）全部从应用清单消失，`org.python.python` 等 owner 及其误归因记录清零；应用清单从 37 项降为 36 项。
- 新增 `RegisteredApplicationDiscoveryTests` 的 bundle 容器嵌套与 Homebrew 工具链两项定向测试。
- 2026-09-16 验证：`swift test` 557 项通过；4 项 `SafeCLIVersionProbeTests` 失败为本机全局安装 `codex` npm 包干扰 fnm 隔离测试所致，与本改动无关，`main` 干净树同样失败。

## 更早完成

- 修复应用深度关联结果被后台“开发与 AI”增量刷新覆盖的问题：非应用范围刷新会按应用路径、Bundle ID、版本和包大小保留最新已保存的关联项与索引项目，不再把 Chrome 等应用退回基础解析器的少量旧数据。
- 应用详情分析与自动刷新改为串行协调；分析期间到达的刷新请求会排队，若用户分析时已有后台旧刷新在运行，则取消旧任务并在分析保存后重跑，避免旧快照后写覆盖新快照。
- 2026-09-13 验证：完整 `swift test` 558 项通过、0 项失败；`./script/test_release.sh` 的 558 项测试、Release 构建、临时启动、应用包、签名结构和 ZIP 检查通过。Gatekeeper 仍按预期拒绝 ad-hoc 签名。

- 开发与 AI 工作区改为单一稳定侧边栏，统一容纳 Agent、MCP、全局 Skill、Plugin、CLI 和其他 AI 工具；Agent 详情补充 MCP、Hook、全局指令、模型与凭据存在性等只读配置能力。
- 新增 AI 健康诊断和确定性分类：识别重复 Skill、异常/失效软链接、大体积占用、外部 Hook 接管和未引用 Skill，并区分普通 CLI、MCP Server、配置管理器、Hook Provider 等辅助工具及安装来源。
- AI 配置扫描与目录发现改为同一后台任务原子发布，取消或过期结果不会覆盖新快照；本地化目录合并为 402 个中英文键。
- 2026-09-09 验证：完整 `swift test` 556 项通过、0 项失败；`./script/test_release.sh` 的 556 项测试、Release 构建、临时启动、应用包、签名结构和 ZIP 检查通过。Gatekeeper 仍按预期拒绝 ad-hoc 签名。

- 扩大已安装应用发现范围：`/Applications` 与当前用户 `Applications` 目录改为有界递归，能够识别 `TeX`、`Python 3.12` 等套件文件夹中的独立 `.app`，但不会进入已有应用包的 `Contents` 把 helper 重复列为应用。
- 新增 Spotlight 注册应用补充来源，覆盖 Application Support 中真实注册的更新器、Agent 和工具链应用；排除构建产物、Script Editor 模板、卸载器和嵌套 helper，并按 Bundle ID 优先保留正式安装位置。
- 应用清单缓存令牌同步纳入套件子目录，向已有套件文件夹新增或删除应用后不会继续命中旧清单；空 Bundle 显示名会回退到 `.app` 文件名。
- 本机重新扫描后应用清单从旧快照的 75 项增加到 93 项，新增识别包括 TeXShop、BibDesk、LaTeXiT、IDLE、GoogleUpdater、Microsoft AutoUpdate、Anaconda Navigator、ApifoxAppAgent、Pulse 工具和 TRAE Computer Use 等。
- 2026-09-09 验证：应用发现定向测试 8 项通过；完整 `swift test` 508 项通过、0 项失败；`./script/test_release.sh` 的 508 项测试、Release 构建、临时启动、应用包、签名结构和 ZIP 检查通过。Gatekeeper 仍按预期拒绝 ad-hoc 签名。

- 扩展应用关联发现：Chrome 使用精确 `com.google.Chrome` 与 `EQHXZ8M8AV` Team 规则补齐 `Library/Application Support/Google/Chrome`、`Library/Caches/Google/Chrome`、产品激活标记和品牌偏好文件；共享 `GoogleUpdater` 主目录不会被声明为 Chrome 独占。
- 新增当前用户临时区候选发现器，只浅层检查 macOS `C/T/X` 根目录，并只接受主应用或已签名组件 Bundle ID 命名空间，可识别 `com.google.Chrome.code_sign_clone`、helper 缓存和带随机后缀的临时目录。
- 临时区结果只通过现有详情分析器进入关联列表，标记为可重新生成；任何重置或卸载仍必须经过已有的选择、确认、路径保护、身份复核和移到废纸篓流程。
- 真实启动后重新分析本机 Chrome：总空间从旧结果 `2.22 GB / 6 项` 更新为 `14.4 GB / 16 项`，与对照工具显示的 `14.39 GB` 基本一致；其中应用支持 `7.43 GB`、常规缓存 `2.47 GB`、代码签名副本 `2.21 GB`，另包含 helper 临时缓存。
- 2026-09-08 验证：`swift test` 503 项通过、0 项失败；`./script/test_release.sh` 的 503 项测试、Release 构建、临时启动、应用包、签名结构和 ZIP 检查通过。Gatekeeper 仍按预期拒绝 ad-hoc 签名。

- 完成 0.1.3 内测稳定阶段：概览新增最近 7 天空间变化摘要，展示新增、变大、已释放、可用空间变化和可安全清理空间，并复用现有最近变化历史，不增加扫描成本。
- 概览在覆盖范围不足时显示不可访问文件夹数量，并提供“打开完全磁盘访问设置”恢复入口；仍保持只报告已验证数据。
- 最近变化的时间范围、变化类型和可清理性筛选增加可见标题与无障碍标识，多个“全部”不再依赖位置猜测含义。
- 应用详情分析改为行内进度与本次运行的完成时间，加载期间保留现有关联列表，不再用居中转圈遮挡内容。
- 新增最近变化摘要计算、应用分析状态、本地化一致性、默认/窄窗口概览边界和控件稳定性回归。
- 2026-09-08 验证：`swift test` 503 项通过、0 项失败；1200×760 与 806×760 AppKit 运行时布局回归通过；`./script/test_release.sh` 的测试、Release 构建、临时启动、应用包、签名结构和 ZIP 检查通过。Gatekeeper 仍按预期拒绝 ad-hoc 签名。

- 概览布局改为响应式双栏工作台：宽窗口左侧为优先清理建议和最近清理，右侧为持续可见的空间详情，两张卡片等宽等高；窄窗口自动回落为上下布局。
- 概览最多预览 4 条优先清理建议，仍保留全部项目数和总可清理空间；最近清理并入左栏，避免空间详情较高时留下大块空白。
- 快捷操作新增“查看最近变化”，直接进入储存空间的最近变化模式；宽窗口保持单行，窄窗口自动使用两列网格。
- 磁盘容量图改为带可用空间中心值和已用/可用/总容量直读数值的紧凑圆环；分类图改为正文级名称、容量与无坐标轴比例条，并将较小类别合并为“其他已分析”。
- 2026-09-03 验证：1180×760、806×760 概览和 1328×965 最近变化跳转状态实际启动检查通过；`swift test` 495 项通过、0 项失败；`./script/test_release.sh` 的测试、Release 构建、启动、应用包、签名结构和 ZIP 检查通过。

- 储存空间借鉴 macOS 系统设置改为整盘分段容量卡，使用颜色图例展示主要已分析分类，并单列已分析、未分析/系统占用和可用空间。
- 修正 `StorageProjection` 的口径：分类列表只保留真实扫描数据，应用包计入容量分类，整盘差额不再注入 `.system` 造成“0 项系统分类”的误导。
- 分类侧栏改为更紧凑的原生图标行，并保留最大项目、旧项目、最近变化、搜索和安全清理工作流。
- 已分析分类栏固定为稳定的 260 pt，避免切换到包含额外筛选器的“最近变化”时被 `HSplitView` 压缩。
- 储存模式导航提到最大项目、旧项目和最近变化共用的常驻父层，并为右侧操作保留固定宽度；切换最近变化时模式导航不再横向跳动，三个筛选器在下方独立响应式排列。
- 最大项目、旧项目和最近变化表格使用原生 `Table` 排序，点击名称、位置、风险/类型、时间或空间列头可切换升序和降序。
- 储存空间加入“最近变化”模式，并提供 24 小时、7 天、30 天以及全部、新增、变大、已删除筛选。
- 单文件新增、增长或删除达到 100 MiB 后单独展示；较小变化在同一事件批次内按目录和类型聚合，达到 100 MiB 后展示；1 GiB 以上变化高亮。
- SQLite schema 升级到 v4，保存变化基线、31 天事件历史、磁盘空间采样和覆盖缺口；10 分钟内同路径同类型事件合并，空间采样限制为最密 15 分钟一次。
- FSEvents 游标与变化记录原子保存，应用关闭期间的事件可在下次启动回放；丢失事件会显示覆盖不足，完整扫描会重新校准基线并关闭开放缺口。
- 最近变化界面继续支持类别和全局搜索过滤、系统文件图标、Finder 定位和中英文界面。
- 最近变化保存可验证的风险级别，并用绿色标记展示可安全清理的当前单项；新增“仅可安全清理”筛选。已删除、聚合或风险未知的记录不会被标为安全。
- 2026-09-05 验证：1433×985 实际运行中用真实鼠标从旧项目切换到最近变化，模式导航前后位置和尺寸均保持 `{x: 1055, y: 323, w: 268, h: 24}`；`swift test` 496 项通过、0 项失败；`./script/test_release.sh` 的测试、Release 构建、启动、应用包、签名结构和 ZIP 检查通过。
- 2026-08-28 验证：`swift test` 491 项通过、0 项失败；`./script/test_release.sh` 的测试、Release 构建、启动、应用包、签名结构和 ZIP 检查通过。

- 概览从图表优先的长列表改为操作仪表盘，顶部展示磁盘状态、可用空间、安全清理建议和本地已分析空间。
- 新增检查安全清理、查看最大项目、查看应用占用和重新扫描快捷操作；复用现有导航与清理确认流程，没有新增数据库或后台服务。
- 安全清理建议提升到主内容区，最近一次清理展示已移动项目数和已验证释放空间，并可跳转清理历史。
- 磁盘容量和类别图表移到次级“空间详情”区域；类别横轴改为可读的 GB/TB 单位。
- 概览使用响应式网格；实际在 806 pt 窗口验证，快捷操作自动两列显示，指标、清理建议和侧边栏没有横向裁切。
- 2026-08-26 验证：`./script/test_release.sh` 完成 366 项测试、Release 构建、临时签名、启动、应用包结构和 ZIP 检查；Gatekeeper 因 ad-hoc 签名拒绝仍属预期。
- 储存空间表格的名称列复用 `FileSystemItemIcon`，显示系统文件夹图标以及可解析的应用图标；图标缓存继续由现有 `NSCache` 管理。
- 开发与 AI 工作区改为本地/远程 Agent 双列表，并保留原生双击 Finder 定位；全局 Skill 和 Plugin 按所有者、范围与项目分组。
- 新增用户批准项目目录的持久化与边界校验，只扫描固定描述文件下的 AI 资产。
- 新增可信安装证据、版本检查、选择计划、确认界面和受控更新执行；不支持、未检查或证据冲突的项目不会进入执行计划。
- 2026-08-28 验证：合并结果完整 `swift test` 481 项通过、0 项失败；`./script/test_release.sh` 的测试、Release 构建、启动、应用包、签名结构和 ZIP 检查通过。

## 建议的下一项任务

在多台真实 Mac 上回归完全磁盘访问授权前后、最近变化的 FSEvents 跨启动回放、删除/重命名、大文件增长和小文件目录聚合，并测量冷启动、应用分析耗时和内存峰值。

## 外部阻塞项

公开分发仍需要项目所有者的 Apple Developer 凭据，用于 Developer ID 签名和公证。不能把只有 ad-hoc 签名的 ZIP 描述为适合普通用户公开安装的版本。

## 交接模板

暂停未完成工作时，用实际内容替换以下模板：

```text
目标：
分支和基础提交：
修改文件：
已经完成的行为：
运行的测试和结果：
已知失败场景或阻塞项：
下一步准确操作：
```

本文档应保持简短和最新。已经完成的详细记录写入 Git 提交；长期架构原因写入 `docs/DECISIONS.md`。

## 全局交互悬停：自动化通过，已完成解锁后快速界面抽查（2026-10-01）

- 分支 `codex/global-interactive-hover`，最新悬停代码 `daf215a`；验证包含当前保留的既有未提交改动，不代表仅该提交的隔离测试结果。
- 已实现共享 `interactiveHover` 与 `nativeTableHoverHighlight`，覆盖自定义可定位面、纯样式按钮、储存/应用列表、开发与 AI 工作区、清理确认及历史普通行；原生控件和只读摘要保留原样。
- `swift test`：最新记录为执行 667 项，跳过 1 项，失败 0 项；跳过的是需 `SPACEPILOT_LIVE_AI_CHECK=1` 的本机 AI 清单检查。`./script/test_release.sh` 通过测试、Release 构建、临时启动、资源、签名结构及 ZIP；Gatekeeper 拒绝 ad-hoc 签名仍属预期。
- 已通过既有 `./script/build_and_run.sh` 重新启动真实 Debug 应用。解锁后用当前构建快速抽查五个主页：概览、储存空间、应用程序、开发与 AI、清理历史可正常切换，选中状态与分栏保持稳定；实际拖拽窗口到约 `806×760` 后，概览响应式布局没有横向裁切或文字重叠。
- 本轮工具可通过点击将指针停留到元素上，但不提供纯指针移动 API，因此不把截图中的停留状态当作完整 hover 渐入/渐出验收。深色模式、原生控件无双重背景、选中颜色优先、标题/禁用行排除、滚动/重载无残留，以及双击、右键、键盘导航和 Finder 定位仍由自动化测试覆盖为主，最终发布前建议做一次人工指针验收。
- 自动化证据来自 `InteractiveHoverTests`、`NativeTableHoverTests`、`InteractiveHoverCoverageTests` 与现有分组/Finder/页面架构回归；原生适配器共存测试确认 target/action 和单/双击转发，不能据此宣称真实右键菜单、键盘和五页悬停已通过。此功能暂不标为全部验收完成。
