import FacetCore
import StoreKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Two ways to get the STL: "Download STL" saves it with Apple's Save to Files screen
/// (iCloud Drive, On My iPhone, any folder); "Share" opens the share sheet (Mail, Notes,
/// Messages, AirDrop, and printer or slicer apps that open STL files). Either one uses the free
/// download of the week, and only when the file really went somewhere.
struct DownloadBar: View {
  @Environment(AppModel.self) private var app
  @Environment(\.requestReview) private var requestReview
  @State private var shareAnchor: CGRect = .zero
  @State private var error: String?
  /// Set while "Bulb too big, are you sure?" is open.
  @State private var bulbCheck: Way?

  var body: some View {
    let state = app.downloadState
    VStack(spacing: 8) {
      HStack(spacing: 10) {
        Button { go(.save) } label: {
          Label("Download STL", systemImage: state.isLocked ? "lock.fill" : "arrow.down.to.line")
            .font(.headline)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(AmberButtonStyle())
        .accessibilityHint("Saves the STL file with Save to Files")

        Button { go(.share) } label: {
          Label("Share", systemImage: "square.and.arrow.up")
            .font(.headline)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
        }
        .buttonStyle(OutlineButtonStyle())
        .accessibilityHint("Send the STL file to Mail, Notes, Messages, AirDrop or your printer's app")
        .background(GeometryReader { g in
          Color.clear
            .onAppear { shareAnchor = g.frame(in: .global) }
            .onChange(of: g.frame(in: .global)) { _, f in shareAnchor = f }
        })
      }

      caption(state)
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 16)
    .padding(.top, 12)
    .padding(.bottom, 8)
    .background(.bar)
    .overlay(alignment: .top) { Divider() }
    .alert("Bulb too big", isPresented: Binding(get: { bulbCheck != nil }, set: { if !$0 { bulbCheck = nil } }),
           presenting: bulbCheck) { way in
      Button(way == .save ? "Download Anyway" : "Share Anyway") {
        // After the alert has gone, so the next screen can open.
        Task {
          try? await Task.sleep(for: .milliseconds(350))
          go(way, confirmed: true)
        }
      }
      if let size = app.bulbFixes.size {
        Button("Make It Fit (Ø \(size) mm)") { app.updateLamp { $0.diameter = size } }
      }
      Button("Cancel", role: .cancel) {}
    } message: { way in
      Text("\(app.lampReport.bulbWarning ?? "") Are you sure you want to \(way == .save ? "download" : "share") it like this?")
    }
  }

  @ViewBuilder private func caption(_ state: AppModel.DownloadState) -> some View {
    if let error {
      Text(error).foregroundStyle(Theme.warn)
    } else if let status = app.status {
      Label(status, systemImage: "checkmark.circle.fill").labelStyle(.titleAndIcon)
    } else {
      switch state {
      case .unlimited:
        Label("Unlimited downloads", systemImage: "infinity")
      case .free:
        Text("1 free STL a week. This one is free.")
      case .freeAgain:
        Text("You got this design this week, so saving or sharing it again is free.")
      case .locked(let next):
        Text("Next free STL: \(AppModel.whenText(next)). \(Text("Or go Unlimited.").foregroundStyle(Theme.accentText).bold())")
      }
    }
  }

  private enum Way { case save, share }

  private func go(_ way: Way, confirmed: Bool = false) {
    error = nil
    if app.downloadState.isLocked {
      app.showPaywall = true
      return
    }
    if !confirmed && app.lampReport.bulbProblem != nil {
      bulbCheck = way
      return
    }
    let url: URL
    do { url = try app.makeFile() } catch {
      self.error = "Couldn't make the file. Please try again."
      return
    }
    let done: (Bool) -> Void = { completed in
      if app.downloadFinished(completed: completed, shared: way == .share) { requestReview() }
    }
    switch way {
    case .save: Exporter.saveToFiles(url, done: done)
    case .share: Exporter.share(url, anchor: shareAnchor, done: done)
    }
  }
}

extension AppModel.DownloadState {
  var isLocked: Bool { if case .locked = self { return true } else { return false } }
}

struct AmberButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(Theme.amberInk)
      .background(Theme.amber.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

struct OutlineButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(Theme.accentText)
      .background(Theme.amber.opacity(configuration.isPressed ? 0.22 : 0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.amber, lineWidth: 1.5))
      .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

/// UIKit's Save to Files screen and share sheet, shown from the top-most screen.
@MainActor
enum Exporter {
  private static var pickerDelegate: PickerDelegate?

  static func saveToFiles(_ url: URL, done: @escaping (Bool) -> Void) {
    guard let top = topController() else { done(false); return }
    let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    let delegate = PickerDelegate { saved in
      pickerDelegate = nil
      done(saved)
    }
    pickerDelegate = delegate
    picker.delegate = delegate
    top.present(picker, animated: true)
  }

  static func share(_ url: URL, anchor: CGRect, done: @escaping (Bool) -> Void) {
    guard let top = topController() else { done(false); return }
    let sheet = UIActivityViewController(activityItems: [STLItem(url: url)], applicationActivities: nil)
    sheet.completionWithItemsHandler = { _, completed, _, _ in done(completed) }
    if let pop = sheet.popoverPresentationController {
      pop.sourceView = top.view
      pop.sourceRect = anchor == .zero
        ? CGRect(x: top.view.bounds.maxX - 80, y: top.view.bounds.maxY - 80, width: 1, height: 1)
        : top.view.convert(anchor, from: nil)
      pop.permittedArrowDirections = [.down, .up]
    }
    top.present(sheet, animated: true)
  }

  private static func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first,
          var top = window.rootViewController else { return nil }
    while let next = top.presentedViewController { top = next }
    return top
  }
}

private final class PickerDelegate: NSObject, UIDocumentPickerDelegate {
  let done: (Bool) -> Void
  init(done: @escaping (Bool) -> Void) { self.done = done }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { done(true) }
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { done(false) }
}

/// The STL for the share sheet: the file itself (so Mail attaches it and STL apps offer to
/// open it), typed as an STL model, with its name as the subject line.
private final class STLItem: NSObject, UIActivityItemSource {
  let url: URL
  init(url: URL) { self.url = url }

  func activityViewControllerPlaceholderItem(_ c: UIActivityViewController) -> Any { url }
  func activityViewController(_ c: UIActivityViewController, itemForActivityType t: UIActivity.ActivityType?) -> Any? { url }
  func activityViewController(_ c: UIActivityViewController, subjectForActivityType t: UIActivity.ActivityType?) -> String {
    url.deletingPathExtension().lastPathComponent
  }
  func activityViewController(_ c: UIActivityViewController, dataTypeIdentifierForActivityType t: UIActivity.ActivityType?) -> String {
    UTType(filenameExtension: "stl")?.identifier ?? "public.data"
  }
}
