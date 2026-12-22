import Foundation

/// The kinds of printable models the app makes. 1.0 has the lamp shade; a bowl, vase and others
/// get their own case, design type and controls later. Downloads, the weekly free one and the
/// subscription are shared by all of them.
public enum ModelKind: String, CaseIterable, Codable, Sendable, Identifiable {
  case lampShade, bowl, container, box

  public var id: String { rawValue }

  public var title: String {
    switch self {
    case .lampShade: "Lamp Shade"
    case .bowl: "Bowl"
    case .container: "Container"
    case .box: "Box"
    }
  }

  /// SF Symbol for menus.
  public var symbol: String {
    switch self {
    case .lampShade: "lamp.table"
    case .bowl: "circle.bottomhalf.filled"
    case .container: "cylinder"
    case .box: "shippingbox"
    }
  }

  public var blurb: String {
    switch self {
    case .lampShade: "Shade for a standard E27 or E14 lamp socket."
    case .bowl: "Round bowl, with a lid if you like."
    case .container: "Round container, with a lid, that can stack."
    case .box: "Box with rounded corners, with a lid, that can stack."
    }
  }
}
