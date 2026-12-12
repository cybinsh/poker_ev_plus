# Tab 信息架构重组设计文档

- **日期**：2026-12-12
- **状态**：待审阅
- **范围**：重排底部 Tab 结构，合并概览与统计，融合战绩与结算，新增首页与我的占位框架

---

## 1. 目标与背景

将现有 4 Tab（`概览 / 战绩 / 结算 / 统计`）重组为 5 槽位底部栏（`首页 / 战绩 / 大 + / 统计 / 我的`）：
1. 新增 **首页** 作为工具与快速开局入口，布局参考 PokerMate（主卡片 + 2 列实用工具网格），沿用现有浅色大富翁视觉风格。
2. **战绩** 通过顶部 Segment 融合「个人战绩」与「银行结算」，保留双方现有列表、筛选、详情与编辑能力。
3. 中间悬浮 **大 `+`** 按钮直接拉起「新建银行结算桌」，创建后自动进入该桌结算详情。
4. **统计** 合并原概览的「累计净资产卡片 + 净资产曲线」，移除原概览中的「最近历史战绩」，保留原有统计拆解与右上角设置入口。
5. 新增 **我的** Tab 骨架，提供登录、付费、联系我们、给 App 评分四个占位入口。

---

## 2. 信息架构与导航流

```mermaid
flowchart LR
  subgraph tabs [BottomTabBar]
    Home[首页]
    Records[战绩]
    Plus["中间大+"]
    Stats[统计]
    Profile[我的]
  end

  Home -->|开一局| SessionEditor[SessionEditorView 新建个人战绩]
  Home -->|胜率计算 / Call-Fold / 倒计时| Placeholder[FeaturePlaceholderView]
  Plus --> NewSettlement[NewSettlementSheet 新建银行结算桌]
  NewSettlement -->|创建成功| RecordsSettlement[战绩 -> 银行结算 -> SettlementDetailView]
  Records --> SegPersonal[Segment: 个人战绩]
  Records --> SegSettlement[Segment: 银行结算]
  Stats --> HeroAndCurve[累计净资产 + 净资产曲线]
  Stats --> AnalyticsCards[原统计效率/极值/月度/地点/倍率]
  Stats -->|右上角齿轮| Settings[SettingsView]
  Profile -->|登录 / 付费 / 联系我们 / 给App评分| Placeholder
```

- **默认 Tab**：`.home`（首页）
- **Tab 顺序**：`首页` · `战绩` · `大 +` · `统计` · `我的`

---

## 3. 各模块设计

### 3.1 `ContentView`（`Poker/ContentView.swift`）
- `AppTab` 枚举更新为：`.home`, `.records`, `.createSettlement`, `.analytics`, `.profile`。
- 新增跨 Tab 状态：
  - `selectedTab: AppTab = .home`
  - `lastNonActionTab: AppTab = .home`（用于误点中间占位槽位时立刻回退）
  - `recordsSegment: RecordsSegment = .personal`
  - `pendingOpenSettlementID: UUID? = nil`（从中间大 `+` 创建新结算后，切换至 `.records` + `.settlement` 并 push 进入 `SettlementDetailView`）
  - `showNewSettlementSheet: Bool = false`
- 中间大 `+` 实现方式：
  - 在 `TabView` 第 3 个位置放置空占位视图 `.tag(AppTab.createSettlement)`。
  - 在 `#if os(iOS)` 下通过 `overlay(alignment: .bottom)` 叠加居中圆形大 `+` 按钮（视觉突出，适配安全区）。
  - 监听 `.onChange(of: selectedTab)`：一旦选中 `.createSettlement`，立即还原为 `lastNonActionTab` 并置 `showNewSettlementSheet = true`（确保 iOS 误触与 macOS 点击都能一致弹出且不落入空白页）。
- 结算创建逻辑抽离共享辅助方法（供 `ContentView` 大 `+` 与 `SettlementView` 共用），确保创建 `GameSettlement` + 初始 `SettlementPlayer`、写入 SwiftData，以及在 `!appLock.isDecoyMode` 时落盘 `SettlementDiskStore` 的行为完全一致。

### 3.2 首页 `HomeView`（新建：`Poker/Views/Home/HomeView.swift`）
- 使用 `NavigationStack` + `.pokerPageNavigationBar(title: "大富翁EV+")`。
- 浅色卡片风格（`PokerTheme.groupedBackground` + `PokerTheme.cardBackground` + 圆角阴影）。
- 页面结构：
  1. **主入口大卡片「开一局」**：左侧色块图标 + 标题「开一局」+ 副标题「快速记录个人大富翁对局战绩」+ 右箭头，点击回调 `onStartSessionTap()` 拉起 `SessionEditorView`。
  2. **实用工具区块**（2 列 `LazyVGrid`）：
     - `胜率计算`（副标题：`翻前 / 翻后模拟`）
     - `Call / Fold`（副标题：`决策辅助参考`）
     - `倒计时`（副标题：`盲注 / 行动计时`）
     - 点击均导航进入 `FeaturePlaceholderView`。

### 3.3 通用占位页 `FeaturePlaceholderView`（新建：`Poker/Views/Components/FeaturePlaceholderView.swift`）
- 接收 `title: String`、`subtitle: String`、`systemImage: String`、`tint: Color`。
- 居中展示图标徽章、功能标题、简介与「功能开发中，敬请期待」提示，保持浅色大富翁主题统一。

