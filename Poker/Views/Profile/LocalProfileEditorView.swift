import SwiftUI

struct LocalProfileEditorView: View {
    let sessionCount: Int
    let settlementCount: Int

    @Environment(\.dismiss) private var dismiss
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock

    @State private var nickname: String = ""
    @State private var avatar: String = LocalUserProfile.defaultAvatar
    @State private var bio: String = ""
    @State private var favoriteBlinds: String = ""
    @State private var didInitialize: Bool = false

    private let avatarColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    private var previewProfile: LocalUserProfile {
        LocalUserProfile(
            nickname: nickname,
            avatar: avatar,
            bio: bio,
            favoriteBlinds: favoriteBlinds
        )
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 58, height: 58)

                        Text(previewProfile.avatar)
                            .font(.system(size: 30))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(previewProfile.displayName)
                                .font(.headline)
                                .foregroundStyle(.primary)

                            if !previewProfile.trimmedFavoriteBlinds.isEmpty {
                                Text(previewProfile.trimmedFavoriteBlinds)
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(Color.accentColor.opacity(0.12))
                                    )
                            }
                        }

                        if !previewProfile.trimmedBio.isEmpty {
                            Text(previewProfile.trimmedBio)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        } else {
                            Text("个人战绩 \(sessionCount) 场 · 多人结算 \(settlementCount) 局")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("选择头像") {
                LazyVGrid(columns: avatarColumns, spacing: 10) {
                    ForEach(LocalUserProfile.presetAvatars, id: \.self) { symbol in
                        let isSelected = avatar == symbol
                        Button {
                            PokerTheme.hapticSelection()
                            avatar = symbol
                        } label: {
                            Text(symbol)
                                .font(.system(size: 24))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.18) : PokerTheme.tertiaryBackground)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                HStack {
                    Text("昵称")
                    Spacer()
                    TextField("例如：老陈 / 我", text: $nickname)
                        .multilineTextAlignment(.trailing)
                }

                HStack {
                    Text("个性签名")
                    Spacer()
                    TextField("选填，如：稳扎稳打", text: $bio)
                        .multilineTextAlignment(.trailing)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("常用档位")
                        Spacer()
                        TextField("选填，如 2/4", text: $favoriteBlinds)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(LocalUserProfile.presetBlinds, id: \.self) { blind in
                                let selected = favoriteBlinds == blind
                                Button {
                                    PokerTheme.hapticSelection()
                                    favoriteBlinds = selected ? "" : blind
                                } label: {
                                    Text(blind)
                                        .font(.caption.weight(selected ? .semibold : .regular))
                                        .monospacedDigit()
                                        .foregroundStyle(selected ? .white : .primary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(selected ? Color.accentColor : PokerTheme.tertiaryBackground)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text("档案信息")
            } footer: {
                Text("档案仅保存在本机，无需联网登录。设置昵称后，新建多人结算将默认以此昵称作为「我」带入，并随全量备份一起保存。")
            }
        }
        .navigationTitle("个人档案")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    if !appLock.isDecoyMode {
                        preferences.userProfile = previewProfile
                    }
                    PokerTheme.hapticImpact()
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .onAppear {
            guard !didInitialize else { return }
            didInitialize = true
            let source = appLock.isDecoyMode ? LocalUserProfile() : preferences.userProfile
            nickname = source.nickname
            avatar = source.avatar
            bio = source.bio
            favoriteBlinds = source.favoriteBlinds
        }
    }
}
