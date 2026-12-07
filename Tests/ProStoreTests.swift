import XCTest
import StoreKit
import StoreKitTest
@testable import Soledex

@MainActor
final class ProStoreTests: XCTestCase {
    override func setUp() {
        super.setUp()
        executionTimeAllowance = 20
    }
    func testPurchaseAndOwnershipSurviveProductLoadFailure() async throws {
        let session = try SKTestSession(configurationFileNamed: "Soledex")
        session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let store = ProStore()
        await store.load()
        _ = try XCTUnwrap(store.product)
        XCTAssertNotNil(store.priceText)
        _ = try XCTUnwrap(store.product)
        let purchased = await store.purchase()
        XCTAssertTrue(purchased)
        XCTAssertTrue(store.isPro)
        try await session.setSimulatedError(SKTestFailures.LoadProducts.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        await store.load()
        XCTAssertNil(store.product)
        XCTAssertNil(store.priceText)
        XCTAssertNotNil(store.loadError)
        XCTAssertTrue(store.isPro)
        await store.restore()
        XCTAssertTrue(store.isPro)
    }
    func testPendingDoesNotUnlock() async throws {
        let session = try SKTestSession(configurationFileNamed: "Soledex")
        session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true; session.askToBuyEnabled = true
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let store = ProStore()
        await store.load()
        _ = try XCTUnwrap(store.product)
        let purchased = await store.purchase()
        XCTAssertFalse(purchased)
        XCTAssertFalse(store.isPro)
        XCTAssertTrue(store.message?.contains("pending") == true)
    }
}
