import Foundation

/// The rooms the preview can show a shade in, at real size. Each room hangs or stands the
/// shade the way it is usually used there.
public enum RoomKind: String, CaseIterable, Codable, Sendable, Identifiable {
  case living, kids, hallway, bedroom
  public var id: String { rawValue }

  public var label: String {
    switch self {
    case .living: "Living room"
    case .kids: "Kids' room"
    case .hallway: "Hallway"
    case .bedroom: "Bedroom"
    }
  }

  public var symbol: String {
    switch self {
    case .living: "sofa"
    case .kids: "teddybear"
    case .hallway: "door.left.hand.open"
    case .bedroom: "bed.double"
    }
  }

  public enum Mount: Sendable, Equatable {
    /// Hanging from the ceiling by its cord, plate up (`count` in a row).
    case pendant(count: Int)
    /// On a table-lamp base, plate down.
    case table(count: Int)
  }

  public var mount: Mount {
    switch self {
    case .living: .pendant(count: 1)
    case .kids: .table(count: 1)
    case .hallway: .pendant(count: 3)
    case .bedroom: .table(count: 2)
    }
  }

  /// "Hanging over the coffee table" etc., for VoiceOver and the caption.
  public var where_: String {
    switch self {
    case .living: "hanging over the coffee table"
    case .kids: "as a desk lamp"
    case .hallway: "three in a row along the hallway"
    case .bedroom: "as bedside lamps"
    }
  }
}

extension RoomKind {
  /// Shown under every room: it's a picture, not a promise.
  public static let exampleNote = "Example only. Your real lamp can look different: it depends on how it prints, the filament and its colour, the bulb, and your room's light."
  public static let exampleShort = "Example only: real lamps can look different."
}

/// What the preview shows: the printer plate or a room.
public enum PreviewPlace: Hashable, Sendable {
  case printer
  case room(RoomKind)
}
