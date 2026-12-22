import FacetCore
import StoreKit
import SwiftUI

/// "Facet Studio Unlimited". Everything App Review guideline 3.1.2 asks for is on this screen:
/// name, length and price of the subscription, how renewal and cancelling work, Restore
/// Purchases, Terms of Use and Privacy Policy.
struct PaywallView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var busy = false
  @State private var message: String?

  var body: some View {
    let sub = app.subscription
    ScrollView {
      VStack(spacing: 22) {
        ZStack {
          Circle()
            .fill(LinearGradient(colors: [Theme.amber, Color(hex: 0xC97A12)], startPoint: .top, endPoint: .bottom))
            .frame(width: 96, height: 96)
            .shadow(color: Theme.amber.opacity(0.45), radius: 18, y: 6)
          Image(systemName: "infinity")
            .font(.system(size: 42, weight: .bold))
            .foregroundStyle(Theme.amberInk)
        }
        .padding(.top, 36)
        .accessibilityHidden(true)

        VStack(spacing: 2) {
          Text("Facet Studio").font(Theme.title(46))
          Text("Unlimited").font(.title2.bold())
        }

        VStack(alignment: .leading, spacing: 16) {
          Feature(symbol: "arrow.down.circle", title: "Unlimited STL downloads",
                  text: "Save to Files or share to Mail, Notes, AirDrop or your printer's app, as often as you like.")
          Feature(symbol: "square.stack.3d.up", title: "Every model",
                  text: "Lamp shades, bowls, containers and boxes, and new models as they are added.")
          Feature(symbol: "printer", title: "Made for your printer",
                  text: "Closed, solid meshes sized to fit your own build plate.")
        }
        .frame(maxWidth: 420, alignment: .leading)

        freeNote
          .font(.footnote)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)

        VStack(spacing: 12) {
          Button(action: buy) {
            Group {
              if busy {
                ProgressView().tint(Theme.amberInk)
              } else if let price = sub.displayPrice {
                Text("Subscribe for \(price) a month")
              } else if sub.loaded {
                Text("Try again")
              } else {
                ProgressView().tint(Theme.amberInk)
              }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
          }
          .buttonStyle(AmberButtonStyle())
          .disabled(busy)

          if let message {
            Text(message).font(.footnote).foregroundStyle(Theme.warn).multilineTextAlignment(.center)
          }

          Text(renewalText(sub.displayPrice))
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

          HStack(spacing: 18) {
            Button("Restore Purchases", action: restore).disabled(busy)
            Link("Terms of Use", destination: AppModel.termsURL)
            Link("Privacy Policy", destination: AppModel.privacyURL)
          }
          .font(.footnote.weight(.medium))
          .foregroundStyle(Theme.accentText)
        }
        .frame(maxWidth: 420)
      }
      .padding(.horizontal, 24)
      .padding(.bottom, 28)
      .frame(maxWidth: .infinity)
    }
    .background(GraphPaper().opacity(0.6).ignoresSafeArea())
    .overlay(alignment: .topTrailing) {
      Button { dismiss() } label: {
        Image(systemName: "xmark")
          .font(.system(size: 15, weight: .bold))
          .frame(width: 34, height: 34)
          .background(.regularMaterial, in: Circle())
      }
      .buttonStyle(.plain)
      .padding(16)
      .accessibilityLabel("Close")
    }
    .task { if !sub.offline { await sub.loadProduct() } }
  }

  @ViewBuilder private var freeNote: some View {
    if case .locked(let next) = app.downloadState {
      Text("Without Unlimited you get 1 free download a week. Your next free one: \(AppModel.whenText(next)).")
    } else {
      Text("Without Unlimited you get 1 free download a week.")
    }
  }

  private func renewalText(_ price: String?) -> String {
    let p = price ?? "the price shown"
    return "Facet Studio Unlimited is a monthly subscription for \(p) a month. It renews automatically "
      + "until you cancel it. Payment is charged to your Apple Account. Cancel any time in Settings › "
      + "your name › Subscriptions, at least 24 hours before the end of the month to stop the next renewal."
  }

  private func buy() {
    guard !app.subscription.offline else { return }
    busy = true
    message = nil
    Task {
      let outcome = await app.subscription.buy()
      busy = false
      switch outcome {
      case .purchased:
        app.status = "Unlimited is on. Thank you!"
        dismiss()
      case .pending:
        message = "Waiting for approval. Unlimited turns on as soon as the purchase is approved."
      case .cancelled:
        break
      case .unavailable:
        message = "The App Store can't be reached right now. Check the connection and try again."
      case .failed:
        message = "The purchase didn't go through. Nothing was charged."
      }
    }
  }

  private func restore() {
    guard !app.subscription.offline else { return }
    busy = true
    message = nil
    Task {
      let result = await app.subscription.restore()
      busy = false
      switch result {
      case .some(true):
        app.status = "Unlimited restored."
        dismiss()
      case .some(false):
        message = "No active subscription was found for this Apple Account."
      case .none:
        message = "Couldn't reach the App Store. Please try again."
      }
    }
  }
}

private struct Feature: View {
  let symbol: String
  let title: String
  let text: String
  var body: some View {
    HStack(alignment: .top, spacing: 14) {
      Image(systemName: symbol)
        .font(.title3)
        .foregroundStyle(Theme.accentText)
        .frame(width: 30)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.headline)
        Text(text).font(.subheadline).foregroundStyle(.secondary)
      }
    }
  }
}
