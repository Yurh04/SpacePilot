# 系统架构

## 整体结构

```mermaid
flowchart LR
    UI[SwiftUI 界面] --> Model[AppModel 主线程状态]
    Model --> Coordinator[ScanCoordinator 扫描协调器]
    Coordinator --> Scanners[应用 / 目录 / 开发工具 / AI 扫描器]
    Scanners --> FS[macOS 文件系统与元数据]
    Scanners --> Spotlight[Spotlight 候选发现]
    Coordinator --> Store[(SQLiteIndexStore)]
    Store --> Model
    Events[FSEvents 文件变化] --> Reconciler[变化合并器]
    Reconciler --> Store
    Reconciler --> Coordinator
    Reconciler --> ChangeTracker[StorageChangeTracker]
    ChangeTracker --> Store
    Model --> Planner[CleanupPlanner 清理计划]
    Planner --> Executor[CleanupExecutor 清理执行]
    Executor --> Trash[macOS 废纸篓]
    Executor --> Store
```

## Package 边界

### `SpacePilotCore`

保存纯模型和可测试的业务逻辑，包括扫描、应用身份和关联解析、储存持久化、AI/Plugin/Skill 发现、清理计划与执行、权限判断和界面投影。Core 代码不能依赖 SwiftUI。

### `SpacePilot`

可执行应用 Target。`AppModel` 负责协调异步任务，并在 MainActor 发布可观察状态。View 只渲染投影并发起操作，不能自行递归扫描文件系统，也不能在界面层实现所有权规则。

## 主要数据流

1. `SpacePilotRuntime.live()` 动态取得当前用户目录，并打开 `~/Library/Application Support/SpacePilot/index.sqlite`。
2. `AppModel` 首先加载最近的 `ScanSnapshot`，使界面无需等待新一轮完整扫描即可显示。
3. `ScanCoordinator` 根据任务执行 `applications`、`developerAI` 或 `full` 范围扫描。
4. 扫描器返回包含分配大小、所有权、风险和覆盖范围的模型。`SQLiteIndexStore` 原子保存最新完整快照，并同步所有权图和目录统计。
5. `StorageChangeTracker` 比较持久化基线与文件事件，记录新增、增长、删除和聚合变化；风险级别随基线与事件持久化，界面只把仍存在、未聚合且风险明确为 `safe` 的记录标为可安全清理。
6. `AppSnapshotProjection` 在 MainActor 外将快照转换为限制数量的界面投影，SwiftUI 只接收投影后的状态。
7. FSEvents 批量产生变化路径。`FileSystemChangeReconciler` 将受影响的目录统计标记为过期，并请求最小必要范围的后台刷新。
8. 用户选中应用后先显示快照，由 `ApplicationDetailAnalyzer` 并行查找 Spotlight 候选及标准目录。合并后校验任务代次、当前应用和快照，超时保留已有结果并恢复排队的刷新。
9. 开发与 AI 刷新先确定哪些应用可沿用关联。需要补充部分应用时，所有应用仍参与共享归属判断，只有存在未保留匹配项的目录才计算大小。

## 储存容量口径

- `StorageProjection.categories` 只包含能映射到具体 `ScannedItem` 的真实分类，用于分类筛选和项目表格。
- `StorageProjection.applicationBundleBytes` 单独统计应用本体，容量条将其与可浏览分类分开显示。两者之和是本地已分析空间。
- `unattributedBytes = max(0, usedBytes - analyzedBytes)`，表示未映射到可读索引路径的占用，可能包含 macOS 数据、快照、可清除空间和权限不可达目录。它不是一个可浏览、可清理的虚构分类。
- 分类合计超过已用容量时，`analyzedExcessBytes` 保存超出量。概览和储存空间共用容量条，按已用容量缩放，并保留原始分类数值和可能重叠的提示。

## 最近空间变化

- 概览按历史生成七天摘要。储存空间仅在“最近变化”模式下按历史、时间范围、类型、类别、搜索文本和安全筛选生成变化投影。两者在后台计算，任务被取消后丢弃过期结果。

- FSEvents 在首个事件后约 4 秒提交批次。目录失效使用去除后代的路径，文件比较使用独立的去重路径并按路径查询 SQLite 基线，忽略仅由索引写入触发的批次。没有创建标志且没有基线的文件首次出现时仅建立基线。读取失败不视为删除。
- `storage_change_states` 保存最近已知的文件元数据基线，不保存文件内容。
- `storage_change_events` 保存最多 31 天的变化记录；10 分钟内同一路径、同一类型的变化会合并。
- `disk_space_observations` 保存磁盘总容量与可用容量采样，用于把已追踪变化与整盘变化并列展示。
- 单文件变化达到 100 MiB 才单独展示；较小变化在同一批次、目录、变化类型、归属、类别和风险下合计达到 4 MiB 后按目录展示；1 GiB 以上变化在界面强调。
- FSEvents 从持久化游标回放应用关闭期间的事件。`storage_change_gaps` 明确表示事件历史不可用或首次启用追踪前的空档；完整扫描重新校准基线并关闭开放缺口。

- 运行时启动一次容量观测任务，之后每 15 分钟采样。与事件和扫描共用存储层的 15 分钟限频，正常启动和切换页面无需全盘扫描。
- `SpaceGrowth` 在后台按所选时段统计全部正向变化，不限于前 100 条。按当前批准根的完整路径边界、快照高置信独占关联或标准 Library 目录下的精确 Bundle ID 归属，证据不足则显示文件夹。归属只解释体积，不授予清理权限。
- `SpaceGoal` 以未格式化的字节计算目标和缺口。目标及被忽略的来源存入本地偏好，忽略只影响增长排行，统计、历史及清理范围保持原样。

