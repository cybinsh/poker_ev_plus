import SwiftUI
import SwiftData

struct HistoryView: View {
    let sessions: [PokerSession]
    let onAddTap: () -> Void
    let onEditSession: (PokerSession) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText: String = ""
    @State private var outcomeFilter: OutcomeFilter = .all
    @State private var selectedLocation: String? = nil
    @State private var selectedBlinds: String? = nil
    @State private var sortOption: HistorySortOption = .dateDescending
    @State private var sessionToDelete: PokerSession? = nil

    private var allRecords: [SessionRecord] {
        sessions.map(\.record)
    }

    private var availableLocations: [String] {
        PokerAnalyticsEngine.suggestedLocations(from: allRecords)
            .filter { loc in allRecords.contains { ($0.location.isEmpty ? "其他" : $0.location) == loc } }
    }

    private var availableBlinds: [String] {
        let unique = Set(allRecords.map(\.blinds).filter { !$0.isEmpty })
        return Array(unique).sorted()
    }

    private var isFiltering: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || outcomeFilter != .all
            || selectedLocation != nil
            || selectedBlinds != nil
    }

    private var filteredSessions: [PokerSession] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched = sessions.filter { session in
            let record = session.record
            guard outcomeFilter.matches(record.outcome) else { return false }

            if let loc = selectedLocation {
                let normalized = record.location.trimmingCharacters(in: .whitespacesAndNewlines)
                let effective = normalized.isEmpty ? "其他" : normalized
                if effective != loc { return false }
            }

            if let blinds = selectedBlinds, record.blinds != blinds {
                return false
            }

            if !query.isEmpty {
                let haystack = "\(record.location) \(record.blinds) \(record.notes) \(PokerFormatters.fullDate(record.date))".lowercased()
                if !haystack.contains(query) { return false }
            }

            return true
        }

        switch sortOption {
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
        NavigationStack {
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
            .navigationTitle("战绩")
            .searchable(text: $searchText, prompt: "搜索地点、盲注或备注")
            .toolbar {
                ToolbarItemGroup(placement: toolbarTrailingPlacement) {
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
    }

    private var toolbarTrailingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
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
            } else if sortOption == .dateDescending {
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
                    Text("\(sortOption.rawValue) · 共 \(filteredSessions.count) 场")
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
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(OutcomeFilter.allCases) { filter in
                    FilterChipView(
                        title: filter.rawValue,
                        isSelected: outcomeFilter == filter
                    ) {
                        outcomeFilter = filter
                    }
                }

                if !availableLocations.isEmpty {
                    Divider()
                        .frame(height: 18)
                        .padding(.horizontal, 2)

                    FilterChipView(
                        title: "全部地点",
                        isSelected: selectedLocation == nil
                    ) {
                        selectedLocation = nil
                    }

                    ForEach(availableLocations, id: \.self) { loc in
                        FilterChipView(
                            title: loc,
                            isSelected: selectedLocation == loc
                        ) {
                            selectedLocation = (selectedLocation == loc) ? nil : loc
                        }
                    }
                }

                if availableBlinds.count >= 2 {
                    Divider()
                        .frame(height: 18)
                        .padding(.horizontal, 2)

                    ForEach(availableBlinds, id: \.self) { blinds in
                        FilterChipView(
                            title: blinds,
                            isSelected: selectedBlinds == blinds
                        ) {
                            selectedBlinds = (selectedBlinds == blinds) ? nil : blinds
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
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

                Text("胜率 \(PokerFormatters.winRate(filteredMetrics.winRate)) · 时薪 \(PokerFormatters.signedHourly(filteredMetrics.hourlyRate))")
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
        selectedLocation = nil
        selectedBlinds = nil
    }
}
