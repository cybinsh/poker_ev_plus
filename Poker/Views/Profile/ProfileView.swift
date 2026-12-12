import SwiftUI
import SwiftData

struct ProfileView: View {
    let sessions: [PokerSession]

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock
    @Environment(\.colorScheme) private var colorScheme

    @State private var showResetConfirmation: Bool = false
    @State private var exportFileURL: URL? = nil
    @State private var statusBanner: String? = nil
    @State private var passcodeSheetMode: PasscodeSheetMode? = nil

    private let durationOptions: [Double] = [2, 3, 4, 5, 6]
    private let blindOptions: [String] = ["1/2", "2/4", "2/5", "5/10"]

    var body: some View {
        @Bindable var prefs = preferences
        @Bindable var lock = appLock

        NavigationStack {
            List {
                accountAndMembershipSection
                securitySection(lock: $lock)
                preferencesSection(prefs: $prefs)
                dataManagementSection
                supportSection
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
            .pokerPageNavigationBar(title: "我的") {
                EmptyView()
            }
            .sheet(item: $passcodeSheetMode) { mode in
                PasscodeSetupSheet(mode: mode) { message in
                    statusBanner = message
                }
            }
            .onAppear {
                prepareCSVExport()
            }
            .onChange(of: sessions.map(\.record)) { _, _ in
                prepareCSVExport()
            }
            .alert("确认导入内置 28 条历史战绩？", isPresented: $showResetConfirmation) {
                Button("导入", role: .destructive) {
                    do {
                        try InitialSeedData.resetToInitialData(context: modelContext)
                        statusBanner = "已导入内置 28 条历史战绩。"
                        prepareCSVExport()
                        PokerTheme.hapticImpact()
                    } catch {
                        statusBanner = "导入失败：\(error.localizedDescription)"
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("当前所有个人战绩将被替换为内置的 28 场历史记录，请确认。")
            }
        }
    }

    // MARK: - 1. 账号与会员

    private var accountAndMembershipSection: some View {
        Section {
            NavigationLink {
                FeaturePlaceholderView(
                    title: "登录 / 注册",
                    subtitle: "登录后可同步个人战绩与多端数据。",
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
            Text("账号与会员")
        }
    }

    // MARK: - 2. 安全与隐私

    private func securitySection(lock: Bindable<AppLockManager>) -> some View {
        Section {
            if appLock.isPasscodeEnabled {
                HStack {
                    Label("开屏密码", systemImage: "lock.fill")
                    Spacer()
                    Text("已开启")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                }

                if appLock.supportsBiometrics {
                    Toggle(isOn: lock.isBiometricsEnabled) {
                        Label("使用 \(appLock.biometryTitle) 解锁", systemImage: appLock.biometrySystemImage)
                    }
                }

                Button {
                    passcodeSheetMode = .change
                } label: {
                    Label("修改开屏密码", systemImage: "key.fill")
                }

                Button {
                    PokerTheme.hapticImpact()
                    appLock.lockIfNeeded()
                } label: {
                    Label("立即锁定", systemImage: "lock.rotation")
                }

                Button(role: .destructive) {
                    passcodeSheetMode = .disable
                } label: {
                    Label("关闭开屏密码", systemImage: "lock.open")
                }
            } else {
                Button {
                    passcodeSheetMode = .enable
                } label: {
                    Label("开启 4 位开屏密码", systemImage: "lock.badge.plus")
                }
            }
        } header: {
            Text("安全与隐私")
        } footer: {
            Text("开启后，每次打开 App 或从后台切回都需要验证密码，并在多任务切换视图中自动遮蔽隐私内容。")
        }
    }

    // MARK: - 3. 偏好设置

    private func preferencesSection(prefs: Bindable<AppPreferences>) -> some View {
        Section {
            Picker("外观模式", selection: prefs.appearanceMode) {
                ForEach(AppAppearanceMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }

            Picker("积分配色", selection: prefs.profitColorScheme) {
                ForEach(ProfitColorScheme.allCases) { scheme in
                    Text(scheme.title).tag(scheme)
                }
            }

            HStack {
                Text("配色预览")
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 10) {
                    previewBadge(
                        text: "+1,520",
                        color: PokerTheme.positiveColor(
                            scheme: preferences.profitColorScheme,
                            colorScheme: colorScheme
                        )
                    )
                    previewBadge(
                        text: "-1,000",
                        color: PokerTheme.negativeColor(
                            scheme: preferences.profitColorScheme,
                            colorScheme: colorScheme
                        )
                    )
                }
            }

            Picker("默认录入模式", selection: prefs.defaultEntryMode) {
                ForEach(EntryMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }

            Picker("默认时长", selection: prefs.defaultDurationHours) {
                ForEach(durationOptions, id: \.self) { hours in
                    Text(PokerFormatters.hours(hours)).tag(hours)
                }
            }

            Picker("默认对局档位", selection: prefs.defaultBlinds) {
                ForEach(blindOptions, id: \.self) { blind in
                    Text(blind).tag(blind)
                }
            }
        } header: {
            Text("偏好设置")
        }
    }

    // MARK: - 4. 数据管理

    private var dataManagementSection: some View {
        Section {
            if let url = exportFileURL {
                ShareLink(item: url) {
                    Label("导出战绩 CSV（共 \(sessions.count) 场）", systemImage: "square.and.arrow.up")
                }
            } else {
                Button {
                    prepareCSVExport()
                } label: {
                    Label("生成 CSV 导出文件", systemImage: "square.and.arrow.up")
                }
            }

            if InitialSeedData.hasBundledSeedFile && !appLock.isDecoyMode {
                Button(role: .destructive) {
                    showResetConfirmation = true
                } label: {
                    Label("导入本地 28 条历史战绩", systemImage: "arrow.counterclockwise")
                }
            }
        } header: {
            Text("数据管理")
        } footer: {
            if let statusBanner {
                Text(statusBanner)
            } else {
                Text("所有对局战绩与多人结算数据均安全保存在本机，可随时导出 CSV 备份。")
            }
        }
    }

    // MARK: - 5. 支持与反馈

    private var supportSection: some View {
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
                    subtitle: "喜欢德州记的话，欢迎在 App Store 给我们留下好评。",
                    systemImage: "star.fill",
                    tint: .orange
                )
            } label: {
                Label("给 App 评分", systemImage: "star")
            }
        } header: {
            Text("支持与反馈")
        }
    }

    // MARK: - Helpers

    private func previewBadge(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(.caption, design: .rounded, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(color.opacity(0.14))
            )
    }

    private func prepareCSVExport() {
        exportFileURL = try? CSVExporter.writeTemporaryCSV(from: sessions.map(\.record))
    }
}
