# Poker 德州扑克记账 App 设计文档

- **日期**：2026-12-11
- **目标平台**：iOS（iPhone 优先，兼容 Xcode 现有多平台 SwiftUI 工程 `Poker.xcodeproj`）
- **技术栈**：SwiftUI · SwiftData · Swift Charts · Swift Testing
- **初始数据源**：飞书电子表格《Poker OKR 2026 H2》（28 场历史战绩，作为 App 首次启动本地预置数据，后续完全离线运行与管理）

---

## 1. 产品目标与核心原则

打造一款**现代苹果原生金融风**的德州扑克个人记账与复盘工具，满足日常「快速记账、便捷查账、深度统计」三大核心诉求：

1. **打开即看大盘**：类似 Apple Stocks / Health 的清晰视觉层次与金融级等宽数字排版，浅色与深色模式无缝自适应。
2. **本土化盈亏语义**：默认采用国内习惯的**红盈绿亏**，并支持在设置中一键切换为国际习惯的**绿盈红亏**，全局数字、标签、色条与图表实时联动。
3. **10 秒极速记账，双模式自由切换**：同时支持**直接填净盈亏**与**买入 + 结账自动算盈亏**（含快捷加买累加），配合高频默认值与常用地点/盲注胶囊点选，减少打字成本。
4. **单一数据源，零脏数据**：仅将原始场次字段落库到 SwiftData，所有累计走势、月度汇总、地点/盲注拆解均由纯函数统计引擎实时计算，编辑或删除历史记录后全量视图即时一致。

---

## 2. 视觉设计系统（Apple Finance Aesthetic）

### 2.1 色彩规范（`PokerTheme`）
- **背景与卡片层次**：严格使用 iOS 语义色
  - 页面底色：`Color(.systemGroupedBackground)`（macOS 兼容适配 `Color(nsColor: .windowBackgroundColor)`）
  - 卡片背景：`Color(.secondarySystemGroupedBackground)`，统一圆角 `16pt`
  - 次级分隔与基准线：`Color(.separator)`
- **盈亏语义色（`ProfitColorScheme`）**：
  - `.redUpGreenDown`（默认，国内习惯）：
    - 盈利：浅色 `#D93025` / 深色 `#FF5A52`
    - 亏损：浅色 `#15803D` / 深色 `#34D399`
  - `.greenUpRedDown`（国际习惯）：盈利与亏损色互换
  - 打平（`netProfit == 0`）：始终使用 `Color.secondary`
- **主强调色**：`Color.accentColor`（系统蓝），用于交互选中态、折线主轨迹、主操作按钮。

### 2.2 字体与数字格式化（`PokerFormatters`）
- **金额与核心数字**：使用 `.fontDesign(.rounded)` + `.monospacedDigit()`，确保列表、汇总表纵向严格对齐。
- **格式约定**：
  - 净盈亏：强制显式正负号与千分位（`+12,174`、`-1,000`、`0`）；小数仅在存在非零小数部分时展示最多 1~2 位。
  - 时薪：带符号保留 1 位小数（`+108.7/h`、`-250.0/h`、`0.0/h`）。
  - 胜率：保留 1 位小数百分比（`67.9%`）。
  - 时长：整数时不带 `.0`（`4h`、`112h`），非整数保留 1 位小数（`3.5h`）。
  - BB/小时：带符号保留 1 位小数（`+27.2 BB/h`），非标准盲注时显示 `—`。

---

## 3. 信息架构与页面交互设计

采用 **三 Tab 原生导航结构** + 全局快捷记账入口：

| Tab | 名称 | SF Symbol | 核心职责 |
|---|---|---|---|
| Tab 1 | 概览 | `chart.line.uptrend.xyaxis` | 核心盈亏 Hero 卡片、交互式累计走势曲线、最近战绩速览 |
| Tab 2 | 战绩 | `list.bullet.rectangle` | 按月分组历史流水、搜索与多维筛选、排序、左滑编辑/删除 |
| Tab 3 | 统计 | `chart.bar.xaxis` | 时间区间切换、全量核心指标、月度柱状图与汇总表、地点/盲注拆解 |

### 3.1 Tab 1：概览（`OverviewView`）
- **导航栏**：大标题「概览」；右上角放置「设置」按钮（`gearshape`）与醒目「新增战绩」按钮（`plus.circle.fill`）。
- **模块 1：核心净盈亏 Hero 卡片**
  - 左上标签「累计净盈亏」，右上浅灰胶囊显示总场次与总时长（如 `28 场 · 112h`）。
  - 超大号等宽金额（`36pt` Bold Rounded），着色遵循当前 `ProfitColorScheme`。
  - 底部 3 列指标条（垂直细分隔线）：**综合时薪**（`+108.7/h`）｜**胜率**（`67.9%`，副字 `19胜 8负 1平`）｜**场均盈亏**（`+434.8`）。
