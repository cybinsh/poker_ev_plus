# Tab Restructure Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reorganize the app from 4 tabs (`概览 / 战绩 / 结算 / 统计`) into 5 bottom slots (`首页 / 战绩 / 大 + / 统计 / 我的`), merging Overview's net-profit hero & curve into Analytics, combining History & Settlement into a segmented Records hub, and scaffolding Home & Profile entry views.

**Architecture:** `ContentView` becomes the single coordinator for cross-tab state (selected tab, records segment, settlement navigation path, and modal sheets for new personal session vs new bank settlement). A shared `SettlementCreationHelper` centralizes settlement creation, suggestion extraction, and decoy-mode-safe disk persistence so both the center `+` button and the Settlement segment use identical logic. `RecordsHubView` owns a single `NavigationStack` wrapping embedded `HistoryView` and `SettlementView` content to prevent nested navigation stacks.

**Tech Stack:** SwiftUI, SwiftData, Charts, Xcode multiplatform target (`Poker.xcodeproj` with `PBXFileSystemSynchronizedRootGroup` — new `.swift` files under `Poker/` are automatically picked up by Xcode).

## Global Constraints

- Deployment targets: iOS `17.0` and macOS `14.0` (must build cleanly on iOS Simulator, macOS, and iOS Release Generic with zero Swift errors or warnings).
- Terminology: Monopoly board-game asset & bank settlement copy (`大富翁EV+`, `起始资产`, `终盘资产`, `银行结算`, `棋盘倍率`) — no gambling/cash poker wording.
- Privacy decoy mode (`appLock.isDecoyMode == true`, triggered by passcode `1234`): never write to or delete from `SettlementDiskStore` on disk.
- Non-goals for this plan: do not implement business logic for 胜率计算 / Call-Fold / 倒计时, login, StoreKit billing, contact email, or App Store rating; do not move `SettingsView` out of `AnalyticsView`.

---

### Task 1: Create Shared Placeholder View, `HomeView`, and `ProfileView`

**Files:**
- Create: `Poker/Views/Components/FeaturePlaceholderView.swift`
- Create: `Poker/Views/Home/HomeView.swift`
- Create: `Poker/Views/Profile/ProfileView.swift`

**Interfaces:**
- Consumes: `PokerTheme` (`groupedBackground`, `cardBackground`, `pokerCard()`, `hapticImpact()`, `hapticSelection()`), `View.pokerPageNavigationBar(title:onBackTap:trailing:)`
- Produces:
  - `FeaturePlaceholderView(title: String, subtitle: String, systemImage: String, tint: Color)`
  - `HomeView(onStartSessionTap: () -> Void)`
  - `ProfileView()`

- [ ] **Step 1: Create `Poker/Views/Components/FeaturePlaceholderView.swift`**

```swift
import SwiftUI

struct FeaturePlaceholderView: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(tint.opacity(0.14))
                        .frame(width: 72, height: 72)

                    Image(systemName: systemImage)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(spacing: 6) {
                    Text(title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                Text("功能开发中，敬请期待")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(tint.opacity(0.12))
                    )
            }
            .frame(maxWidth: .infinity)
            .pokerCard(padding: 28)
            .padding(.horizontal, 16)
            .padding(.top, 24)
        }
        .background(PokerTheme.groupedBackground)
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
```

- [ ] **Step 2: Create `Poker/Views/Home/HomeView.swift`**

```swift
import SwiftUI

private struct HomeToolItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
}

struct HomeView: View {
    let onStartSessionTap: () -> Void

    private let toolItems: [HomeToolItem] = [
        HomeToolItem(
            id: "equity",
            title: "胜率计算",
            subtitle: "翻前 / 翻后模拟",
            systemImage: "desktopcomputer",
            tint: .orange
        ),
        HomeToolItem(
            id: "call_fold",
            title: "Call / Fold",
            subtitle: "关键决策参考",
            systemImage: "sparkles",
            tint: .purple
        ),
        HomeToolItem(
            id: "timer",
            title: "倒计时",
            subtitle: "回合 / 行动计时",
            systemImage: "timer",
            tint: .red
        )
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    startGameCard
                    toolsSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(PokerTheme.groupedBackground)
            .pokerPageNavigationBar(title: "大富翁EV+") {
                EmptyView()
            }
        }
    }

    private var startGameCard: some View {
        Button {
            PokerTheme.hapticImpact()
            onStartSessionTap()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.green.opacity(0.14))
                        .frame(width: 56, height: 56)

                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.green)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("开一局")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("快速记录个人大富翁对局与净资产变化")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .pokerCard(padding: 18)
        }
        .buttonStyle(.plain)
    }

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("实用工具")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(toolItems) { item in
                    NavigationLink {
                        FeaturePlaceholderView(
                            title: item.title,
                            subtitle: item.subtitle,
                            systemImage: item.systemImage,
                            tint: item.tint
                        )
                    } label: {
                        VStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(item.tint.opacity(0.14))
                                    .frame(width: 48, height: 48)

                                Image(systemName: item.systemImage)
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(item.tint)
                            }

                            VStack(spacing: 3) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)

                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .pokerCard(padding: 18)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
```

