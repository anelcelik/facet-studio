import FacetCore
import Foundation
import Observation

/// The app's state: the model being designed, the printer, the filament price, the free
/// download week and the subscription. Saved on every change (except in screenshot scenes).
@MainActor
@Observable
final class AppModel {
  // Links the paywall and Settings must show (App Review guideline 3.1.2).
  static let privacyURL = URL(string: "https://celikovic.xyz/facet-studio/privacy-policy.html")!
  static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
  static let supportURL = URL(string: "https://celikovic.xyz/facet-studio/support.html")!
  static let contactEmail = "info@celikovic.xyz"

  var kind: ModelKind = .lampShade
  private(set) var lamp: LampShade
  private(set) var bed: PrinterBed
  /// nil: no price entered ("enter a price").
  private(set) var pricePerKg: Double?
  let currencyCode: String
  private(set) var allowance: FreeAllowance
  private var rating: RatingRule

  let subscription = Subscription()
  /// Screenshot scene from `-storeScene <name>`; nothing is saved while it is set.
  let scene: StoreScene?

  var showPaywall = false
  var showSettings = false
  /// The build plate sheet; at first launch it asks before anything else.
  var showPrinter = false
  private(set) var printerFirstRun = false
  /// Line under the download button after a download ("Saved …").
  var status: String?
  var lampOn = true
  /// Printer plate or one of the rooms.
  var place: PreviewPlace = .printer
  /// Bumped to put the 3D view back to its starting angle.
  var recenter = 0
  /// Bumped on every "Surprise me" (for its haptic).
  private(set) var surprises = 0
  /// "Now" for the free-download week; refreshed when the app comes to the front and after a
  /// download, so the button changes when the week is over.
  var clock = Date()

  @ObservationIgnored private var reportCache: LampShadeReport?
  @ObservationIgnored private var fixCache: (lamp: LampShade, bed: PrinterBed, fixes: BulbFixes)?

  init(scene: StoreScene?) {
    self.scene = scene
    currencyCode = Locale.current.currency?.identifier ?? "USD"
    if let scene {
      lamp = scene.design
      bed = .standard
      pricePerKg = Filament.defaultPerKg(currency: currencyCode)
      allowance = FreeAllowance()
      rating = RatingRule()
      subscription.offline = true
      showPaywall = scene.sheet == .paywall
      place = scene.place
      lampOn = scene.lampOn
    } else {
      let stored = Saved.load(PrinterBed.self, key: "bed")
      printerFirstRun = stored == nil
      showPrinter = stored == nil
      let savedBed = (stored ?? .standard).clamped()
      bed = savedBed
      lamp = (Saved.load(LampShade.self, key: "lampShade") ?? .standard).clamped(to: savedBed)
      pricePerKg = Saved.load(Double?.self, key: "pricePerKg") ?? Filament.defaultPerKg(currency: currencyCode)
      allowance = Keychain.load(FreeAllowance.self, account: "freeAllowance") ?? FreeAllowance()
      rating = Saved.load(RatingRule.self, key: "rating") ?? RatingRule()
    }
  }

  func start() {
    subscription.start()
  }

  // MARK: Design

  var lampReport: LampShadeReport {
    let d = lamp, b = bed  // read here so views follow both
    if let r = reportCache, r.design == d, r.bed == b { return r }
    let r = LampShadeReport(design: d, bed: b)
    reportCache = r
    return r
  }

  func updateLamp(_ change: (inout LampShade) -> Void) {
    var d = lamp
    change(&d)
    d = d.clamped(to: bed)
    guard d != lamp else { return }
    lamp = d
    status = nil
    if scene == nil { Saved.save(lamp, key: "lampShade") }
  }