- **模块 2：交互式「累计盈亏走势」卡片（`CumulativeProfitChartCard`）**
  - 右上角提供紧凑分段选择：`全部` / `近3月` / `近10场`，以**所选窗口内的区间累计盈亏**绘制曲线（从窗口第一场起累计，`全部` 即完整历史资金曲线），卡片副标题同步显示该窗口区间总盈亏与场次。
  - Swift Charts 折线 + 线性渐变面积填充 + `y = 0` 水平虚线零轴。
  - **手势交互（Scrubbing）**：使用 `.chartXSelection` / 拖拽手势按住图表滑动，高亮对应场次圆点与垂直参考线，并在图表顶部替换标题为实时浮层：「日期 · 地点 · 单场盈亏 · 截至当日累计」，切换点位时触发 `.selection` 触感反馈；松手恢复默认标题。
- **模块 3：最近战绩卡片**
  - 标题「最近战绩」+ 右侧「查看全部 ›」（点击切换至 Tab 2「战绩」）。
  - 展示最新 5 场记录（复用 `SessionRowView`）；点击任意行 Push 进入 `SessionDetailView`。
- **空状态**：当记录数为 0 时，显示金融风格空状态引导卡片，提供「记下第一场战绩」主按钮。

### 3.2 Tab 2：战绩（`HistoryView`）
- **导航栏**：标题「战绩」；右上角提供「排序菜单」（日期最新 / 盈利最高 / 亏损最多）与「新增战绩」（`plus`）。
- **搜索与筛选区**：
  - 原生 `.searchable` 支持按地点、盲注、备注实时过滤。
  - 横向滚动筛选胶囊（`FilterChipView`）：
    - 胜负：`全部` / `盈利` / `亏损` / `打平`
    - 地点：`全部地点` + 动态按频次排序的地点列表（如 `醒醒家`、`其他`、`K.NI家`、`阿猫家`）
    - 盲注：当记录中包含 2 种及以上不同盲注时自动显示盲注筛选胶囊
  - **动态筛选汇总横幅**：一旦启用搜索词或任意非「全部」筛选条件，列表顶部展示一行紧凑汇总（`筛选结果：X 场 · 合计 +Y · 胜率 Z% · 时薪 W/h`），并附「重置」按钮。
- **分组与列表项（`SessionRowView`）**：
  - 默认排序（日期最新）下按月份分组（`yyyy年M月`），Section Header 左侧显示「月份 + 场次」，右侧显示当月净盈亏。
  - 按盈利最高/亏损最多排序时，切换为扁平排名列表以便直接对比。
  - 单行卡片/行元素：
    - 左侧 `3pt` 圆角竖条（盈利/亏损/打平语义色）
    - 中间主行：地点名称（Semibold）+ 盲注小标签（如 `2/4`）
    - 中间副行：`MM-dd · 4h`，若含买入/结账则追加 `买2,000→结3,520`，若有备注则在下方展示 1 行截断预览
    - 右侧主值：大号等宽单场盈亏（如 `+1,520`）
    - 右侧副值：本场时薪（`+380.0/h`）
- **交互**：
  - 点击行 → Push 进入 `SessionDetailView`。
  - 左滑 → 蓝色「编辑」（直接拉起编辑 Sheet）与红色「删除」（弹确认弹窗后删除）。

### 3.3 Tab 3：统计（`AnalyticsView`）
- **顶部时间区间 Segmented Picker**：`全部` / `近3月` / `近6月` / `今年`，页面所有指标卡、图表与分组表统一响应。
- **模块 1：核心指标网格（3 组金融指标卡）**
  - **效率与胜率**（2×2）：综合时薪、胜率（含 `W胜 L负 B平`）、总时长、场均盈亏
  - **盈亏分布与极值**（2×2）：单场最大盈利、单场最大亏损、平均盈利场收益、平均亏损场损失
  - **进阶状态洞察**（3 列紧凑卡）：盈亏比（平均赢 ÷ 平均输绝对值）、最长连胜（附当前连胜/连败标签）、最大回撤（历史峰值到后续谷底最大落差）