- [ ] **Step 3: Create `Poker/Views/Profile/ProfileView.swift`**

```swift
import SwiftUI

struct ProfileView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "登录 / 注册",
                            subtitle: "登录后可同步个人战绩与多端大富翁数据。",
                            systemImage: "person.crop.circle.fill",
                            tint: .accentColor
                        )
                    } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(Color.accentColor.opacity(0.14))
                                    .frame(width: 52, height: 52)

                                Image(systemName: "person.fill")
                                    .font(.title2.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("点击登录")
                                    .font(.headline)
                                    .foregroundStyle(.primary)

                                Text("登录后同步云端战绩与偏好设置")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }

                Section {
                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "升级 Pro 会员",
                            subtitle: "解锁高级胜率模拟、更多实用工具与专属统计。",
                            systemImage: "crown.fill",
                            tint: .orange
                        )
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("升级 Pro 会员")
                                    .foregroundStyle(.primary)
                                Text("解锁高级统计与实用工具")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "crown.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                } header: {
                    Text("会员服务")
                }

                Section {
                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "联系我们",
                            subtitle: "遇到问题或有新功能想法，欢迎随时向我们反馈。",
                            systemImage: "envelope.fill",
                            tint: .blue
                        )
                    } label: {
                        Label("联系我们", systemImage: "envelope")
                    }

                    NavigationLink {
                        FeaturePlaceholderView(
                            title: "给 App 评分",
                            subtitle: "喜欢大富翁EV+的话，欢迎在 App Store 给我们留下好评。",
                            systemImage: "star.fill",
                            tint: .yellow
                        )
                    } label: {
                        Label("给 App 评分", systemImage: "star")
                    }
                } header: {
                    Text("支持与反馈")
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
            .pokerPageNavigationBar(title: "我的") {
                EmptyView()
            }
        }
    }
}
```

- [ ] **Step 4: Build verify Task 1 on iOS Simulator and macOS**

Run:
```bash
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=iOS Simulator,id=BA29D47B-8E64-48A6-9D95-46CC13A4A41B' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=macOS' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
```
Expected: Both print `** BUILD SUCCEEDED **` with zero Swift errors or warnings.

- [ ] **Step 5: Commit Task 1**

```bash
git add Poker/Views/Components/FeaturePlaceholderView.swift Poker/Views/Home/HomeView.swift Poker/Views/Profile/ProfileView.swift
git commit -m "feat: scaffold HomeView, ProfileView, and shared FeaturePlaceholderView"
```

---

### Task 2: Extract Shared `SettlementCreationHelper`, Make `HistoryView`/`SettlementView` Embeddable, and Build `RecordsHubView`

**Files:**
- Create: `Poker/Services/SettlementCreationHelper.swift`
- Modify: `Poker/Views/History/HistoryView.swift`
- Modify: `Poker/Views/Settlement/SettlementView.swift`
- Create: `Poker/Views/Records/RecordsHubView.swift`

**Interfaces:**
- Consumes: `PokerSession`, `GameSettlement`, `SettlementPlayer`, `SelectablePlayerCandidate`, `SettlementDiskStore`, `AppLockManager`, `HistorySortOption`
- Produces:
  - `SettlementCreationHelper.suggestedLocations(from:)`
  - `SettlementCreationHelper.suggestedBlinds(from:)`
  - `SettlementCreationHelper.lastGamePlayerCandidates(from:)`
  - `SettlementCreationHelper.otherHistoricalPlayerCandidates(from:)`
  - `SettlementCreationHelper.saveAndPersist(_:context:isDecoyMode:)`
  - `SettlementCreationHelper.createSettlement(date:location:blinds:defaultBuyIn:durationHours:initialPlayers:context:isDecoyMode:) -> GameSettlement`
  - `SettlementCreationHelper.deleteSettlement(_:context:isDecoyMode:)`
  - `enum RecordsSegment: String, CaseIterable, Identifiable { case personal, settlement }`
  - `RecordsHubView(sessions:settlements:segment:navigationPath:pendingSettlement:onAddSessionTap:onEditSession:onRequestNewSettlement:)`

