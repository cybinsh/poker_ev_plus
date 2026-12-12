import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct ProfileView: View {
    let sessions: [PokerSession]

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock

    @State private var showResetConfirmation: Bool = false
    @State private var exportFileURL: URL? = nil
    @State private var statusBanner: String? = nil
    @State private var passcodeSheetMode: PasscodeSheetMode? = nil

    private let contactEmail = "cybinsh@126.com"

    var body: some View {
        @Bindable var prefs = preferences
        @Bindable var lock = appLock

        NavigationStack {
            List {
                accountSection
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

    // MARK: - 1. 账号

    private var accountSection: some View {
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
        } header: {
            Text("账号")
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

    private func prepareCSVExport() {
        exportFileURL = try? CSVExporter.writeTemporaryCSV(from: sessions.map(\.record))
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
