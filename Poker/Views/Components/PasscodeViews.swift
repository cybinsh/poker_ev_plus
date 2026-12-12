import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Full-screen Lock Screen

struct PasscodeLockView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppLockManager.self) private var appLock
    @State private var enteredPin: String = ""
    @State private var errorMessage: String? = nil
    @State private var shakeTrigger: CGFloat = 0
    @State private var didAttemptAutoBiometrics: Bool = false

    var body: some View {
        ZStack {
            PokerTheme.groupedBackground
                .ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer(minLength: 24)

                VStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 64, height: 64)

                        Image(systemName: "lock.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }

                    Text("德州记")
                        .font(.system(.title2, design: .rounded, weight: .bold))

                    Text(errorMessage ?? "请输入 4 位开屏密码")
                        .font(.subheadline)
                        .foregroundStyle(errorMessage == nil ? Color.secondary : Color.red)
                        .animation(.easeInOut(duration: 0.2), value: errorMessage)
                }

                PasscodeDotsView(
                    count: AppLockManager.passcodeLength,
                    filled: enteredPin.count,
                    isError: errorMessage != nil
                )
                .modifier(ShakeEffect(animatableData: shakeTrigger))

                PasscodeKeypadView(
                    biometryImage: (appLock.isBiometricsEnabled && appLock.supportsBiometrics) ? appLock.biometrySystemImage : nil,
                    onDigit: handleDigit,
                    onDelete: handleDelete,
                    onBiometrics: triggerBiometrics
                )

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 28)
        }
        .task(id: scenePhase) {
            if scenePhase == .background {
                didAttemptAutoBiometrics = false
                return
            }
            guard scenePhase == .active, !didAttemptAutoBiometrics else { return }
            didAttemptAutoBiometrics = true
            if appLock.isBiometricsEnabled && appLock.supportsBiometrics {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, scenePhase == .active else { return }
                _ = await appLock.authenticateWithBiometrics()
            }
        }
    }

    private func handleDigit(_ digit: String) {
        guard enteredPin.count < AppLockManager.passcodeLength else { return }
        if errorMessage != nil { errorMessage = nil }
        enteredPin.append(digit)
        PokerTheme.hapticSelection()

        if enteredPin.count == AppLockManager.passcodeLength {
            let pin = enteredPin
            if appLock.unlock(with: pin) {
                PokerTheme.hapticImpact()
            } else {
                triggerError("密码不正确，请重试")
            }
        }
    }

    private func handleDelete() {
        guard !enteredPin.isEmpty else { return }
        enteredPin.removeLast()
        PokerTheme.hapticSelection()
    }

    private func triggerBiometrics() {
        Task {
            _ = await appLock.authenticateWithBiometrics()
        }
    }

    private func triggerError(_ message: String) {
        errorMessage = message
        triggerErrorHaptic()
        withAnimation(.default) {
            shakeTrigger += 1
        }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            enteredPin = ""
        }
    }
}

// MARK: - App Switcher Privacy Shield

struct PrivacyShieldView: View {
    var body: some View {
        ZStack {
            PokerTheme.groupedBackground
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 64, height: 64)

                    Image(systemName: "lock.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                Text("德州记")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
            }
        }
    }
}

// MARK: - Passcode Setup / Change / Disable Sheet

enum PasscodeSheetMode: String, Identifiable {
    case enable
    case change
    case disable

    var id: String { rawValue }

    var navigationTitle: String {
        switch self {
        case .enable: return "设置开屏密码"
        case .change: return "修改开屏密码"
        case .disable: return "关闭开屏密码"
        }
    }
}

