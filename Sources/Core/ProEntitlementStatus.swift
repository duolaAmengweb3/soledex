import Foundation

/// Value returned by entitlement refresh, retaining verification diagnostics separately
/// from ownership. A verification failure must never become "no purchase found".
struct ProEntitlementStatus: Equatable {
    enum Context { case refresh, restore, purchase, update }
    var isPro = false
    var verificationError: String?

    mutating func recordVerified(active: Bool) { isPro = isPro || active }
    mutating func recordVerificationFailure(_ details: String) {
        verificationError = "Could not verify your Soledex Pro entitlement: \(details). Please restore or contact support."
    }

    func message(for context: Context) -> String? {
        if let verificationError { return verificationError }
        switch context {
        case .refresh: return nil
        case .restore:
            return isPro ? "Soledex Pro restored." : "No verified Soledex Pro purchase was found for this Apple Account."
        case .purchase:
            return isPro ? "Soledex Pro is unlocked." : "Purchase received, but access is not yet available. Please restore."
        case .update:
            return isPro ? "Soledex Pro is unlocked." : nil
        }
    }
}
