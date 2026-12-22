import Foundation

/// Fixed screens for the App Store screenshots: the app starts with `-storeScene <name>`
/// (store-shots.yml), shows that design, saves nothing and never asks the App Store.
public struct StoreScene: Sendable, Equatable {
  public enum Sheet: Sendable, Equatable { case none, paywall, details }

  public let name: String
  public let design: LampShade
  public let sheet: Sheet
  public var place: PreviewPlace = .printer
  public var lampOn = true

  public static let all: [StoreScene] = [
    StoreScene(name: "globe", design: LampShade(shape: .globe, diameter: 180, poly: 3, wall: 1.8, bulb: .a60, color: .natural), sheet: .none),
    StoreScene(name: "living", design: LampShade(shape: .bell, diameter: 210, poly: 3, wall: 1.8, bulb: .a60, color: .white), sheet: .none,
               place: .room(.living), lampOn: true),
    StoreScene(name: "twist", design: LampShade(shape: .gem, diameter: 190, poly: 2, wall: 1.8, bulb: .a60, color: .yellow, twist: 40, crystal: 35, seed: 7), sheet: .none),
    StoreScene(name: "bedroom", design: LampShade(shape: .egg, diameter: 150, poly: 4, wall: 1.6, socket: .e14, bulb: .g45, color: .natural),
               sheet: .none, place: .room(.bedroom), lampOn: true),
    StoreScene(name: "kids", design: LampShade(shape: .drum, diameter: 160, poly: 2, wall: 1.8, bulb: .a60, color: .orange, pattern: .panels),
               sheet: .none, place: .room(.kids), lampOn: false),
    StoreScene(name: "hallway", design: LampShade(shape: .cone, diameter: 170, poly: 3, wall: 1.8, bulb: .a60, color: .black, twist: 25, ribs: 10),
               sheet: .none, place: .room(.hallway), lampOn: true),
    StoreScene(name: "egg", design: LampShade(shape: .egg, diameter: 190, poly: 4, wall: 1.8, bulb: .a60, color: .orange), sheet: .none),
    StoreScene(name: "barrel", design: LampShade(shape: .barrel, diameter: 150, poly: 5, wall: 1.6, socket: .e14, bulb: .g45, color: .blue), sheet: .none),
    StoreScene(name: "facets", design: LampShade(shape: .globe, diameter: 210, poly: 6, wall: 2.0, bulb: .g95, color: .green), sheet: .none),
    StoreScene(name: "details", design: LampShade(shape: .egg, diameter: 170, poly: 3, wall: 1.8, bulb: .st64, color: .white), sheet: .details),
    StoreScene(name: "unlimited", design: LampShade(shape: .globe, diameter: 180, poly: 3, wall: 1.8, bulb: .a60, color: .natural), sheet: .paywall),
  ]

  public static func named(_ name: String?) -> StoreScene? {
    guard let name else { return nil }
    return all.first { $0.name == name }
  }
}