- **模块 2：月度盈亏对比柱状图（`MonthlyProfitChartCard`）**
  - Swift Charts 柱状图，正值柱与负值柱分别按当前 `ProfitColorScheme` 着色，`y = 0` 虚线基准。
  - 点击或滑动选中某月柱子时高亮该柱，并在卡片顶部展示该月详情：「月份 · 场次 · 胜率 · 月度盈亏 · 月度时薪」。
- **模块 3：月度战绩汇总表（`MonthlySummaryTableCard`）**
  - 等宽数字列对齐：`月份 | 场次 | 胜率 | 时长 | 盈亏 | 时薪`，按**月份倒序**（最新月份置顶）整齐展示，底部固定「合计」汇总行（视觉上与表体分隔并加粗）。
- **模块 4：按地点拆解（`BreakdownSectionCard`）**
  - 按总盈亏降序展示每个地点：地点名、场次、胜率、总时长、总盈亏、时薪，并配相对比例水平进度条（按盈利/亏损着色）。
- **模块 5：按盲注拆解（`BreakdownSectionCard`）**
  - 按盲注级别展示场次、总时长、总盈亏、时薪以及 **BB/小时**（自动解析盲注大盲值，如 `2/4` 取 `4`）。

### 3.4 新增 / 编辑战绩表单（`SessionEditorView`）
以原生 `.sheet` 呈现，导航栏左侧「取消」、右侧「保存」（当核心金额为空/非法或时长 `<= 0` 时禁用）。

- **区域 1：盈亏双模式录入**
  - Segmented Picker：`直接填净盈亏` ｜ `买入 / 结账`
  - **直接填净盈亏模式**：
    - 左侧显著的符号切换胶囊：`+ 盈利` / `- 亏损`（颜色随当前语义色联动，点击切换带轻触感反馈）。
    - 右侧大号圆体数字输入框（支持非负小数/整数；若输入 `0` 自动视为打平）。
  - **买入 / 结账模式**：
    - 「总买入」输入框 + 右侧快捷 **`+ 加买`** 按钮（弹出轻量加买输入弹窗，如输入 `1000` 确认后直接累加到当前总买入，避免多次 rebuy 手动心算）。
    - 「结账离桌」输入框（允许输入 `0` 代表全部输光）。
    - 下方实时预览卡片：大字展示自动计算出的 **`本场净盈亏 = 结账 - 总买入`** 与实时 **`本场时薪`**。
  - **双模式切换数据保留**：从「买入/结账」切回「直接填净盈亏」时，若当前已算出有效净盈亏，自动同步到净盈亏输入框与正负号，避免重复输入。
- **区域 2：牌局信息（高频默认 + 胶囊点选）**
  - **日期**：`DatePicker`（仅日期，默认今天）。
  - **时长（小时）**：数字输入框（默认取偏好值 `4h`）+ 一行快捷胶囊 `2h`、`3h`、`4h`、`5h`、`6h`。
  - **地点**：文本输入框 + 下方按历史频次动态排序的快捷地点胶囊（初始为 `醒醒家`、`其他`、`K.NI家`、`阿猫家`），点击即填入，手动输入新地点保存后自动出现在后续建议中。
  - **盲注**：文本输入框（默认取上次保存或偏好值 `2/4`）+ 常用胶囊 `1/2`、`2/4`、`2/5`、`5/10`。
  - **备注**：多行输入框（选填）。
- **编辑模式补充**：
  - 打开已有记录编辑时，若该记录包含 `buyIn` 和 `cashOut`，自动切换到「买入/结账」模式并回填；否则打开在「直接填净盈亏」模式。
  - 表单底部增加破坏性按钮「删除此条战绩」（二次确认弹窗）。

### 3.5 战绩详情页（`SessionDetailView`）
- 顶部核心卡片：大号单场净盈亏、胜负状态胶囊（盈利/亏损/打平）、日期与地点。
- 场次指标网格：本场时薪、时长、盲注、BB/小时；若记录了 `buyIn` & `cashOut`，额外展示「总买入 / 结账离桌 / 本场 ROI（`netProfit / buyIn`）」。
- 历史累计上下文卡片：计算截至该场（按时间顺序含本场）的「累计盈亏」「累计时长」「累计时薪」，完整保留原飞书表逐场累计的复盘视角。
- 备注卡片：展示备注全文（为空时提示「暂无备注」）。
- 导航栏右上角「编辑」拉起编辑 Sheet。