## 应用所有权模型

关联候选项可能来自准确 Bundle ID、容器 ID、嵌入组件、签名/Team 信息、Spotlight、版本化知识库，或当前用户临时区中与已签名 Bundle 命名空间精确匹配的一级项目。临时区发现只检查 macOS 为当前用户分配的 `C`、`T`、`X` 根目录，不递归扫描整个 `/private/var`。每条有效关联均记录：

- 证据和置信度；
- 应用专属或共享所有权；
- 清理风险；
- 对应的具体索引项目。

准确的结构化身份优先于名称相似度。有歧义的共享项或模糊结果可以展示供用户检查，但不能默认选中。

## AI 管理模型

已知工具定义和本地探测会生成只读 `AIToolRecord`。AI 应用、CLI 工具、Plugin 和 Skill 会投影到统一的“开发与 AI”工作区。产品族合并会把当前 ChatGPT 和 Codex 资产统一展示，同时保留底层真实路径和各自范围。

## 清理事务

```mermaid
sequenceDiagram
    participant U as 用户
    participant UI as 确认界面
    participant P as CleanupPlanner
    participant E as CleanupExecutor
    participant T as 废纸篓
    participant DB as SQLite
    U->>UI: 选择准确项目
    UI->>P: 选中 ID + 敏感项确认
    P->>P: 验证允许路径和安全策略
    P->>E: 不可变清理计划
    E->>E: 复核存在性、类型、身份、大小和日期
    E->>T: 将每个有效项目移到废纸篓
    E->>DB: 保存结果和验证后的空间大小
    DB-->>UI: 返回更新后的快照和历史
```

Managed 资源会被拒绝。已经变化或不存在的文件会被跳过并记录原因，而不是强制删除。

## 并发与性能规则

- `AppModel` 运行在 MainActor；文件遍历、发现、投影和清理计划使用可取消的后台任务。
- 异步投影或发现只有最新一代任务可以发布结果。
- 快照必须压缩并限制项目数量，不能在界面模型中保留数百万个逐文件对象。
- `.app` 应用包和已知所有权根目录默认汇总统计，只有用户查看详情时才展开。
- Spotlight 只加速候选发现，不能作为完整性和目录大小的权威来源。

## 应用主目录分类与增量计量

AppDataProfile 要求精确的 Bundle ID 和主目录路径。Chrome 对应 Application Support/Google/Chrome，其余四项对应各自的 Library/Containers 子目录。仅手动详情分析使用分类索引。分类由目录结构决定，不读取文件正文。硬链接按类别和路径固定归属一次，排行仅累加直属文件。变化比较包括已消失的目录。每类占用及变化各保留前 30 行。未确认用途归入其他数据。仅在分析通过取消和快照检查后发布界面结果，不生成清理项。

AppDirectoryIndex 在内存中维护一个活动根目录及独立 FSEvents 订阅。每个应用在用户缓存 com.yurunhao.SpacePilot/DirectoryStats 下各存一个二进制 plist，包含目录路径、直属大小、子目录关系、硬链接标识与大小、根目录身份、起始时间和事件游标。不保存普通文件名、正文或原始事件。重启或切换应用后首次手动测量才读取该缓存，验证目录结构、身份、大小和有效期，并等待事件历史回放完成。历史缺口、超时、缓存损坏、订阅不可用或主动完整重算时重新枚举。基线超过 24 小时不从磁盘恢复。会话内 10 分钟后重建，超过 5 万个目录不复用，单份缓存小于 48 MB。

变化使父目录或替换的子树失效。每次重新打开根目录及 Data，重新枚举含硬链接的目录。并发写入和通知延迟可能造成短时差异。缓存随系统清理可丢失，完整重算不依赖其大小结果。

## 独立文件分析

StorageView 的文件分析面板维护两个独立页面状态，切换目录后同时重置。仅显式操作启动 FileAnalysis.scan，不依赖压缩的最大项目投影，不修改 SQLite 或 FSEvents。扫描和过滤在非 MainActor 异步方法执行。候选或待遍历目录达到 50,000 项上限时显示范围提示，无法读取或变化的条目单独计数。界面每次显示 100 个文件或分组。

大文件按设备内 inode 去重。重复分析仅对同大小的允许类型候选进行 512 KiB 分块校验，打开时禁止跟随路径中的符号链接，核对设备、inode、大小、修改时间和状态变化时间。读取前后及返回重复组前检查文件身份。取消只丢弃当前分析，不产生清理计划。单线程 readdir 保留目录游标，每批最多 1,024 个名称。少于 64 个名称直接查询，其余按原顺序拆为 8 段并行执行 fstatat，所有任务完成后再关闭目录。逐条检查取消，正在执行的批次结束后响应。仅对达到阈值的文件查询 iCloud 属性。重复分析先用 d_type 和扩展名排除不支持的普通文件，未知类型和目录仍查属性。被提前排除的条目计入已排除数，包括未查询大小的文件。大文件模式不按扩展名排除。每次都重新读取目录，不用目录时间戳代替文件身份。

同尺寸且至少 8 MiB 的重复候选先读首尾各 64 KiB，只有样本一致的候选继续做完整摘要。样本不用于确认相等，独立清理复核仍执行完整 SHA-256。

手动勾选后由 FileCleanupReview.prepare 在后台复核，产生只在内存中有效的确认清单。AppModel.cleanAnalyzedFiles 使用统一清理互斥状态，CleanupExecutor 在原有检查后逐项调用额外的身份与保留副本检查，通过 FileManagerTrashMover 移至废纸篓。事务保存到清理历史，仅在快照仍匹配时更新储存视图，两个分析模式均清空旧结果。历史保存失败会单独提示已移动数量。
