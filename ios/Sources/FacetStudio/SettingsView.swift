import FacetCore
import StoreKit
import SwiftUI
import UIKit

struct SettingsView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var manage = false
  @State private var paywall = false
  @State private var restoring = false
  @State private var restoreText: String?

  var body: some View {
    NavigationStack {
      Form {
        PrinterBedSections()

        Section {
          HStack {
            Text("Price")
            Spacer()
            TextField("Price", value: Binding(get: { app.pricePerKg }, set: { app.setPrice($0) }),
                      format: .number.precision(.fractionLength(0...2)))
              .keyboardType(.decimalPad)
              .multilineTextAlignment(.trailing)
              .frame(maxWidth: 120)
            Text("\(app.currencySymbol) / kg").foregroundStyle(.secondary)
          }
        } header: {
          Text("Filament")
        } footer: {
          Text("For the material cost under Details. Weights are for PLA, 1.75 mm.")
        }

        Section {
          if app.subscription.isActive {
            Label("Unlimited is on", systemImage: "checkmark.seal.fill")
              .foregroundStyle(Theme.ok)
            Button("Manage Subscription") { manage = true }
          } else {
            Button {
              paywall = true
            } label: {
              LabeledContent("Get Unlimited", value: app.subscription.displayPrice.map { "\($0) / month" } ?? "")
            }
          }
          Button(restoring ? "Restoring…" : "Restore Purchases") { restore() }
            .disabled(restoring)
          if let restoreText {
            Text(restoreText).font(.footnote).foregroundStyle(.secondary)
          }
        } header: {
          Text("Facet Studio Unlimited")
        } footer: {
          Text("Without Unlimited, 1 STL download a week is free.")
        }

        Section("About") {
          LabeledContent("Version", value: Self.version)
          Link("Help and support", destination: AppModel.supportURL)
          Link("Privacy Policy", destination: AppModel.privacyURL)
          Link("Terms of Use", destination: AppModel.termsURL)
          if let mail = URL(string: "mailto:\(AppModel.contactEmail)?subject=Facet%20Studio") {
            Link("Contact: \(AppModel.contactEmail)", destination: mail)
          }
          NavigationLink("Acknowledgements") { Acknowledgements() }
        }

        Section {
          EmptyView()
        } footer: {
          Text("Facet Studio makes the STL files on this device. It has no accounts, no ads and collects no data.")
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("Done") { hideKeyboard() }
        }
      }
      .manageSubscriptionsSheet(isPresented: $manage)
      .sheet(isPresented: $paywall) { PaywallView() }
    }
    .tint(Theme.accentText)
  }

  static var version: String {
    let info = Bundle.main.infoDictionary
    let v = info?["CFBundleShortVersionString"] as? String ?? "?"
    let b = info?["CFBundleVersion"] as? String ?? "?"
    return "\(v) (\(b))"
  }

  private func restore() {
    guard !app.subscription.offline else { return }
    restoring = true
    restoreText = nil
    Task {
      let r = await app.subscription.restore()
      restoring = false
      switch r {
      case .some(true): restoreText = "Unlimited restored."
      case .some(false): restoreText = "No active subscription was found for this Apple Account."
      case .none: restoreText = "Couldn't reach the App Store. Please try again."
      }
    }
  }
}

private struct Acknowledgements: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("Caveat font").font(.headline)
        Text("The title font is Caveat, © 2014 The Caveat Project Authors, used under the SIL Open Font License 1.1:")
        Text(Self.license)
          .font(.system(.caption, design: .monospaced))
          .foregroundStyle(.secondary)
      }
      .padding()
    }
    .navigationTitle("Acknowledgements")
    .navigationBarTitleDisplayMode(.inline)
  }

  static var license: String {
    guard let url = Bundle.main.url(forResource: "Caveat-OFL", withExtension: "txt"),
          let s = try? String(contentsOf: url, encoding: .utf8) else { return "SIL Open Font License 1.1, https://openfontlicense.org" }
    return s
  }
}
