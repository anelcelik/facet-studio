import FacetCore
import SwiftUI
import UIKit

/// iPad (regular width): settings panel on the left, preview on the right, like the web page.
/// iPhone: preview on top, settings below, download button pinned to the bottom.
struct RootView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.scenePhase) private var phase

  var body: some View {
    @Bindable var app = app
    GeometryReader { geo in
      if sizeClass == .regular {
        HStack(spacing: 0) {
          VStack(spacing: 0) {
            Header(compact: false)
              .padding(.horizontal, 20)
              .padding(.top, 8)
              .padding(.bottom, 4)
            ControlsList()
            DownloadBar()
          }
          .frame(width: min(430, max(340, geo.size.width * 0.4)))
          .background(Color(uiColor: .systemGroupedBackground))
          Divider().ignoresSafeArea()
          PreviewPane()
        }
      } else {
        VStack(spacing: 0) {
          PreviewPane()
            .overlay(alignment: .top) {
              Header(compact: true).padding(.horizontal, 16).padding(.top, 2)
            }
            .frame(height: max(240, geo.size.height * 0.42))
          Divider()
          ControlsList()
          DownloadBar()
        }
      }
    }
    .sheet(isPresented: $app.showPaywall) { PaywallView() }
    .sheet(isPresented: $app.showSettings) { SettingsView() }
    .sheet(isPresented: $app.showPrinter, onDismiss: { app.printerSheetClosed() }) {
      PrinterSheet(firstLaunch: app.printerFirstRun)
    }
    .onChange(of: phase) { _, p in
      if p == .active {
        app.clock = Date()
        Task { await app.subscription.refresh() }
      }
    }
  }
}

/// App name, the model being made, Settings.
private struct Header: View {
  @Environment(AppModel.self) private var app
  let compact: Bool

  var body: some View {
    HStack(alignment: .center) {
      VStack(alignment: .leading, spacing: compact ? -6 : -4) {
        Text("Facet Studio")
          .font(Theme.title(compact ? 38 : 48))
          .accessibilityAddTraits(.isHeader)
        ModelSwitcher()
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.secondary)
      }
      Spacer()
      if compact {
        RoundButton(symbol: "gearshape", label: "Settings") { app.showSettings = true }
      } else {
        Button { app.showSettings = true } label: {
          Image(systemName: "gearshape").font(.title3).frame(width: 44, height: 44)
        }
        .accessibilityLabel("Settings")
      }
    }
  }
}

/// With one model it is a label; from the second model on it becomes a menu.
private struct ModelSwitcher: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    @Bindable var app = app
    if ModelKind.allCases.count > 1 {
      Menu {
        Picker("Model", selection: $app.kind) {
          ForEach(ModelKind.allCases) { k in Label(k.title, systemImage: k.symbol).tag(k) }
        }
      } label: {
        HStack(spacing: 4) {
          Label(app.kind.title, systemImage: app.kind.symbol)
          Image(systemName: "chevron.down").font(.caption.weight(.bold))
        }
      }
    } else {
      Label(app.kind.title, systemImage: app.kind.symbol)
    }
  }
}

/// The settings list of the current model.
private struct ControlsList: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    ScrollViewReader { proxy in
      Form {
        switch app.kind {
        case .lampShade: LampShadeSections()
        case .bowl: VesselSections(kind: .bowl)
        case .container: VesselSections(kind: .container)
        case .box: BoxSections()
        }
      }
      .scrollDismissesKeyboard(.interactively)
      .task {
        guard app.scene?.sheet == .details else { return }
        try? await Task.sleep(for: .milliseconds(400))
        proxy.scrollTo("details", anchor: .top)
      }
    }
  }
}
