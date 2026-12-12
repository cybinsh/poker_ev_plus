import Foundation
import Observation
import StoreKit

enum TipTier: String, CaseIterable, Identifiable, Sendable {
    case coffee = "com.chenyibo.Poker.tip.coffee"
    case milkTea = "com.chenyibo.Poker.tip.milktea"
    case meal = "com.chenyibo.Poker.tip.meal"
    case buyIn = "com.chenyibo.Poker.tip.buyin"

    var id: String { rawValue }
    var productID: String { rawValue }

    static var allProductIDs: [String] {
        allCases.map(\.productID)
    }

    var emoji: String {
        switch self {
        case .coffee: return "☕️"
        case .milkTea: return "🧋"
        case .meal: return "🍔"
        case .buyIn: return "♠️"
        }
    }

    var title: String {
        switch self {
        case .coffee: return "请喝一杯咖啡"
        case .milkTea: return "请喝一杯奶茶"
        case .meal: return "请吃一顿大餐"
        case .buyIn: return "给作者补一手买码"
        }
    }

    var subtitle: String {
        switch self {
        case .coffee: return "给深夜改代码的作者续一口清醒 buff"
        case .milkTea: return "支持德州记持续打磨更好用的体验"
        case .meal: return "祝你今晚翻前手手 AA，池池收米"
        case .buyIn: return "传奇桌友 All-in 支持，铭记在心"
        }
    }

    var isRecommended: Bool {
        self == .milkTea
    }

    var thankYouMessage: String {
        switch self {
        case .coffee:
            return "咖啡已收到！精神百倍继续迭代「德州记」，祝你今晚手气爆棚 ☕️"
        case .milkTea:
            return "奶茶已续上！感谢你的慷慨支持，祝你在牌桌上稳稳盈利 🧋"
        case .meal:
            return "大餐安排上了！太感谢你的认可，祝你翻前手手 AA，翻后次次击中 🍔"
        case .buyIn:
            return "一手买码已入池！传奇级支持，祝你把把 Nuts、长红不断 ♠️"
        }
    }
}

@MainActor
@Observable
final class TipJarStore {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case unavailable(String)
    }

    private enum Keys {
        static let tipCount = "poker.tipJar.count"
    }

    @ObservationIgnored private let defaults: UserDefaults
    private var productsByID: [String: Product] = [:]
    @ObservationIgnored nonisolated(unsafe) private var updatesTask: Task<Void, Never>?

    private(set) var loadState: LoadState = .idle
    private(set) var purchasingTier: TipTier? = nil
    private(set) var tipCount: Int

    var thankYouTier: TipTier? = nil
    var alertMessage: String? = nil

    var hasProducts: Bool {
        !productsByID.isEmpty
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.tipCount = max(0, defaults.integer(forKey: Keys.tipCount))
        startTransactionListener()
    }

    deinit {
        updatesTask?.cancel()
    }

    func product(for tier: TipTier) -> Product? {
        productsByID[tier.productID]
    }

    func loadProductsIfNeeded() async {
        if case .loaded = loadState, !productsByID.isEmpty {
            return
        }
        await loadProducts()
    }

    func loadProducts() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let fetched = try await Product.products(for: TipTier.allProductIDs)
            var map: [String: Product] = [:]
            for product in fetched {
                map[product.id] = product
            }
            productsByID = map
            if map.isEmpty {
                loadState = .unavailable("暂未获取到 App Store 打赏商品，请稍后再试。")
            } else {
                loadState = .loaded
            }
        } catch {
            loadState = .unavailable("无法连接 App Store，请检查网络后重试。")
        }
    }

    func purchase(_ tier: TipTier) async {
        guard purchasingTier == nil else { return }
        guard let product = productsByID[tier.productID] else {
            alertMessage = "商品信息尚未加载完成，请稍后重试。"
            return
        }

        purchasingTier = tier
        defer { purchasingTier = nil }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await transaction.finish()
                recordSuccessfulTip(for: tier)
            case .userCancelled:
                break
            case .pending:
                alertMessage = "订单已提交，等待家长或系统确认完成后生效。"
            @unknown default:
                break
            }
        } catch StoreError.failedVerification {
            alertMessage = "未能通过 Apple 交易校验，请稍后重试。"
        } catch {
            alertMessage = "支付未能完成：\(error.localizedDescription)"
        }
    }

    private func startTransactionListener() {
        updatesTask?.cancel()
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { break }
                guard let self else { break }
                await self.handleTransactionUpdate(result)
            }
        }
    }

    private func handleTransactionUpdate(_ verification: VerificationResult<Transaction>) async {
        do {
            let transaction = try checkVerified(verification)
            await transaction.finish()
            if let tier = TipTier(rawValue: transaction.productID) {
                recordSuccessfulTip(for: tier)
            }
        } catch {
            // Ignore unverified background updates without blocking the user.
        }
    }

    private func recordSuccessfulTip(for tier: TipTier) {
        tipCount += 1
        defaults.set(tipCount, forKey: Keys.tipCount)
        PokerTheme.hapticSuccess()
        thankYouTier = tier
    }

    private enum StoreError: Error {
        case failedVerification
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreError.failedVerification
        case .verified(let safe):
            return safe
        }
    }
}