  /// A random shape, style, facets, twist, height, pattern, surface and colour; size, wall, socket and bulb
  /// stay. If the bulb no longer fits, the shade grows until it does (when the plate allows).
  func surprise() {
    surprises += 1
    updateLamp { d in
      d.shape = ShadeShape.allCases.filter { $0 != d.shape }.randomElement() ?? d.shape
      d.poly = Int.random(in: 1...Level.all.count)
      d.twist = Bool.random() ? 0 : Int.random(in: 2...12) * 5
      d.stretch = Int.random(in: 17...26) * 5
      d.pattern = Int.random(in: 0..<3) == 0 ? .panels : .diamonds
      d.ribs = Int.random(in: 0..<4) == 0 ? Int.random(in: 3...8) * 2 : 0
      d.waves = Int.random(in: 0..<5) == 0 ? Int.random(in: 4...10) : 0
      d.crystal = Int.random(in: 0..<4) == 0 ? Int.random(in: 4...12) * 5 : 0
      d.seed = Int.random(in: 1...999_999)
      // Half the time a smooth finish, with settings that print without supports.
      d.finish = Bool.random() ? .lowPoly : [Finish.smooth, .fluted, .spiral, .ripple, .knurled].randomElement()!
      d.grooves = Int.random(in: 12...28)
      d.depth = Int.random(in: 2...5)
      d.ripples = Int.random(in: 2...6)
      d.spin = Int.random(in: 2...8) * 15
      d.color = ShadeColor.allCases.filter { $0 != d.color }.randomElement() ?? d.color
    }
    if lampReport.bulbProblem != nil, let size = bulbFixes.size {
      updateLamp { $0.diameter = size }
    }
  }

  struct BulbFixes {
    /// Smallest size at which the bulb fits.
    var size: Int?
    /// Biggest other bulb that fits the shade as it is.
    var bulb: BulbKind?
  }

  /// Ways out when the bulb doesn't fit (worked out once per design).
  var bulbFixes: BulbFixes {
    let d = lamp, b = bed
    if let c = fixCache, c.lamp == d, c.bed == b { return c.fixes }
    let bulb = BulbKind.allCases
      .filter { k in
        guard k != d.bulb else { return false }
        var t = d
        t.bulb = k
        return LampShadeReport(design: t, bed: b).bulbProblem == nil
      }
      .max { $0.spec.diameter < $1.spec.diameter }
    let fixes = BulbFixes(size: d.diameterForBulb(bed: b), bulb: bulb)
    fixCache = (d, b, fixes)
    return fixes
  }

  func setBed(_ b: PrinterBed) {
    bed = b.clamped()
    lamp = lamp.clamped(to: bed)
    if scene == nil {
      Saved.save(bed, key: "bed")
      Saved.save(lamp, key: "lampShade")
    }
  }

  /// The plate sheet closed: from now on the plate counts as set, even if the default was kept.
  func printerSheetClosed() {
    printerFirstRun = false
    if scene == nil { Saved.save(bed, key: "bed") }
  }

  func setPrice(_ p: Double?) {
    pricePerKg = p.flatMap { $0 >= 0 && $0.isFinite ? $0 : nil }
    if scene == nil { Saved.save(pricePerKg, key: "pricePerKg") }
  }

  /// Material cost in the user's currency, whole units for currencies with big numbers (Kč, ¥).
  func costText(_ estimate: PrintEstimate) -> String? {
    guard let p = pricePerKg else { return nil }
    let digits = p >= 100 ? 0 : 2
    return estimate.cost(pricePerKg: p).formatted(.currency(code: currencyCode).precision(.fractionLength(digits)))
  }

  var currencySymbol: String {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.currencyCode = currencyCode
    return f.currencySymbol ?? currencyCode
  }

  // MARK: Downloads

  enum DownloadState: Equatable {
    case unlimited
    case free
    /// This week's free design again: free.
    case freeAgain(nextFree: Date)
    /// Free download used on another design.
    case locked(nextFree: Date)
  }

  var currentKey: String { lamp.geometryKey }

  var downloadState: DownloadState {
    if subscription.isActive { return .unlimited }
    switch allowance.status(design: currentKey, now: clock) {
    case .available: return .free
    case .sameDesign(let next): return .freeAgain(nextFree: next)
    case .used(let next): return .locked(nextFree: next)
    }
  }

  var fileName: String { lamp.fileBase + ".stl" }

  /// Writes the STL for the current design to a temporary file for Save to Files / Share.
  func makeFile() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("STL", isDirectory: true)
    try? FileManager.default.removeItem(at: dir)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent(fileName)
    try lampReport.model.stlData().write(to: url, options: .atomic)
    return url
  }

  /// After Save to Files or the share sheet closed. Returns true when it's a good moment for
  /// the rating sheet.
  func downloadFinished(completed: Bool, shared: Bool) -> Bool {
    clock = Date()
    guard completed else { return false }
    status = (shared ? "Shared " : "Saved ") + fileName
    guard scene == nil else { return false }
    if !subscription.isActive {
      allowance.record(design: currentKey, now: clock)
      Keychain.save(allowance, account: "freeAllowance")
    }
    let ask = rating.downloadFinished(now: Date())
    Saved.save(rating, key: "rating")
    return ask
  }

  static func whenText(_ date: Date) -> String {
    date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
  }
}