### 3.4 战绩融合页 `RecordsHubView`（新建：`Poker/Views/Records/RecordsHubView.swift`）
- 定义 `enum RecordsSegment: String, CaseIterable, Identifiable`：
  - `.personal`（标题：`个人战绩`）
  - `.settlement`（标题：`银行结算`）
- 由 `RecordsHubView` 持有唯一的外层 `NavigationStack`（避免双层嵌套 `NavigationStack` 导致返回键/标题冲突）：
  - 顶部区域放置分段控件 `Picker("", selection: $segment).pickerStyle(.segmented)`。
  - 导航栏标题固定为 `"大富翁 · 战绩"`；右侧按钮随当前 Segment 动态切换：
    - `个人战绩`：排序菜单 + 新增个人战绩按钮（`+`）
    - `银行结算`：新建银行结算按钮（`+`）
  - 详情路由统一挂在 `RecordsHubView` 的 `NavigationStack` 下：
    - 个人战绩列表项导航到 `SessionDetailView`
    - 银行结算列表项及 `pendingOpenSettlementID` 导航到 `SettlementDetailView`
- `HistoryView` 与 `SettlementView` 改为支持内容嵌入（提取/暴露列表主体与工具栏动作，去除独立重复的 `NavigationStack`），保持现有搜索、胜负筛选、排序、左滑删除、结算复制与删除行为零回归。

### 3.5 统计页 `AnalyticsView`（修改：`Poker/Views/Analytics/AnalyticsView.swift`）
- 在 `timeRangePicker` 下方、原有 `efficiencySection` 上方，并入原 `OverviewView` 的两个核心模块：
  1. **累计净资产 Hero 卡片**（展示当前筛选范围下的累计净资产、场次与总时长、胜率、时均、总投入与终盘汇总）
  2. **`CumulativeProfitChartCard(records: scopedRecords)`**（累计净资产走势曲线，随顶部时间筛选 `timeRange` 联动）
- **移除**原概览的「最近历史战绩」卡片。
- 保留右上角设置齿轮（`onSettingsTap`）与原有 `efficiencySection`、`extremesSection`、`advancedInsightsSection`、`MonthlyProfitChartCard`、`MonthlySummaryTableCard`、`LocationBreakdownCard`、`BlindsBreakdownCard`。
- 原 `OverviewView.swift` 不再挂载到 Tab，可一并移除避免死代码（保留可复用的 `CumulativeProfitChartCard.swift`）。

### 3.6 我的 `ProfileView`（新建：`Poker/Views/Profile/ProfileView.swift`）
- 使用 `NavigationStack` + `.pokerPageNavigationBar(title: "我的")`。
- 分组卡片/列表布局，提供 4 个框架入口（点击均进入 `FeaturePlaceholderView`）：
  1. **账号卡片**：「登录 / 注册」（副标题：`同步云端战绩与多端数据`）
  2. **会员入口**：「升级 Pro 会员」（副标题：`解锁高级统计与实用工具`）
  3. **支持与反馈**：
     - 「联系我们」（副标题：`问题反馈与功能建议`）
     - 「给 App 评分」（副标题：`在 App Store 支持大富翁EV+`）

---

## 4. 边界条件与隐私模式兼容性

- **`1234` 空数据模式（`appLock.isDecoyMode == true`）**：
  - `ContentView` 通过大 `+` 新建银行结算时，必须检查 `!appLock.isDecoyMode` 再调用 `SettlementDiskStore.save`，不得污染本地磁盘。
  - 所有新 Tab 在空数据状态下均正常展示空状态或占位页，无崩溃。
- **macOS 兼容**：
  - 大 `+` 底部悬浮按钮仅 `#if os(iOS)` 编译；macOS 通过占位 Tab 选中回退机制触发 `NewSettlementSheet`。
  - 保证 `iOS Simulator`、`macOS`、`iOS Release Generic` 三目标零错误零警告构建通过。

---

## 5. 非目标（本轮不做）

- 不实现胜率计算、Call / Fold 决策、倒计时计时器的业务逻辑。
- 不接入账号体系、StoreKit 付费、邮件/工单发送、`SKStoreReviewController`。
- 不将 `SettingsView` 从「统计」迁移到「我的」。

---

## 6. 验收标准

1. 底部 5 槽位按 `首页 / 战绩 / 大+ / 统计 / 我的` 展示，冷启动默认落在「首页」。
2. 首页「开一局」拉起 `SessionEditorView` 并正常保存；「胜率计算」「Call / Fold」「倒计时」点击进入占位页。
3. 中间大 `+` 在任意 Tab 点击均可拉起 `NewSettlementSheet`，创建完成后自动切换到「战绩 → 银行结算」并进入该局 `SettlementDetailView`；在 `1234` 模式下不写磁盘 JSON。
4. 战绩 Tab 顶部 Segment 切换「个人战绩 / 银行结算」，原有筛选、排序、详情、编辑、删除、复制功能全部正常。
5. 统计 Tab 顶部显示累计净资产卡片与走势曲线（随时间范围联动），无「最近战绩」，其余统计模块与右上角设置入口正常。
6. 我的 Tab 展示登录、付费、联系我们、给 App 评分 4 个入口，点击进入占位页。
7. 3 套单元测试（`AppLockTests`、`PokerLogicTests`、`SettlementTests`）及 iOS Simulator / macOS / iOS Release 构建全部通过。
