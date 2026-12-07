import Foundation
import StoreKit

/// StoreKit 2 — Soledex Pro is a one-time non-consumable buyout.
@MainActor
final class ProStore: ObservableObject {
    static let productID = "com.duolaameng.soledex.pro"
    @Published private(set) var product: Product?
    @Published private(set) var isPro = false
    @Published private(set) var purchasing = false
    @Published private(set) var restoring = false
    @Published private(set) var isLoadingProduct = false
    @Published private(set) var loadError: String?
    @Published private(set) var message: String?
    private var updatesTask: Task<Void, Never>?
    private let readEntitlements: @MainActor () async -> ProEntitlementStatus
    private let syncPurchases: @MainActor () async throws -> Void
    private let listenToUpdates: Bool

    init(readEntitlements: (@MainActor () async -> ProEntitlementStatus)? = nil,
         syncPurchases: (@MainActor () async throws -> Void)? = nil,
         listenToUpdates: Bool = true) {
        self.readEntitlements = readEntitlements ?? { await Self.currentEntitlementStatus() }
        self.syncPurchases = syncPurchases ?? { try await AppStore.sync() }
        self.listenToUpdates = listenToUpdates
    }
    var busy: Bool { purchasing || restoring }
    var priceText: String? { product?.displayPrice }

    deinit { updatesTask?.cancel() }

    func load() async {
        startListening()
        // Existing ownership must work even when the storefront/network cannot load a price.
        await refresh()
        await loadProduct()
    }

    func loadProduct() async {
        guard !isLoadingProduct else { return }
        isLoadingProduct = true
        loadError = nil
        defer { isLoadingProduct = false }
        do {
            product = try await Product.products(for: [Self.productID]).first
            if product == nil {
                loadError = "Soledex Pro is currently unavailable in your App Store storefront. Please retry, or contact support if this continues."
            }
        } catch {
            product = nil
            loadError = "Could not load Soledex Pro: \(error.localizedDescription)"
        }
    }

    private func startListening() {
        guard listenToUpdates, updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { return }
                switch result {
                case .verified(let transaction) where transaction.productID == Self.productID:
                    if let status = await self?.refresh() {
                        self?.message = status.message(for: .update)
                    }
                    await transaction.finish()
                case .unverified(let transaction, let error) where transaction.productID == Self.productID:
                    self?.message = "Could not verify the purchase: \(error.localizedDescription). Please restore or contact support."
                default: break
                }
            }
        }
    }

    @discardableResult
    func refresh() async -> ProEntitlementStatus {
        let status = await readEntitlements()
        isPro = status.isPro
        if let error = status.verificationError { message = error }
        return status
    }

    private static func currentEntitlementStatus() async -> ProEntitlementStatus {
        var status = ProEntitlementStatus()
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let transaction) where transaction.productID == Self.productID:
                status.recordVerified(active: transaction.revocationDate == nil && !transaction.isUpgraded)
            case .unverified(let transaction, let error) where transaction.productID == Self.productID:
                status.recordVerificationFailure(error.localizedDescription)
            default: break
            }
        }
        return status
    }

    @discardableResult func purchase() async -> Bool {
        guard !busy else { return false }
        purchasing = true
        message = nil
        defer { purchasing = false }
        startListening()
        if product == nil { await loadProduct() }
        guard let product else { message = loadError ?? "The product is still loading. Please retry."; return false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                guard transaction.productID == Self.productID, transaction.revocationDate == nil else {
                    message = "This purchase does not provide Soledex Pro access."; return false
                }
                let status = await refresh()
                await transaction.finish()
                message = status.message(for: .purchase)
                return isPro
            case .success(.unverified(_, let error)):
                message = "Could not verify the purchase: \(error.localizedDescription). Please restore or contact support."
            case .pending:
                message = "Purchase is pending approval. Pro will unlock automatically after approval."
            case .userCancelled:
                message = "Purchase cancelled. You have not been charged."
            @unknown default:
                message = "The App Store returned an unknown purchase status. Please retry or restore."
            }
        } catch {
            message = "Purchase failed: \(error.localizedDescription)"
        }
        return false
    }

    func restore() async {
        guard !busy else { return }
        restoring = true
        message = nil
        defer { restoring = false }
        startListening()
        do {
            try await syncPurchases()
            let status = await refresh()
            message = status.message(for: .restore)
        } catch {
            let failure = "Restore failed: \(error.localizedDescription)"
            let status = await refresh()
            message = [failure, status.verificationError].compactMap { $0 }.joined(separator: "\n")
        }
    }
}