- [ ] **Step 1: Create `Poker/Services/SettlementCreationHelper.swift`**

```swift
import Foundation
import SwiftData

@MainActor
enum SettlementCreationHelper {
    static func suggestedLocations(from settlements: [GameSettlement]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for table in settlements {
            let trimmed = table.location.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            result.append(trimmed)
        }
        return result
    }

    static func suggestedBlinds(from sessions: [PokerSession]) -> [String] {
        PokerAnalyticsEngine.suggestedBlinds(from: sessions.map(\.record))
    }

    static func lastGamePlayerCandidates(from settlements: [GameSettlement]) -> [SelectablePlayerCandidate] {
        guard let latest = settlements.first else { return [] }
        var seen: Set<String> = []
        var result: [SelectablePlayerCandidate] = []
        for player in latest.sortedPlayers {
            let trimmed = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            result.append(SelectablePlayerCandidate(name: trimmed, isMe: player.isMe))
        }
        return result
    }

    static func otherHistoricalPlayerCandidates(from settlements: [GameSettlement]) -> [SelectablePlayerCandidate] {
        let lastNames = Set(lastGamePlayerCandidates(from: settlements).map(\.name))
        var counts: [String: Int] = [:]
        var isMeMap: [String: Bool] = [:]

        for table in settlements.dropFirst() {
            for player in table.sortedPlayers {
                let trimmed = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !lastNames.contains(trimmed) else { continue }
                counts[trimmed, default: 0] += 1
                if player.isMe { isMeMap[trimmed] = true }
            }
        }

        return counts.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            return $0.key < $1.key
        }.map { name, _ in
            SelectablePlayerCandidate(name: name, isMe: isMeMap[name] ?? false)
        }
    }

    static func saveAndPersist(
        _ settlement: GameSettlement,
        context: ModelContext,
        isDecoyMode: Bool
    ) {
        try? context.save()
        guard !isDecoyMode else { return }
        let snapshot = SettlementDiskStore.buildSnapshot(
            id: settlement.id,
            date: settlement.date,
            location: settlement.location,
            blinds: settlement.blinds,
            defaultBuyIn: settlement.defaultBuyIn,
            durationHours: settlement.durationHours,
            syncedSessionID: settlement.syncedSessionID,
            players: settlement.playerRecords
        )
        _ = try? SettlementDiskStore.save(snapshot: snapshot)
    }

    @discardableResult
    static func createSettlement(
        date: Date,
        location: String,
        blinds: String,
        defaultBuyIn: Double,
        durationHours: Double,
        initialPlayers: [SelectablePlayerCandidate],
        context: ModelContext,
        isDecoyMode: Bool
    ) -> GameSettlement {
        let newTable = GameSettlement(
            date: date,
            createdAt: Date(),
            location: location,
            blinds: blinds,
            defaultBuyIn: defaultBuyIn,
            durationHours: durationHours
        )
        context.insert(newTable)

        var hasAssignedMe = false
        for (index, candidate) in initialPlayers.enumerated() {
            let markAsMe = candidate.isMe && !hasAssignedMe
            if markAsMe { hasAssignedMe = true }

            let player = SettlementPlayer(
                name: candidate.name,
                buyIn: defaultBuyIn,
                cashOut: defaultBuyIn,
                adjustment: 0,
                isMe: markAsMe,
                orderIndex: index
            )
            player.settlement = newTable
            newTable.players.append(player)
            context.insert(player)
        }

        saveAndPersist(newTable, context: context, isDecoyMode: isDecoyMode)
        return newTable
    }

    static func deleteSettlement(
        _ settlement: GameSettlement,
        context: ModelContext,
        isDecoyMode: Bool
    ) {
        let deletedID = settlement.id
        context.delete(settlement)
        try? context.save()
        if !isDecoyMode {
            SettlementDiskStore.delete(id: deletedID)
        }
    }
}
```

- [ ] **Step 2: Update `Poker/Views/History/HistoryView.swift` to accept external `sortOption` binding and `embeddedInHub: Bool = false`**

