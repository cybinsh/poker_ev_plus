import SwiftUI
import SwiftData
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct ProfileView: View {
    let sessions: [PokerSession]
    let settlements: [GameSettlement]

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock
    @Environment(TipJarStore.self) private var tipJar

    @State private var showClearAllConfirmation: Bool = false
    @State private var showBackupImporter: Bool = false
    @State private var pendingImportArchive: PokerBackupArchive? = nil
    @State private var statusBanner: String? = nil
    @State private var passcodeSheetMode: PasscodeSheetMode? = nil

    private let contactEmail = "cybinsh@126.com"

    private var activeProfile: LocalUserProfile {
        appLock.isDecoyMode ? LocalUserProfile() : preferences.userProfile
    }

    var body: some View {
        @Bindable var prefs = preferences
        @Bindable var lock = appLock

        NavigationStack {
            List {
                profileSection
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
            .fileImporter(
                isPresented: $showBackupImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleBackupFileSelection(result)
            }
            .confirmationDialog(
                "选择数据恢复方式",
                isPresented: Binding(
                    get: { pendingImportArchive != nil },
                    set: { if !$0 { pendingImportArchive = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingImportArchive
            ) { archive in
                Button("合并导入（保留本机现有数据）") {
                    executeRestore(archive: archive, mode: .merge)
                }
                Button("覆盖恢复（替换全部本机数据）", role: .destructive) {
                    executeRestore(archive: archive, mode: .replace)
                }
                Button("取消", role: .cancel) {
                    pendingImportArchive = nil
                }
            } message: { archive in
                Text("备份日期：\(PokerFormatters.fullDate(archive.exportedAt))\n包含 \(archive.sessions.count) 场个人战绩、\(archive.settlements.count) 局多人对局。")
            }
            .alert("确认清除所有数据？", isPresented: $showClearAllConfirmation) {
                Button("确认清除", role: .destructive) {
                    do {
                        try AppBackupService.clearAllData(
                            context: modelContext,
                            preferences: preferences,
                            isDecoyMode: appLock.isDecoyMode
                        )
                        statusBanner = "已清除所有战绩、多人对局与个人档案数据。"
                        PokerTheme.hapticImpact()
                    } catch {
                        statusBanner = "清除失败：\(error.localizedDescription)"
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清空本机 \(sessions.count) 场个人战绩、\(settlements.count) 局多人对局及个人档案（开屏密码与偏好设置不受影响）。此操作无法撤销，建议先备份 JSON。")
            }
        }
    }

    // MARK: - 1. 个人档案

    private var profileSection: some View {
        Section {
            NavigationLink {
                LocalProfileEditorView(
                    sessionCount: sessions.count,
                    settlementCount: settlements.count
                )
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 54, height: 54)

                        Text(activeProfile.avatar)
                            .font(.system(size: 28))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(activeProfile.isConfigured ? activeProfile.displayName : "设置个人档案")
                                .font(.headline)
                                .foregroundStyle(.primary)

                            if !appLock.isDecoyMode && tipJar.tipCount > 0 {
                                HStack(spacing: 3) {
                                    Image(systemName: "cup.and.saucer.fill")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text("支持者")
                                        .font(.caption2.weight(.semibold))
                                }
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.orange.opacity(0.14))
                                )
                            }
                        }

                        if !activeProfile.trimmedBio.isEmpty {
                            Text(activeProfile.trimmedBio)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else {
                            Text("本机档案 · 个人战绩 \(sessions.count) 场 · 多人对局 \(settlements.count) 局")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: {
            Text("个人档案")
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
            HStack(spacing: 12) {
                Text("外观模式")
                Spacer(minLength: 8)
                Picker("外观模式", selection: prefs.appearanceMode) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.shortTitle).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 176)
                .onChange(of: preferences.appearanceMode) { _, _ in
                    PokerTheme.hapticSelection()
                }
            }

            HStack(spacing: 12) {
                Text("积分配色")
                Spacer(minLength: 8)
                Picker("积分配色", selection: prefs.profitColorScheme) {
                    ForEach(ProfitColorScheme.allCases) { scheme in
                        Text(scheme.shortTitle).tag(scheme)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 176)
                .onChange(of: preferences.profitColorScheme) { _, _ in
                    PokerTheme.hapticSelection()
                }
            }
        } header: {
            Text("偏好设置")
        }
    }

    // MARK: - 4. 数据管理

    private var dataManagementSection: some View {
        Section {
            Button {
                exportBackupOnDemand()
            } label: {
                Label("备份全部数据（JSON）", systemImage: "externaldrive.badge.icloud")
            }

            Button {
                showBackupImporter = true
            } label: {
                Label("从备份恢复数据（JSON）", systemImage: "tray.and.arrow.down")
            }

            Button(role: .destructive) {
                showClearAllConfirmation = true
            } label: {
                Label("清除所有数据", systemImage: "trash")
            }
        } header: {
            Text("数据管理")
        } footer: {
            if let statusBanner {
                Text(statusBanner)
            } else {
                Text("所有数据均保存在本机。JSON 备份包含个人档案、全部战绩与多人对局，可用于离线防丢与换机无损迁移。")
            }
        }
    }

    // MARK: - 5. 支持与反馈

    private var supportSection: some View {
        Section {
            NavigationLink {
                TipJarView()
            } label: {
                HStack(spacing: 8) {
                    Label {
                        Text("打赏作者")
                    } icon: {
                        Image(systemName: "cup.and.saucer.fill")
                            .foregroundStyle(.orange)
                    }
                    Spacer()
                    if !appLock.isDecoyMode && tipJar.tipCount > 0 {
                        Text("已支持 \(tipJar.tipCount) 次")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.orange.opacity(0.14))
                            )
                    } else {
                        Text("请喝杯咖啡")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            NavigationLink {
                ContactUsView(email: contactEmail)
            } label: {
                HStack {
                    Label("联系我们", systemImage: "envelope")
                    Spacer()
                    Text(contactEmail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("支持与反馈")
        }
    }

    // MARK: - Helpers

    private func exportBackupOnDemand() {
        do {
            let url = try AppBackupService.writeTemporaryBackup(
                profile: activeProfile,
                sessions: sessions,
                settlements: settlements
            )
            #if os(iOS)
            SystemSharePresenter.present(items: [url])
            #elseif canImport(AppKit)
            let panel = NSSavePanel()
            panel.nameFieldStringValue = url.lastPathComponent
            panel.allowedContentTypes = [.json]
            if panel.runModal() == .OK, let dest = panel.url {
                let data = try Data(contentsOf: url)
                try data.write(to: dest, options: .atomic)
                statusBanner = "已保存全量备份到 \(dest.lastPathComponent)。"
            }
            #endif
        } catch {
            statusBanner = "生成备份失败：\(error.localizedDescription)"
        }
    }

    private func handleBackupFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                let archive = try AppBackupCodec.decode(data)
                pendingImportArchive = archive
            } catch {
                statusBanner = "读取备份失败：\(error.localizedDescription)"
            }
        case .failure(let error):
            statusBanner = "选择文件失败：\(error.localizedDescription)"
        }
    }

    private func executeRestore(archive: PokerBackupArchive, mode: BackupRestoreMode) {
        pendingImportArchive = nil
        do {
            let summary = try AppBackupService.restore(
                archive: archive,
                mode: mode,
                context: modelContext,
                preferences: preferences,
                isDecoyMode: appLock.isDecoyMode
            )
            statusBanner = summary.message
            PokerTheme.hapticImpact()
        } catch {
            statusBanner = "恢复失败：\(error.localizedDescription)"
        }
    }
}

private struct ContactUsView: View {
    let email: String

    @Environment(\.openURL) private var openURL
    @State private var didCopyEmail: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.blue.opacity(0.14))
                            .frame(width: 68, height: 68)

                        Image(systemName: "envelope.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(.blue)
                    }

                    Text("联系我们")
                        .font(.title3.weight(.bold))

                    Text("遇到问题或有新功能建议，欢迎通过以下邮箱联系我：")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Text(email)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(PokerTheme.tertiaryBackground)
                        )
                }
                .frame(maxWidth: .infinity)
                .pokerCard(padding: 22)

                VStack(spacing: 10) {
                    Button {
                        copyEmail()
                    } label: {
                        Label(didCopyEmail ? "已复制邮箱地址" : "复制邮箱地址", systemImage: didCopyEmail ? "checkmark" : "doc.on.doc")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)

                    if let mailURL = URL(string: "mailto:\(email)") {
                        Button {
                            openURL(mailURL)
                        } label: {
                            Label("打开邮件发送反馈", systemImage: "paperplane")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(16)
        }
        .background(PokerTheme.groupedBackground)
        .navigationTitle("联系我们")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func copyEmail() {
        #if canImport(UIKit)
        UIPasteboard.general.string = email
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(email, forType: .string)
        #endif
        PokerTheme.hapticImpact()
        didCopyEmail = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            didCopyEmail = false
        }
    }
}
