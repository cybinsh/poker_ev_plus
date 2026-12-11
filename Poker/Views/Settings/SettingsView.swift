import SwiftUI
import SwiftData

struct SettingsView: View {
    let sessions: [PokerSession]

    @Environment(\.dismiss) private var dismiss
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
            Form {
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
                            Toggle(isOn: $lock.isBiometricsEnabled) {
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
                            dismiss()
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
                    Text("开启后，每次打开 App 或从后台切回都需要验证密码，并在多任务切换视图中自动模糊隐私内容。")
                }

                Section {
                    Picker("积分配色", selection: $prefs.profitColorScheme) {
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
                } header: {
                    Text("显示偏好")
                }

                Section {
                    Picker("默认录入模式", selection: $prefs.defaultEntryMode) {
                        ForEach(EntryMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }

                    Picker("默认时长", selection: $prefs.defaultDurationHours) {
                        ForEach(durationOptions, id: \.self) { hours in
                            Text(PokerFormatters.hours(hours)).tag(hours)
                        }
                    }

                    Picker("默认棋盘倍率", selection: $prefs.defaultBlinds) {
                        ForEach(blindOptions, id: \.self) { blind in
                            Text(blind).tag(blind)
                        }
                    }
                } header: {
                    Text("大富翁快速记录默认值")
                }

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

                    if InitialSeedData.hasBundledSeedFile {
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
                        Text("所有大富翁对局与银行结算数据均安全保存在本机，可随时导出 CSV 备份。")
                    }
                }
            }
            .navigationTitle("设置")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(item: $passcodeSheetMode) { mode in
                PasscodeSetupSheet(mode: mode) { message in
                    statusBanner = message
                }
            }
            .onAppear {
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