Replace lines 4-130 of `Poker/Views/History/HistoryView.swift` so that:
- `sortOption` can be bound from `RecordsHubView` (defaulting to a local `@State` or passing `@Binding var sortOption: HistorySortOption`), keeping existing behavior intact.
- When `embeddedInHub == true`, `HistoryView` renders its content + `.searchable` + delete `.alert` directly without wrapping in a second `NavigationStack` or attaching a duplicate `.pokerPageNavigationBar`.

Specifically, update `HistoryView` header and `body`:
```swift
struct HistoryView: View {
    let sessions: [PokerSession]
    let onAddTap: () -> Void
    let onEditSession: (PokerSession) -> Void
    @Binding var sortOption: HistorySortOption
    let embeddedInHub: Bool

    init(
        sessions: [PokerSession],
        onAddTap: @escaping () -> Void,
        onEditSession: @escaping (PokerSession) -> Void,
        sortOption: Binding<HistorySortOption> = .constant(.dateDescending),
        embeddedInHub: Bool = false
    ) {
        self.sessions = sessions
        self.onAddTap = onAddTap
        self.onEditSession = onEditSession
        self._sortOption = sortOption
        self.embeddedInHub = embeddedInHub
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText: String = ""
    @State private var outcomeFilter: OutcomeFilter = .all
    @State private var sessionToDelete: PokerSession? = nil
```
And split `body` into:
```swift
    var body: some View {
        if embeddedInHub {
            mainContent
        } else {
            NavigationStack {
                mainContent
                    .pokerPageNavigationBar(title: "大富翁 · 战绩") {
                        Menu {
                            Picker("排序方式", selection: $sortOption) {
                                ForEach(HistorySortOption.allCases) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down.circle")
                        }
                        .accessibilityLabel("排序")

                        Button {
                            PokerTheme.hapticImpact()
                            onAddTap()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                        }
                        .accessibilityLabel("新增战绩")
                    }
            }
        }
    }

    private var mainContent: some View {
        Group {
            if sessions.isEmpty {
                ScrollView {
                    EmptyStateView(
                        title: "暂无历史战绩",
                        subtitle: "点击右上角 + 记下你的第一场对局记录。",
                        buttonTitle: "新增战绩",
                        action: onAddTap
                    )
                    .padding(16)
                }
                .background(PokerTheme.groupedBackground)
            } else {
                historyList
            }
        }
        .searchable(text: $searchText, prompt: "搜索地点、棋盘倍率或备注")
        .alert(
            "确认删除这条战绩？",
            isPresented: Binding(
                get: { sessionToDelete != nil },
                set: { if !$0 { sessionToDelete = nil } }
            ),
            presenting: sessionToDelete
        ) { session in
            Button("删除", role: .destructive) {
                modelContext.delete(session)
                try? modelContext.save()
                sessionToDelete = nil
            }
            Button("取消", role: .cancel) {
                sessionToDelete = nil
            }
        } message: { session in
            Text("\(PokerFormatters.fullDate(session.date)) · \(session.location)（\(PokerFormatters.signedCurrency(session.netProfit))）删除后无法撤销。")
        }
    }
```

- [ ] **Step 3: Update `Poker/Views/Settlement/SettlementView.swift` to use `SettlementCreationHelper` and expose `SettlementListContentView` for embedding in `RecordsHubView`**

Refactor `SettlementView.swift` so that:
- `SettlementListContentView` accepts:
  - `sessions: [PokerSession]`
  - `settlements: [GameSettlement]`
  - `onRequestNewSettlement: () -> Void`
  - `onDuplicateSettlement: (GameSettlement) -> Void`
  - `onDeleteSettlement: (GameSettlement) -> Void`
- Renders `emptyHistoryView` / `historyListView` + delete confirmation `.alert`, using the exact existing row, status pill, swipe actions, and duplicate button.
- Keep `SettlementView` as a thin wrapper around `SettlementListContentView` (using `SettlementCreationHelper`) so previews or standalone usage still compile cleanly.

- [ ] **Step 4: Create `Poker/Views/Records/RecordsHubView.swift`**

