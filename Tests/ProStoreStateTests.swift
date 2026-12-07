import XCTest
@testable import Soledex

/// Controlled state logic only: these tests never start a StoreKit session/listener.
@MainActor
final class ProStoreStateTests: XCTestCase {
    func testRestoreVerificationFailureIsNotReportedAsNoPurchase() async {
        var status = ProEntitlementStatus()
        status.recordVerificationFailure("invalid signature")
        let store = ProStore(readEntitlements: { status }, syncPurchases: {}, listenToUpdates: false)
        await store.restore()
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(store.message, status.verificationError)
        XCTAssertFalse(store.message?.contains("No verified") == true)
        XCTAssertFalse(store.restoring)
    }
    func testRestoreWithAndWithoutOwnership() async {
        var status = ProEntitlementStatus()
        let store = ProStore(readEntitlements: { status }, syncPurchases: {}, listenToUpdates: false)
        await store.restore()
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(store.message, "No verified Soledex Pro purchase was found for this Apple Account.")
        status.recordVerified(active: true)
        await store.restore()
        XCTAssertTrue(store.isPro)
        XCTAssertEqual(store.message, "Soledex Pro restored.")
    }
    func testRefreshKeepsVerifiedOwnershipAndSpecificFailure() async {
        var status = ProEntitlementStatus()
        status.recordVerified(active: true)
        status.recordVerified(active: false)
        status.recordVerificationFailure("certificate expired")
        let store = ProStore(readEntitlements: { status }, syncPurchases: {}, listenToUpdates: false)
        let returned = await store.refresh()
        XCTAssertEqual(returned, status)
        XCTAssertTrue(store.isPro)
        XCTAssertEqual(store.message, status.verificationError)
        for context in [ProEntitlementStatus.Context.restore, .purchase, .update, .refresh] {
            XCTAssertEqual(returned.message(for: context), status.verificationError)
        }
    }
    func testRestoreSyncFailureKeepsBothErrorSources() async {
        var status = ProEntitlementStatus()
        status.recordVerificationFailure("untrusted receipt")
        let store = ProStore(readEntitlements: { status }, syncPurchases: { throw URLError(.notConnectedToInternet) }, listenToUpdates: false)
        await store.restore()
        XCTAssertTrue(store.message?.contains("Restore failed:") == true)
        XCTAssertTrue(store.message?.contains("untrusted receipt") == true)
        XCTAssertFalse(store.message?.contains("No verified") == true)
    }
    func testPurchaseAndUpdateMessagesDistinguishOwnershipFromVerification() {
        let empty = ProEntitlementStatus()
        XCTAssertEqual(empty.message(for: .purchase), "Purchase received, but access is not yet available. Please restore.")
        XCTAssertNil(empty.message(for: .update))
        let purchased = ProEntitlementStatus(isPro: true)
        XCTAssertEqual(purchased.message(for: .purchase), "Soledex Pro is unlocked.")
        var failed = ProEntitlementStatus()
        failed.recordVerificationFailure("invalid signature")
        XCTAssertEqual(failed.message(for: .purchase), failed.verificationError)
        XCTAssertEqual(failed.message(for: .update), failed.verificationError)
    }
}