### 3.6 设置页（`SettingsView`）
从概览页右上角齿轮以 `.sheet` 打开：
- **显示设置**：盈亏配色切换（`红盈绿亏（国内习惯）` / `绿盈红亏（国际习惯）`），附迷你实时配色示例条。
- **记账默认值**：默认录入模式（直接填净盈亏 / 买入结账）、默认时长（默认 `4h`）、默认盲注（默认 `2/4`）。
- **数据管理**：
  - **导出 CSV**：使用 `CSVExporter` 生成 UTF-8（含 BOM 便于 Excel / 飞书直接打开不乱码）的 CSV 文件，通过原生 `ShareLink` 分享。
  - **恢复初始 28 条数据**：带二次确认弹窗，清空当前记录并重新导入初始 28 场历史数据。

---

## 4. 数据模型、持久化与统计引擎

### 4.1 SwiftData 持久化模型（`PokerSession`）

```swift
@Model
final class PokerSession {
    var id: UUID
    var date: Date
    var createdAt: Date
    var blinds: String
    var durationHours: Double
    var netProfit: Double
    var buyIn: Double?
    var cashOut: Double?
    var location: String
    var notes: String
}
```

- **排序稳定性**：历史累计走势和明细列表按 `(calendarDay, createdAt, id)` 确定性排序，确保同日多场（如 `2026-08-22` 的两场：先 `K.NI家 -716`，后 `醒醒家 +410`）顺序完全固定。
- **派生属性**（非持久化计算属性）：
  - `outcome: SessionOutcome`（`> 0` 为 `.win`，`< 0` 为 `.loss`，`== 0` 为 `.breakeven`）
  - `hourlyRate: Double`（`durationHours > 0 ? netProfit / durationHours : 0`）
  - `monthKey: String`（`"yyyy-MM"`）
  - `bigBlind: Double?`（按 `"/"` 分割 `blinds` 取最后一段正数，如 `"2/4"` → `4.0`，`"1/2/5"` → `5.0`；解析失败返回 `nil`）
  - `bbPerHour: Double?`（`bigBlind` 有效且 `durationHours > 0` 时返回 `hourlyRate / bigBlind`）

### 4.2 初始预置数据（`InitialSeedData`）
完整收录飞书《Poker OKR 2026 H2》`战绩明细` 的 28 条真实战绩（2026-06-06 至 2026-12-11），并通过 `UserDefaults` 标记 `hasSeededInitialSessions` 控制仅在 App 首次启动时写入一次（避免用户主动清空全部记录后下次启动又被意外写回）。

预置 28 条数据基准校验值（必须与飞书 `统计概览` 100% 吻合）：
- 总场次：`28`（19 胜 / 8 负 / 1 平）
- 总盈亏：`+12,174`
- 总时长：`112h`
- 综合时薪：`+108.7/h`
- 场均盈亏：`+434.8`
- 胜率：`67.9%`（口径：`盈利场次 / 总场次 = 19 / 28`）
- 单场最大盈利：`+4,550`
- 单场最大亏损：`-4,000`
- 平均盈利场收益：`+1,478.4`
- 平均亏损场损失：`-1,989.5`
- 最大回撤：`9,200`（`2026-06-06` 峰值 `+520` 跌至 `2026-07-25` 谷底 `-8,680`）

### 4.3 纯函数统计引擎（`PokerAnalyticsEngine`）
所有计算封装在无状态 `enum PokerAnalyticsEngine` 中，输入 `[PokerSession]`（及可选时间窗口 `AnalyticsTimeRange`），输出值类型结构体（`AnalyticsModels.swift`）：
- `OverviewMetrics`：核心 12+ 项指标（总场次、总盈亏、总时长、时薪、场均、胜/负/平场次、胜率、最大盈利/亏损、平均盈利/亏损、盈亏比、最长连胜、当前连胜状态、最大回撤）。
- `[CumulativePoint]`：按时间升序逐场累计的走势序列（含每场的 `cumulativeProfit`、`cumulativeHours`、`cumulativeHourlyRate`），同时为「概览曲线」与「战绩详情页上下文」提供同一份真实数据。
- `[MonthlySummary]`：按月聚合的场次、胜场、胜率、总时长、月度盈亏、月度时薪。
- `[LocationSummary]` & `[BlindsSummary]`：按地点、按盲注拆解的胜率、时长、盈亏、时薪及 `BB/h`。

### 4.4 用户偏好（`AppPreferences`）
使用 `@Observable` 封装 `UserDefaults` 存储，通过 `.environment(preferences)` 注入根视图树：
- `profitColorScheme: ProfitColorScheme`（默认 `.redUpGreenDown`）
- `defaultEntryMode: EntryMode`（默认 `.directNet`）
- `defaultDurationHours: Double`（默认 `4.0`）
- `defaultBlinds: String`（默认 `"2/4"`）