```swift
import SwiftUI
import SwiftData

enum RecordsSegment: String, CaseIterable, Identifiable {
    case personal = "个人战绩"
    case settlement = "银行结算"

    var id: String { rawValue }
}

struct RecordsHubView: View {
    let sessions: [PokerSession]
    let settlements: [GameSettlement]
    @Binding var segment: RecordsSegment
    @Binding var settlementNavigationPath: [UUID]
    @Binding var pendingSettlement: GameSettlement?
    let onAddSessionTap: () -> Void
    let onEditSession: (PokerSession) -> Void
    let onRequestNewSettlement: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock

    @State private var historySortOption: HistorySortOption = .dateDescending

    private var suggestedLocations: [String] {
        SettlementCreationHelper.suggestedLocations(from: settlements)
    }

    private var suggestedBlinds: [String] {
        SettlementCreationHelper.suggestedBlinds(from: sessions)
    }

    private var lastGamePlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.lastGamePlayerCandidates(from: settlements)
    }

    private var otherHistoricalPlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.otherHistoricalPlayerCandidates(from: settlements)
    }

    var body: some View {
        NavigationStack(path: $settlementNavigationPath) {
            VStack(spacing: 0) {
                Picker("战绩分类", selection: $segment) {
                    ForEach(RecordsSegment.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(PokerTheme.groupedBackground)
                .onChange(of: segment) { _, _ in
                    PokerTheme.hapticSelection()
                }

                Group {
                    switch segment {
                    case .personal:
                        HistoryView(
                            sessions: sessions,
                            onAddTap: onAddSessionTap,
                            onEditSession: onEditSession,
                            sortOption: $historySortOption,
                            embeddedInHub: true
                        )
                    case .settlement:
                        SettlementListContentView(
                            settlements: settlements,
                            onRequestNewSettlement: onRequestNewSettlement,
                            onDuplicateSettlement: duplicateSettlement,
                            onDeleteSettlement: deleteSettlement
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(PokerTheme.groupedBackground)
            .pokerPageNavigationBar(title: "大富翁 · 战绩") {
                if segment == .personal {
                    Menu {
                        Picker("排序方式", selection: $historySortOption) {
                            ForEach(HistorySortOption.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down.circle")
                    }
                    .accessibilityLabel("排序")

                    Button {
                        PokerTheme.hapticImpact()
                        onAddSessionTap()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("新增战绩")
                } else {
                    Button {
                        PokerTheme.hapticImpact()
                        onRequestNewSettlement()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("新建大富翁结算")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let target = resolveSettlement(id: id) {
                    SettlementDetailView(
                        settlement: target,
                        sessions: sessions,
                        suggestedLocations: suggestedLocations,
                        suggestedBlinds: suggestedBlinds,
                        lastGamePlayerCandidates: lastGamePlayerCandidates,
                        otherHistoricalPlayerCandidates: otherHistoricalPlayerCandidates,
                        onSaveAndPersist: { settlement in
                            SettlementCreationHelper.saveAndPersist(
                                settlement,
                                context: modelContext,
                                isDecoyMode: appLock.isDecoyMode
                            )
                        },
                        onDeleteSettlement: { settlement in
                            deleteSettlement(settlement)
                        }
                    )
                } else {
                    EmptyStateView(
                        title: "该对局已删除",
                        subtitle: "请返回银行结算列表查看其他对局。"
                    )
                    .padding(16)
                    .background(PokerTheme.groupedBackground)
                }
            }
        }
    }

    private func resolveSettlement(id: UUID) -> GameSettlement? {
        if let found = settlements.first(where: { $0.id == id }) {
            return found
        }
        if let pending = pendingSettlement, pending.id == id {
            return pending
        }
        return nil
    }

    private func duplicateSettlement(_ source: GameSettlement) {
        let candidates = source.sortedPlayers.map {
            SelectablePlayerCandidate(name: $0.name, isMe: $0.isMe)
        }
        let created = SettlementCreationHelper.createSettlement(
            date: Date(),
            location: source.location,
            blinds: source.blinds,
            defaultBuyIn: source.defaultBuyIn,
            durationHours: source.durationHours,
            initialPlayers: candidates,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
        pendingSettlement = created
        settlementNavigationPath = [created.id]
    }

    private func deleteSettlement(_ settlement: GameSettlement) {
        let deletedID = settlement.id
        settlementNavigationPath.removeAll { $0 == deletedID }
        if pendingSettlement?.id == deletedID {
            pendingSettlement = nil
        }
        SettlementCreationHelper.deleteSettlement(
            settlement,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
    }
}
```

- [ ] **Step 5: Build verify Task 2 on iOS Simulator and macOS**

Run:
```bash
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=iOS Simulator,id=BA29D47B-8E64-48A6-9D95-46CC13A4A41B' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=macOS' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
```
Expected: Both print `** BUILD SUCCEEDED **`.

