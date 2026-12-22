import Foundation
import Observation
import StoreKit

/// "Facet Studio Unlimited": an auto-renewing monthly subscription ($4.99) for unlimited STL
/// downloads. StoreKit 2 keeps the receipts, so nothing is stored here; "Restore Purchases"
/// is a sync with the App Store.
@MainActor
@Observable
final class Subscription {
  /// Must match the subscription in App Store Connect.
  static let productID = "com.anelcelik.FacetStudio.unlimited.monthly"
  /// Shown only where the App Store can't be asked (screenshots, no connection yet).
  static let fallbackPrice = "$4.99"

  private(set) var product: Product?
  private(set) var isActive = false
  /// The App Store answered (with or without the product).
  private(set) var loaded = false
  private var updates: Task<Void, Never>?

  /// Screenshots: no App Store calls, fixed state.
  var offline = false

  var displayPrice: String? { product?.displayPrice ?? (offline ? Self.fallbackPrice : nil) }

  func start() {
    guard !offline, updates == nil else { return }
    // Renewals, refunds, Ask to Buy approvals and purchases on other devices arrive here.
    updates = Task { [weak self] in
      for await result in Transaction.updates {
        if case .verified(let t) = result { await t.finish() }
        await self?.refresh()
      }
    }
    Task { await loadProduct(); await refresh() }
  }

  func loadProduct() async {
    if product == nil { product = try? await Product.products(for: [Self.productID]).first }
    loaded = true
  }

  func refresh() async {
    guard !offline else { return }
    var active = false
    for await result in Transaction.currentEntitlements {
      if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil {
        if let exp = t.expirationDate, exp < Date() { continue }
        active = true
      }
    }
    isActive = active
  }

  enum Outcome { case purchased, pending, cancelled, unavailable, failed }

  func buy() async -> Outcome {
    await loadProduct()
    guard let product else { return .unavailable }
    do {
      switch try await product.purchase() {
      case .success(let verification):
        guard case .verified(let t) = verification else { return .failed }
        await t.finish()
        await refresh()
        return .purchased
      case .pending: return .pending
      case .userCancelled: return .cancelled
      @unknown default: return .failed
      }
    } catch {
      return .failed
    }
  }

  /// true when a subscription is active after syncing with the App Store.
  func restore() async -> Bool? {
    do { try await AppStore.sync() } catch { return nil }
    await refresh()
    return isActive
  }
}
