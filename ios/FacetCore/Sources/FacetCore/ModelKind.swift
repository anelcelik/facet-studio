import Foundation

/// The kinds of printable models the app makes. 1.0 has the lamp shade; a bowl, vase and others
/// get their own case, design type and controls later. Downloads, the weekly free one and the
/// subscription are shared by all of them.
public enum ModelKind: String, CaseIterable, Codable, Sendable, Identifiable {
  case lampShade

  public var id: String { rawValue }

  public var title: String {
    switch self {
    case .lampShade: "Lamp Shade"
    }
  }

  /// SF Symbol for menus.
  public var symbol: String {
    switch self {
    case .lampShade: "lamp.table"
    }
  }

  public var blurb: String {
    switch self {
    case .lampShade: "Low-poly shade for a standard E27 or E14 lamp socket."
    }
  }
}