- [ ] **Step 6: Commit Task 2**

```bash
git add Poker/Services/SettlementCreationHelper.swift Poker/Views/History/HistoryView.swift Poker/Views/Settlement/SettlementView.swift Poker/Views/Records/RecordsHubView.swift
git commit -m "feat: add RecordsHubView fusing personal history and bank settlements via segment"
```

---

### Task 3: Merge Overview Hero & Cumulative Curve into `AnalyticsView` and Remove `OverviewView.swift`

**Files:**
- Modify: `Poker/Views/Analytics/AnalyticsView.swift`
- Delete: `Poker/Views/Overview/OverviewView.swift` (keep `Poker/Views/Overview/CumulativeProfitChartCard.swift`)

**Interfaces:**
- Consumes: `CumulativeProfitChartCard(records:)`, `OverviewMetrics`, `PokerAnalyticsEngine`, `PokerTheme`, `PokerFormatters`
- Produces: Merged `AnalyticsView(sessions:onSettingsTap:onAddTap:)` containing hero card + cumulative profit chart + existing analytics sections (no recent sessions list)

- [ ] **Step 1: Update `Poker/Views/Analytics/AnalyticsView.swift`**

Insert `overviewHeroCard` and `CumulativeProfitChartCard(records: scopedRecords)` right before `efficiencySection` inside `AnalyticsView.body` when `!scopedRecords.isEmpty`:
```swift
                        } else {
                            overviewHeroCard
                            CumulativeProfitChartCard(records: scopedRecords)
                            efficiencySection
                            extremesSection
                            advancedInsightsSection
                            MonthlyProfitChartCard(summaries: monthlySummaries)
                            MonthlySummaryTableCard(summaries: monthlySummaries, totalMetrics: metrics)
                            LocationBreakdownCard(summaries: locationSummaries)
                            BlindsBreakdownCard(summaries: blindsSummaries)
                        }
```
Add `overviewHeroCard` and `heroMiniMetric(...)` helper to `AnalyticsView` (ported directly from `OverviewView.swift`, bound to `metrics` so it tracks `timeRange` dynamically):
```swift
    private var overviewHeroCard: some View {
        let profitColor = PokerTheme.profitColor(
            for: metrics.totalProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text("累计净资产")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(metrics.totalSessions) 场 · \(PokerFormatters.hours(metrics.totalHours))")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(PokerTheme.tertiaryBackground)
                    )
            }

            Text(PokerFormatters.signedCurrency(metrics.totalProfit))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(profitColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Divider()

            HStack(spacing: 0) {
                heroMiniMetric(
                    title: "时均净值",
                    value: PokerFormatters.signedHourly(metrics.hourlyRate),
                    color: PokerTheme.profitColor(
                        for: metrics.hourlyRate,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )

                Divider()
                    .frame(height: 32)

                heroMiniMetric(
                    title: "胜率",
                    value: PokerFormatters.winRate(metrics.winRate),
                    subtitle: "\(metrics.winningSessions)胜\(metrics.losingSessions)负\(metrics.breakevenSessions > 0 ? "\(metrics.breakevenSessions)平" : "")",
                    color: .primary
                )

                Divider()
                    .frame(height: 32)

                heroMiniMetric(
                    title: "场均资产",
                    value: PokerFormatters.signedCurrency(metrics.averageProfitPerSession, forceOneDecimal: true),
                    color: PokerTheme.profitColor(
                        for: metrics.averageProfitPerSession,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )
            }
        }
        .pokerCard(padding: 18)
    }

    private func heroMiniMetric(
        title: String,
        value: String,
        subtitle: String? = nil,
        color: Color
    ) -> some View {
        VStack(alignment: .center, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }
```

- [ ] **Step 2: Delete `Poker/Views/Overview/OverviewView.swift` (after wiring `ContentView` in Task 4, or temporarily check no callers remain — note `ContentView` still references `OverviewView` until Task 4, so delete `OverviewView.swift` together with `ContentView.swift` update in Task 4!)**

Wait: keep the repo compilable after EVERY single commit! So in Task 3, we ONLY edit `AnalyticsView.swift` and verify build + commit; then in Task 4, we update `ContentView.swift` AND delete `OverviewView.swift` in the same atomic commit!

- [ ] **Step 3: Build verify Task 3 on iOS Simulator and macOS**

