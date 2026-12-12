import Foundation

struct LocalUserProfile: Codable, Equatable, Sendable {
    var nickname: String
    var avatar: String
    var bio: String
    var favoriteBlinds: String

    static let defaultAvatar = "♠️"
    static let presetAvatars: [String] = [
        "♠️", "♥️", "♣️", "♦️", "🃏", "🦈",
        "🦁", "🐺", "🦊", "🎯", "🏆", "😎"
    ]
    static let presetBlinds: [String] = ["1/2", "2/4", "2/5", "5/10", "10/20"]

    init(
        nickname: String = "",
        avatar: String = LocalUserProfile.defaultAvatar,
        bio: String = "",
        favoriteBlinds: String = ""
    ) {
        self.nickname = nickname
        self.avatar = avatar.isEmpty ? Self.defaultAvatar : avatar
        self.bio = bio
        self.favoriteBlinds = favoriteBlinds
    }

    var trimmedNickname: String {
        nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedBio: String {
        bio.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedFavoriteBlinds: String {
        favoriteBlinds.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Display name shown on the Profile card.
    var displayName: String {
        trimmedNickname.isEmpty ? "本机玩家" : trimmedNickname
    }

    /// Display name used when automatically adding "Me" into a new multi-player settlement.
    var settlementDisplayName: String {
        trimmedNickname.isEmpty ? "我" : trimmedNickname
    }

    var isConfigured: Bool {
        !trimmedNickname.isEmpty || !trimmedBio.isEmpty || avatar != Self.defaultAvatar || !trimmedFavoriteBlinds.isEmpty
    }
}
