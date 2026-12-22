import Foundation

/// Filament and time for any solid model, from its volume in mm³. Every model in the app
/// prints with solid walls, so the volume is close to what the slicer uses.
public struct PrintEstimate: Sendable, Equatable {
  public let volume: Double
  public init(volume: Double) { self.volume = volume }

  public var grams: Double { volume / 1000 * Filament.plaDensity }
  public var meters: Double {
    let r = Filament.diameter / 2
    return volume / (Double.pi * r * r) / 1000
  }
  public func cost(pricePerKg: Double) -> Double { grams / 1000 * pricePerKg }

  /// 0.2 mm layers on a stock PLA profile: real average flow incl. slower outer walls,
  /// acceleration and travel lands at about 9–13 mm³/s. Minutes, rounded to 5.
  public var minutes: (fast: Int, slow: Int) {
    func m(_ s: Double) -> Int { Int((s / 300).rounded()) * 5 }
    return (m(volume / 13), m(volume / 9))
  }

  public var filamentText: String { "~\(Int(grams.rounded())) g, ~" + String(format: "%.1f", meters) + " m" }
  public var timeText: String { Self.hoursMinutes(minutes.fast) + " – " + Self.hoursMinutes(minutes.slow) }

  public static func hoursMinutes(_ minutes: Int) -> String {
    "\(minutes / 60) h " + String(format: "%02d", minutes % 60) + " min"
  }
}

/// PLA, 1.75 mm.
public enum Filament {
  /// g/cm³
  public static let plaDensity = 1.24
  /// mm
  public static let diameter = 1.75

  /// A starting price per kg in the user's currency (they can type their own).
  public static func defaultPerKg(currency: String?) -> Double {
    switch (currency ?? "").uppercased() {
    case "USD", "EUR", "CHF": 20
    case "GBP": 18
    case "CAD": 28
    case "AUD", "NZD": 32
    case "CZK": 500
    case "PLN": 80
    case "HUF": 8000
    case "RON": 100
    case "BAM": 40
    case "RSD": 2400
    case "SEK", "NOK": 230
    case "DKK": 150
    case "JPY": 3000
    case "KRW": 28000
    case "INR": 1500
    case "BRL": 120
    case "MXN": 400
    case "TRY": 700
    case "ZAR": 350
    default: 20
    }
  }
}