Run:
```bash
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=iOS Simulator,id=BA29D47B-8E64-48A6-9D95-46CC13A4A41B' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=macOS' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
```
Expected: Both print `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Commit Task 3**

```bash
git add Poker/Views/Analytics/AnalyticsView.swift
git commit -m "feat: merge overview net asset hero and cumulative curve into AnalyticsView"
```

---

### Task 4: Rewire `ContentView` to 5-Slot TabBar with Center Big `+` and Remove `OverviewView.swift`

**Files:**
- Modify: `Poker/ContentView.swift`
- Delete: `Poker/Views/Overview/OverviewView.swift`

**Interfaces:**
- Consumes: `HomeView`, `RecordsHubView`, `RecordsSegment`, `AnalyticsView`, `ProfileView`, `SessionEditorView`, `NewSettlementSheet`, `SettingsView`, `SettlementCreationHelper`, `AppLockManager`
- Produces: Complete 5-slot root navigation (`首页 / 战绩 / 大 + / 统计 / 我的`)

- [ ] **Step 1: Replace `Poker/ContentView.swift`**

```swift
import SwiftUI
import SwiftData

private enum AppTab: Hashable {
    case home
    case records
    case createSettlement
    case analytics
    case profile
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock
    @Query(sort: \PokerSession.date, order: .reverse) private var sessions: [PokerSession]
    @Query(sort: \GameSettlement.createdAt, order: .reverse) private var settlements: [GameSettlement]

    @State private var selectedTab: AppTab = .home
    @State private var lastNonActionTab: AppTab = .home
    @State private var recordsSegment: RecordsSegment = .personal
    @State private var settlementNavigationPath: [UUID] = []
    @State private var pendingSettlement: GameSettlement? = nil

    @State private var showAddSession: Bool = false
    @State private var editingSession: PokerSession? = nil
    @State private var showNewSettlement: Bool = false
    @State private var showSettings: Bool = false

    private var records: [SessionRecord] {
        sessions.map(\.record)
    }

    private var suggestedSessionLocations: [String] {
        PokerAnalyticsEngine.suggestedLocations(from: records)
    }

    private var suggestedBlinds: [String] {
        PokerAnalyticsEngine.suggestedBlinds(from: records)
    }

    private var suggestedSettlementLocations: [String] {
        SettlementCreationHelper.suggestedLocations(from: settlements)
    }

    private var lastGamePlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.lastGamePlayerCandidates(from: settlements)
    }

    private var otherHistoricalPlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.otherHistoricalPlayerCandidates(from: settlements)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeView(onStartSessionTap: { showAddSession = true })
                    .tabItem {
                        Label("首页", systemImage: "square.grid.2x2")
                    }
                    .tag(AppTab.home)

                RecordsHubView(
                    sessions: sessions,
                    settlements: settlements,
                    segment: $recordsSegment,
                    settlementNavigationPath: $settlementNavigationPath,
                    pendingSettlement: $pendingSettlement,
                    onAddSessionTap: { showAddSession = true },
                    onEditSession: { session in editingSession = session },
                    onRequestNewSettlement: { showNewSettlement = true }
                )
                .tabItem {
                    Label("战绩", systemImage: "list.bullet.rectangle")
                }
                .tag(AppTab.records)

                Color.clear
                    .tabItem {
                        #if os(iOS)
                        Text("")
                        #else
                        Label("新建结算", systemImage: "plus.circle.fill")
                        #endif
                    }
                    .tag(AppTab.createSettlement)

                AnalyticsView(
                    sessions: sessions,
                    onSettingsTap: { showSettings = true },
                    onAddTap: { showAddSession = true }
                )
                .tabItem {
                    Label("统计", systemImage: "chart.bar.xaxis")
                }
                .tag(AppTab.analytics)

                ProfileView()
                    .tabItem {
                        Label("我的", systemImage: "person")
                    }
                    .tag(AppTab.profile)
            }

            #if os(iOS)
            centerCreateButton
            #endif
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .createSettlement {
                selectedTab = lastNonActionTab
                PokerTheme.hapticImpact()
                showNewSettlement = true
            } else {
                lastNonActionTab = newTab
            }
        }
        .sheet(isPresented: $showAddSession) {
            SessionEditorView(
                existingSession: nil,
                suggestedLocations: suggestedSessionLocations,
                suggestedBlinds: suggestedBlinds
            )
        }
        .sheet(item: $editingSession) { session in
            SessionEditorView(
                existingSession: session,
                suggestedLocations: suggestedSessionLocations,
                suggestedBlinds: suggestedBlinds
            )
        }
        .sheet(isPresented: $showNewSettlement) {
            NewSettlementSheet(
                existingSettlement: nil,
                suggestedLocations: suggestedSettlementLocations,
                suggestedBlinds: suggestedBlinds,
                lastGamePlayers: lastGamePlayerCandidates,
                otherHistoricalPlayers: otherHistoricalPlayerCandidates
            ) { date, location, blinds, defaultBuyIn, durationHours, initialPlayers in
                let created = SettlementCreationHelper.createSettlement(
                    date: date,
                    location: location,
                    blinds: blinds,
                    defaultBuyIn: defaultBuyIn,
                    durationHours: durationHours,
                    initialPlayers: initialPlayers,
                    context: modelContext,
                    isDecoyMode: appLock.isDecoyMode
                )
                pendingSettlement = created
                recordsSegment = .settlement
                settlementNavigationPath = [created.id]
                selectedTab = .records
                lastNonActionTab = .records
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(sessions: sessions)
        }
    }

    #if os(iOS)
    private var centerCreateButton: some View {
        Button {
            PokerTheme.hapticImpact()
            showNewSettlement = true
        } label: {
            ZStack {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 54, height: 54)
                    .shadow(color: Color.accentColor.opacity(0.32), radius: 8, x: 0, y: 4)

                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("新建银行结算")
        .padding(.bottom, 6)
    }
    #endif
}

