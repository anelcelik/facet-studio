import Foundation

/// One free STL download per week without the subscription.
///
/// The week runs from the free download: 7 days after it the next one is free. Downloading the
/// same design again inside that week (to AirDrop it after saving it, say) is free too and doesn't
/// restart the week. The app keeps this in the Keychain so deleting the app doesn't reset it.
public struct FreeAllowance: Codable, Equatable, Sendable {
  public static let week: TimeInterval = 7 * 24 * 60 * 60

  public var lastFreeDownload: Date?
  /// `LampShade.geometryKey` of that download.
  public var lastFreeDesign: String?

  public init(lastFreeDownload: Date? = nil, lastFreeDesign: String? = nil) {
    self.lastFreeDownload = lastFreeDownload
    self.lastFreeDesign = lastFreeDesign
  }

  public enum Status: Equatable, Sendable {
    /// This week's free download hasn't been used.
    case available
    /// Used on this very design: downloading it again is free.
    case sameDesign(nextFree: Date)
    /// Used on another design; the next free one is at `nextFree`.
    case used(nextFree: Date)
  }

  public func nextFree(now: Date) -> Date? {
    guard let last = lastFreeDownload else { return nil }
    let next = last.addingTimeInterval(Self.week)
    return next > now ? next : nil
  }

  public func status(design: String, now: Date) -> Status {
    guard let next = nextFree(now: now) else { return .available }
    return design == lastFreeDesign ? .sameDesign(nextFree: next) : .used(nextFree: next)
  }

  public func canDownloadFree(design: String, now: Date) -> Bool {
    if case .used = status(design: design, now: now) { return false }
    return true
  }

  /// Call after a free download went through. A repeat of the same design in the same week
  /// changes nothing.
  public mutating func record(design: String, now: Date) {
    if case .available = status(design: design, now: now) {
      lastFreeDownload = now
      lastFreeDesign = design
    }
  }
}

/// When to show Apple's rating sheet: after a download that worked, from the second one on,
/// at most every 120 days (iOS adds its own limit of three times a year).
public struct RatingRule: Codable, Equatable, Sendable {
  public static let gap: TimeInterval = 120 * 24 * 60 * 60
  public var downloads = 0
  public var lastAsked: Date?

  public init(downloads: Int = 0, lastAsked: Date? = nil) {
    self.downloads = downloads
    self.lastAsked = lastAsked
  }

  /// Counts the download and says whether to ask now (and remembers that it did).
  public mutating func downloadFinished(now: Date) -> Bool {
    downloads += 1
    guard downloads >= 2 else { return false }
    if let last = lastAsked, now.timeIntervalSince(last) < Self.gap { return false }
    lastAsked = now
    return true
  }
}
