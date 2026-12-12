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

    private var sortedSessions: [PokerSession] {
        switch activeSortOption {
        case .dateDescending:
            return sessions.sorted { !SessionRecord.chronologicalComparator($0.record, $1.record) }
        case .profitDescending:
            return sessions.sorted {
                if $0.netProfit != $1.netProfit { return $0.netProfit > $1.netProfit }
                return !SessionRecord.chronologicalComparator($0.record, $1.record)
            }
        case .profitAscending:
            return sessions.sorted {
                if $0.netProfit != $1.netProfit { return $0.netProfit < $1.netProfit }
                return !SessionRecord.chronologicalComparator($0.record, $1.record)
            }
        }
    }

    private var groupedByMonth: [(monthKey: String, sessions: [PokerSession], totalProfit: Double)] {
        let grouped = Dictionary(grouping: sortedSessions) { $0.record.monthKey }
        return grouped.keys.sorted(by: >).map { key in
            let items = grouped[key] ?? []
            let total = items.reduce(0) { $0 + $1.netProfit }
            return (monthKey: key, sessions: items, totalProfit: total)
        }
    }

    var body: some View {
        if embeddedInHub {
            mainContent
        } else {
            NavigationStack {
                mainContent
                    .pokerPageNavigationBar(title: "战绩") {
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
                        subtitle: "点击上方按钮记下你的第一场对局记录。",
                        buttonTitle: "新增历史战绩",
                        action: onAddTap
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 20)
                }
                .background(PokerTheme.groupedBackground)
            } else {
                historyList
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

    private var historyList: some View {
        List {
            if activeSortOption == .dateDescending {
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
                    ForEach(sortedSessions) { session in
                        sessionNavigationRow(session)
                    }
                } header: {
                    Text("\(activeSortOption.rawValue) · 共 \(sortedSessions.count) 场")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .listSectionSpacing(12)
        .contentMargins(.top, embeddedInHub ? 4 : 10, for: .scrollContent)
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
}