#Preview {
    ContentView()
        .environment(AppPreferences())
        .environment(AppLockManager())
        .modelContainer(for: [PokerSession.self, GameSettlement.self, SettlementPlayer.self], inMemory: true)
}
```

- [ ] **Step 2: Delete unused `Poker/Views/Overview/OverviewView.swift`**

Remove `Poker/Views/Overview/OverviewView.swift` (keep `Poker/Views/Overview/CumulativeProfitChartCard.swift`).

- [ ] **Step 3: Build verify Task 4 on iOS Simulator, macOS, and iOS Release Generic**

Run:
```bash
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=iOS Simulator,id=BA29D47B-8E64-48A6-9D95-46CC13A4A41B' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=macOS' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
xcodebuild -project Poker.xcodeproj -scheme Poker -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
```
Expected: All three print `** BUILD SUCCEEDED **` with zero Swift errors or warnings.

- [ ] **Step 4: Commit Task 4**

```bash
git add Poker/ContentView.swift Poker/Views/Overview/OverviewView.swift
git commit -m "feat: switch ContentView to 5-slot tab layout with center + settlement button and remove OverviewView"
```

---

### Task 5: Full Regression Suite & Spec Acceptance Verification

**Files:**
- Verify all modified/created files against `docs/superpowers/specs/2026-12-12-tab-restructure-design.md`

- [ ] **Step 1: Run all 3 standalone Swift unit test suites**

Run:
```bash
xcrun swiftc -parse-as-library Poker/Services/AppLockManager.swift Tests/AppLockTests.swift -o /tmp/applock_tests && /tmp/applock_tests
xcrun swiftc -parse-as-library Poker/Models/AnalyticsModels.swift Poker/Services/InitialSeedData.swift Poker/Services/PokerAnalyticsEngine.swift Poker/Services/PokerFormatters.swift Poker/Services/CSVExporter.swift Tests/PokerLogicTests.swift -o /tmp/poker_tests && /tmp/poker_tests
xcrun swiftc -parse-as-library Poker/Models/AnalyticsModels.swift Poker/Models/SettlementModels.swift Poker/Services/PokerFormatters.swift Poker/Services/SettlementEngine.swift Poker/Services/SettlementDiskStore.swift Tests/SettlementTests.swift -o /tmp/settlement_tests && /tmp/settlement_tests
```
Expected:
- `All AppLock tests passed!`
- `All JSON + analytics logic tests passed!`
- `All settlement engine + disk store tests passed!`

- [ ] **Step 2: Run full iOS Simulator, macOS, and iOS Release Generic builds and check `git status` & `git log`**

Run:
```bash
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=iOS Simulator,id=BA29D47B-8E64-48A6-9D95-46CC13A4A41B' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
xcodebuild -project Poker.xcodeproj -scheme Poker -destination 'platform=macOS' build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
xcodebuild -project Poker.xcodeproj -scheme Poker -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "error:|warning:|BUILD SUCCEEDED|BUILD FAILED"
git status -s && git log -n 6 --oneline --decorate
```
Expected: All builds succeed cleanly and working tree has no untracked leftovers.
