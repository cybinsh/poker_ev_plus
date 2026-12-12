import SwiftUI
import SwiftData

struct HistoryView: View {
    let sessions: [PokerSession]
    let onAddTap: () -> Void
    let onEditSession: (PokerSession) -> Void
    private let externalSortOption: Binding<HistorySortOption>?
    let embeddedInHub: Bool

    init(
        sessions: [PokerSession],
        onAddTap: @escaping () -> Void,
        onEditSession: @escaping (PokerSession) -> Void,
        sortOption: Binding<HistorySortOption>? = nil,
        embeddedInHub: Bool = false
    ) {
        self.sessions = sessions
        self.onAddTap = onAddTap
        self.onEditSession = onEditSession
        self.externalSortOption = sortOption
        self.embeddedInHub = embeddedInHub
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText: String = ""
    @State private var outcomeFilter: OutcomeFilter = .all
    @State private var internalSortOption: HistorySortOption = .dateDescending
    @State private var sessionToDelete: PokerSession? = nil

    private var activeSortOption: HistorySortOption {
        externalSortOption?.wrappedValue ?? internalSortOption
    }

    private var sortOptionBinding: Binding<HistorySortOption> {
        externalSortOption ?? $internalSortOption
    }

    private var allRecords: [SessionRecord] {
        sessions.map(\.record)
    }

    private var isFiltering: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || outcomeFilter != .all
    }

    private var filteredSessions: [PokerSession] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched = sessions.filter { session in
            let record = session.record
            guard outcomeFilter.matches(record.outcome) else { return false }

            if !query.isEmpty {
                let haystack = "\(record.location) \(record.blinds) \(record.notes) \(PokerFormatters.fullDate(record.date))".lowercased()
                if !haystack.contains(query) { return false }
            }

            return true
        }

        switch activeSortOption {
        case .dateDescending:
            return matched.sorted { !SessionRecord.chronologicalComparator($0.record, $1.record) }
        case .profitDescending:
            return matched.sorted {
                if $0.netProfit != $1.netProfit { return $0.netProfit > $1.netProfit }
                return !SessionRecord.chronologicalComparator($0.record, $1.record)
            }
        case .profitAscending:
            return matched.sorted {
                if $0.netProfit != $1.netProfit { return $0.netProfit < $1.netProfit }
                return !SessionRecord.chronologicalComparator($0.record, $1.record)
            }
        }
    }

    private var groupedByMonth: [(monthKey: String, sessions: [PokerSession], totalProfit: Double)] {
        let grouped = Dictionary(grouping: filteredSessions) { $0.record.monthKey }
        return grouped.keys.sorted(by: >).map { key in
            let items = grouped[key] ?? []
            let total = items.reduce(0) { $0 + $1.netProfit }
            return (monthKey: key, sessions: items, totalProfit: total)
        }
    }

    private var filteredMetrics: OverviewMetrics {
        PokerAnalyticsEngine.overviewMetrics(for: filteredSessions.map(\.record))
    }

    var body: some View {
        if embeddedInHub {
            mainContent
        } else {
            NavigationStack {
                mainContent
                    .pokerPageNavigationBar(title: "大富翁 · 战绩") {
                        Menu {
                            Picker("排序方式", selection: sortOptionBinding) {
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

    private var historyList: some View {
        List {
            Section {
                filterBar
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                if isFiltering {
                    filteredSummaryBanner
                        .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }

            if filteredSessions.isEmpty {
                Section {
                    EmptyStateView(
                        title: "没有匹配的战绩",
                        subtitle: "试试调整筛选条件或清空搜索关键字。",
                        buttonTitle: "重置筛选",
                        action: resetFilters
                    )
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else if activeSortOption == .dateDescending {
                ForEach(groupedByMonth, id: \.monthKey) { group in
                    Section {
                        ForEach(group.sessions) { session in
                            sessionNavigationRow(session)
                        }
                    } header: {
                        HStack {
                            Text("\(PokerFormatters.monthTitle(group.monthKey)) · \(group.sessions.count) 场")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(PokerFormatters.signedCurrency(group.totalProfit))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(PokerTheme.profitColor(
                                    for: group.totalProfit,
                                    scheme: preferences.profitColorScheme,
                                    colorScheme: colorScheme
                                ))
                        }
                        .textCase(nil)
                    }
                }
            } else {
                Section {
                    ForEach(filteredSessions) { session in
                        sessionNavigationRow(session)
                    }
                } header: {
                    Text("\(activeSortOption.rawValue) · 共 \(filteredSessions.count) 场")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
    }

    private func sessionNavigationRow(_ session: PokerSession) -> some View {
        Group {
            if embeddedInHub {
                NavigationLink(value: RecordsRoute.session(session.id)) {
                    SessionRowView(record: session.record)
                        .padding(.vertical, 2)
                }
            } else {
                NavigationLink {
                    SessionDetailView(
                        session: session,
                        allRecords: allRecords,
                        onEdit: { onEditSession(session) }
                    )
                } label: {
                    SessionRowView(record: session.record)
                        .padding(.vertical, 2)
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                sessionToDelete = session
            } label: {
                Label("删除", systemImage: "trash")
            }

            Button {
                onEditSession(session)
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(OutcomeFilter.allCases) { filter in
                FilterChipView(
                    title: filter.rawValue,
                    isSelected: outcomeFilter == filter
                ) {
                    outcomeFilter = filter
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
    }

    private var filteredSummaryBanner: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("筛选 \(filteredMetrics.totalSessions) 场")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Text(PokerFormatters.signedCurrency(filteredMetrics.totalProfit))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(PokerTheme.profitColor(
                            for: filteredMetrics.totalProfit,
                            scheme: preferences.profitColorScheme,
                            colorScheme: colorScheme
                        ))
                }

                Text("胜率 \(PokerFormatters.winRate(filteredMetrics.winRate)) · 时均 \(PokerFormatters.signedHourly(filteredMetrics.hourlyRate))")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("重置") {
                PokerTheme.hapticSelection()
                resetFilters()
            }
            .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(PokerTheme.cardBackground)
        )
    }

    private func resetFilters() {
        searchText = ""
        outcomeFilter = .all
    }
}