struct PasscodeSetupSheet: View {
    let mode: PasscodeSheetMode
    let onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppLockManager.self) private var appLock

    private enum Step {
        case verifyCurrent
        case enterNew
        case confirmNew
    }

    @State private var step: Step = .enterNew
    @State private var enteredPin: String = ""
    @State private var firstNewPin: String = ""
    @State private var errorMessage: String? = nil
    @State private var shakeTrigger: CGFloat = 0
    @State private var didInitialize: Bool = false

    private var promptText: String {
        switch step {
        case .verifyCurrent:
            return mode == .disable ? "请输入当前密码以关闭开屏锁" : "请先验证当前 4 位开屏密码"
        case .enterNew:
            return mode == .change ? "请输入新的 4 位开屏密码" : "请设置 4 位数字开屏密码"
        case .confirmNew:
            return "请再次输入密码以确认"
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 26) {
                Spacer(minLength: 16)

                VStack(spacing: 10) {
                    Image(systemName: step == .confirmNew ? "checkmark.shield.fill" : "lock.circle.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(Color.accentColor)

                    Text(errorMessage ?? promptText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(errorMessage == nil ? Color.secondary : Color.red)
                        .multilineTextAlignment(.center)
                }

                PasscodeDotsView(
                    count: AppLockManager.passcodeLength,
                    filled: enteredPin.count,
                    isError: errorMessage != nil
                )
                .modifier(ShakeEffect(animatableData: shakeTrigger))

                PasscodeKeypadView(
                    biometryImage: nil,
                    onDigit: handleDigit,
                    onDelete: handleDelete,
                    onBiometrics: {}
                )

                if mode != .disable {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                            .padding(.top, 1)

                        Text("特殊密码提示：锁屏时输入 1234 可进入「空数据隐私模式」，不展示且不影响真实记录，因此 1234 不可设为常规开屏密码。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(PokerTheme.cardBackground)
                    )
                }

                Spacer(minLength: 12)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PokerTheme.groupedBackground)
            .navigationTitle(mode.navigationTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                switch mode {
                case .enable:
                    step = .enterNew
                case .change, .disable:
                    step = .verifyCurrent
                }
            }
        }
    }

    private func handleDigit(_ digit: String) {
        guard enteredPin.count < AppLockManager.passcodeLength else { return }
        if errorMessage != nil { errorMessage = nil }
        enteredPin.append(digit)
        PokerTheme.hapticSelection()

        guard enteredPin.count == AppLockManager.passcodeLength else { return }
        let pin = enteredPin

        switch step {
        case .verifyCurrent:
            if appLock.verifyPasscode(pin) {
                PokerTheme.hapticImpact()
                if mode == .disable {
                    appLock.disablePasscode()
                    onCompleted("已关闭开屏密码。")
                    dismiss()
                } else {
                    enteredPin = ""
                    step = .enterNew
                }
            } else {
                triggerError("当前密码不正确，请重新输入")
            }

        case .enterNew:
            if pin == AppLockManager.decoyPasscode {
                triggerError("1234 为空数据模式保留密码，请设置其他 4 位密码")
                return
            }
            firstNewPin = pin
            Task {
                try? await Task.sleep(for: .milliseconds(120))
                enteredPin = ""
                step = .confirmNew
            }

        case .confirmNew:
            if pin == firstNewPin {
                appLock.setPasscode(pin)
                PokerTheme.hapticImpact()
                onCompleted(mode == .change ? "已更新开屏密码。" : "已开启开屏密码，下次打开或切换回 App 时生效。")
                dismiss()
            } else {
                firstNewPin = ""
                triggerError("两次输入的密码不一致，请重新设置")
                Task {
                    try? await Task.sleep(for: .milliseconds(360))
                    step = .enterNew
                }
            }
        }
    }

    private func handleDelete() {
        guard !enteredPin.isEmpty else { return }
        enteredPin.removeLast()
        PokerTheme.hapticSelection()
    }

    private func triggerError(_ message: String) {
        errorMessage = message
        triggerErrorHaptic()
        withAnimation(.default) {
            shakeTrigger += 1
        }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            enteredPin = ""
        }
    }
}

// MARK: - Reusable Dots & Keypad Components

private struct PasscodeDotsView: View {
    let count: Int
    let filled: Int
    let isError: Bool

    var body: some View {
        HStack(spacing: 20) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index < filled ? (isError ? Color.red : Color.accentColor) : Color.clear)
                    .frame(width: 14, height: 14)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isError ? Color.red : (index < filled ? Color.accentColor : Color.secondary.opacity(0.45)),
                                lineWidth: 1.5
                            )
                    )
                    .scaleEffect(index < filled ? 1.08 : 1.0)
                    .animation(.spring(duration: 0.18), value: filled)
            }
        }
        .padding(.vertical, 8)
    }
}

private struct PasscodeKeypadView: View {
    let biometryImage: String?
    let onDigit: (String) -> Void
    let onDelete: () -> Void
    let onBiometrics: () -> Void

    private let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"]
    ]

    var body: some View {
        VStack(spacing: 16) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 24) {
                    ForEach(row, id: \.self) { digit in
                        digitButton(digit)
                    }
                }
            }

            HStack(spacing: 24) {
                if let biometryImage {
                    Button(action: onBiometrics) {
                        Image(systemName: biometryImage)
                            .font(.title2.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 72, height: 72)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("使用生物识别解锁")
                } else {
                    Color.clear
                        .frame(width: 72, height: 72)
                }

                digitButton("0")

                Button(action: onDelete) {
                    Image(systemName: "delete.left")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.primary)
                        .frame(width: 72, height: 72)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除")
            }
        }
    }

    private func digitButton(_ digit: String) -> some View {
        Button {
            onDigit(digit)
        } label: {
            Text(digit)
                .font(.system(size: 28, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .frame(width: 72, height: 72)
                .background(
                    Circle()
                        .fill(PokerTheme.cardBackground)
                        .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 2)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = sin(animatableData * .pi * 4) * 10
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

private func triggerErrorHaptic() {
    #if canImport(UIKit)
    let generator = UINotificationFeedbackGenerator()
    generator.notificationOccurred(.error)
    #endif
}