---

## 5. 目录与模块划分

利用 `Poker.xcodeproj` 已启用的 `PBXFileSystemSynchronizedRootGroup`，在 `Poker/` 下按职责清晰分包（Xcode 自动同步新文件，无需手改 pbxproj 文件列表）：

```text
Poker/
├── MyApp.swift                          # App 入口、ModelContainer、首次预置触发、主题环境注入
├── ContentView.swift                    # 根三 Tab 容器与全局新增战绩 Sheet 管理
├── Models/
│   ├── PokerSession.swift               # SwiftData @Model 与派生属性
│   ├── AnalyticsModels.swift            # 统计结果值类型与枚举（TimeRange、Outcome 等）
│   └── AppPreferences.swift             # 配色方案与默认记账偏好管理
├── Services/
│   ├── PokerAnalyticsEngine.swift       # 纯函数统计计算引擎
│   ├── InitialSeedData.swift            # 飞书 28 条历史初始数据与导入器
│   ├── PokerFormatters.swift            # 金融等宽数字、金额、时薪、日期格式化工具
│   └── CSVExporter.swift                # CSV 序列化与临时导出文件生成
├── Theme/
│   └── PokerTheme.swift                 # 语义配色、卡片样式 Modifier、触感反馈辅助
└── Views/
    ├── Overview/
    │   ├── OverviewView.swift           # 概览首页
    │   └── CumulativeProfitChartCard.swift  # 可拖动查点的累计走势图卡片
    ├── History/
    │   ├── HistoryView.swift            # 战绩列表、搜索、筛选与排序
    │   ├── SessionRowView.swift         # 战绩单行组件
    │   └── SessionDetailView.swift      # 战绩详情与累计上下文页
    ├── Analytics/
    │   ├── AnalyticsView.swift          # 统计分析主页面
    │   ├── MonthlyProfitChartCard.swift # 交互式月度盈亏柱状图
    │   ├── MonthlySummaryTableCard.swift# 月度战绩汇总表
    │   └── BreakdownSectionCard.swift   # 地点 / 盲注多维拆解卡片
    ├── Editor/
    │   └── SessionEditorView.swift      # 新增 / 编辑双模式记账表单
    ├── Settings/
    │   └── SettingsView.swift           # 配色切换、记账默认值、CSV 导出与重置
    └── Components/
        ├── MetricCardView.swift         # 金融指标卡组件
        ├── FilterChipView.swift         # 筛选胶囊组件
        └── EmptyStateView.swift         # 通用空状态引导组件
```

---

## 6. 边界情况与测试计划

### 6.1 边界情况处理
- **空数据（0 场）**：概览、战绩、统计页均展示友好空状态与「记一笔」入口，不出现除以零（`NaN` / `inf`）。
- **单边数据（全赢或全输）**：无亏损场时「最大亏损」「平均亏损」「盈亏比」显示 `—`；无盈利场时「最大盈利」「平均盈利」显示 `—`。
- **打平场次（`netProfit == 0`）**：计入总场次与总时长，胜率按 `盈利场次 / 总场次` 计算，语义色为中性灰。
- **输入校验**：时长必须 `> 0`；买入模式下总买入与结账必须为非负合法数字；地点为空时默认填入 `"其他"`；盲注为空时默认填入偏好盲注（如 `"2/4"`）。
- **跨平台编译安全**：虽然以 iPhone 为主目标，但使用条件编译兼容 macOS 语义色，保持现有 Xcode 多平台 Target 干净编译通过。

### 6.2 验证与测试策略
1. **核心逻辑单元测试（`PokerTests`）**：
   - 使用 `InitialSeedData` 的全部 28 条真实记录跑 `PokerAnalyticsEngine`，逐项断言与飞书原表 `统计概览` 100% 一致（总盈亏 `+12,174`、时薪 `+108.7`、胜率 `67.9%`、最大回撤 `9,200`、各月汇总及 2026-08-22 同日两场顺序）。
   - 覆盖空列表、全胜、全负、全打平、非法盲注解析、`CSVExporter` 转义（含逗号/引号备注）及 `PokerFormatters` 格式化测试。
2. **真机 / 模拟器编译运行验证**：
   - 使用 `xcodebuild` 编译 iOS Target（模拟器与真机签名）验证零编译错误与零并发警告（`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`）。
