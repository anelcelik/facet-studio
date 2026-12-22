import Foundation

/// The fixed numbers behind the lamp shade (all in millimetres), as on the web page.
public enum LampSpec {
  /// Bottom mounting plate thickness.
  public static let plate = 3.0
  /// Plate left between the socket hole and the inner wall, at least.
  public static let plateRing = 3.0
  /// Segments of the round socket hole.
  public static let holeSegments = 96
  /// Wall slider range and step.
  public static let wallRange: ClosedRange<Double> = 1.2...3.0
  public static let wallStep = 0.2
  /// No shade smaller than this, whatever the socket; the real smallest is where the socket
  /// hole still fits the plate, the largest where the shade still fits the printer.
  public static let minDiameter = 60
  /// Nor bigger than this, however big the printer.
  public static let maxDiameter = 500
  /// Custom socket hole range.
  public static let customHoleRange: ClosedRange<Double> = 20...60
}

/// Poly level 1...6: sides around and rows up.
public struct Level: Sendable, Equatable {
  public let sides: Int
  public let rows: Int
  public static let all: [Level] = [
    Level(sides: 6, rows: 3), Level(sides: 7, rows: 4), Level(sides: 8, rows: 5),
    Level(sides: 10, rows: 6), Level(sides: 12, rows: 7), Level(sides: 14, rows: 8),
  ]
  public static func of(_ poly: Int) -> Level { all[max(1, min(all.count, poly)) - 1] }
}

public enum ShadeShape: String, CaseIterable, Codable, Sendable, Identifiable {
  // The first three are the web page's; the rest were added in the app.
  case globe, egg, barrel, bell, cone, drum, gem, hourglass
  public var id: String { rawValue }
  public var label: String {
    switch self {
    case .globe: "Globe"
    case .egg: "Egg"
    case .barrel: "Barrel"
    case .bell: "Bell"
    case .cone: "Cone"
    case .drum: "Drum"
    case .gem: "Gem"
    case .hourglass: "Hourglass"
    }
  }

  /// The outline from the bed up: rings + 1 points of (radius, height) in units of R = D/2.
  /// The widest ring is always r = 1, so the size is the shade's real width. The added shapes
  /// keep their walls within about 40° of upright so they print without supports.
  public func rings(_ n: Int) -> [(r: Double, z: Double)] {
    let d2r = Double.pi / 180
    var out: [(r: Double, z: Double)] = []
    switch self {
    case .globe:
      let tb = 40 * d2r, tt = 136 * d2r
      for i in 0...n {
        let th = tb + (tt - tb) * Double(i) / Double(n)
        out.append((sin(th), cos(tb) - cos(th)))
      }
    case .egg:
      let tb = 40 * d2r, tt = 140 * d2r, c = 1.3
      let zmax = c * (cos(tb) - cos(tt))
      for i in 0...n {
        let th = tb + (tt - tb) * Double(i) / Double(n)
        let z = c * (cos(tb) - cos(th))
        out.append((sin(th) * (1 - 0.1 * z / zmax), z))
      }
    case .barrel:
      for i in 0...n {
        let u = Double(i) / Double(n)
        let a = u < 0.5 ? 0.38 : 0.28
        out.append((1 - a * (2 * u - 1) * (2 * u - 1), 1.6 * u))
      }
    case .bell:
      // Narrow at the plate, flaring out to the rim.
      for i in 0...n {
        let u = Double(i) / Double(n)
        out.append((0.46 + 0.54 * pow(u, 1.7), 1.3 * u))
      }
    case .cone:
      for i in 0...n {
        let u = Double(i) / Double(n)
        out.append((0.5 + 0.5 * u, 1.25 * u))
      }
    case .drum:
      for i in 0...n {
        out.append((1, 1.4 * Double(i) / Double(n)))
      }
    case .gem:
      // Widest a third of the way up, then a long taper: a cut stone.
      for i in 0...n {
        let u = Double(i) / Double(n), k = 0.34
        let r = u < k ? 0.72 + 0.28 * (u / k) : 1 - 0.36 * ((u - k) / (1 - k))
        out.append((r, 1.45 * u))
      }
    case .hourglass:
      for i in 0...n {
        let u = Double(i) / Double(n)
        out.append((1 - 0.3 * sin(Double.pi * u), 1.5 * u))
      }
    }
    return out
  }
}

/// How the facets meet: every other row turned by half a facet (triangles, as on the web
/// page), or rows lined up (flat panels).
public enum FacetPattern: String, CaseIterable, Codable, Sendable, Identifiable {
  case diamonds, panels
  public var id: String { rawValue }
  public var label: String {
    switch self {
    case .diamonds: "Diamonds"
    case .panels: "Panels"
    }
  }
}

/// The look of the surface. Low-poly is the web page's faceted shade; the others are smooth,
/// finely meshed surfaces with a pattern pressed into them.
public enum Finish: String, CaseIterable, Codable, Sendable, Identifiable {
  case lowPoly, smooth, fluted, spiral, ripple, knurled
  public var id: String { rawValue }
  public var label: String {
    switch self {
    case .lowPoly: "Low-poly"
    case .smooth: "Smooth"
    case .fluted: "Fluted"
    case .spiral: "Spiral"
    case .ripple: "Ripple"
    case .knurled: "Knurled"
    }
  }
  public var blurb: String {
    switch self {
    case .lowPoly: "Flat facets, like cut paper."
    case .smooth: "Perfectly round, like a classic shade."
    case .fluted: "Soft grooves running up, like a column."
    case .spiral: "Grooves that wind around the shade."
    case .ripple: "Soft waves around the shade."
    case .knurled: "A fine raised diamond texture."
    }
  }
}

/// The shape options beyond the web page's. `.plain` makes exactly the web page's shade.
public struct ShadeStyle: Sendable, Equatable, Hashable {
  /// Degrees the top ring is turned against the bottom one.
  public var twist: Double
  /// Height as a share of the shape's own height (1 = as designed).
  public var stretch: Double
  public var pattern: FacetPattern
  /// Rib depth as a share of each ring's radius: a corner is added in the middle of every
  /// facet and pushed in, so the shade gets a pointed rib at every original corner.
  public var ribs: Double
  /// Every other row pulled in by this share of its radius: folds like an accordion.
  public var waves: Double
  /// 0...1: how much the corners are moved at random (in, and sideways), from `seed`.
  public var crystal: Double
  public var seed: UInt64
  /// The finish, and its settings (used by the finishes that have them): grooves or bumps
  /// around, pattern depth as a share of the radius, ripples up, and the spiral's turn.
  public var finish: Finish
  public var grooves: Int
  public var depth: Double
  public var ripples: Int
  public var spin: Double

  public init(twist: Double = 0, stretch: Double = 1, pattern: FacetPattern = .diamonds,
              ribs: Double = 0, waves: Double = 0, crystal: Double = 0, seed: UInt64 = 0,
              finish: Finish = .lowPoly, grooves: Int = 20, depth: Double = 0.04, ripples: Int = 4,
              spin: Double = 90) {
    self.twist = twist; self.stretch = stretch; self.pattern = pattern
    self.ribs = ribs; self.waves = waves; self.crystal = crystal; self.seed = seed
    self.finish = finish; self.grooves = grooves; self.depth = depth; self.ripples = ripples; self.spin = spin
  }
  public static let plain = ShadeStyle()

  public static let twistRange: ClosedRange<Int> = 0...90
  public static let twistStep = 5
  public static let heightRange: ClosedRange<Int> = 70...150
  public static let heightStep = 5
  /// Ribs and waves in % of the radius, crystal in %.
  public static let ribsRange: ClosedRange<Int> = 0...20
  public static let ribsStep = 2
  public static let wavesRange: ClosedRange<Int> = 0...15
  public static let wavesStep = 1
  public static let crystalRange: ClosedRange<Int> = 0...100
  public static let crystalStep = 5
  public static let groovesRange: ClosedRange<Int> = 8...40
  public static let depthRange: ClosedRange<Int> = 1...8
  public static let ripplesRange: ClosedRange<Int> = 2...10
  public static let spinRange: ClosedRange<Int> = 15...180
  public static let spinStep = 15

  /// Corners around and rows up. Low-poly: the poly level. The other finishes are meshed
  /// finely enough for their pattern (at most 240 × 72).
  public func grid(poly: Int) -> (sides: Int, rows: Int) {
    switch finish {
    case .lowPoly:
      let l = Level.of(poly)
      return (l.sides, l.rows)
    case .smooth: return (96, 40)
    case .fluted: return (min(240, max(96, grooves * 8)), 40)
    case .spiral: return (min(240, max(96, grooves * 8)), 72)
    case .knurled: return (min(240, max(96, grooves * 8)), 64)
    case .ripple: return (96, min(96, max(40, ripples * 8)))
    }
  }

  /// How far in (share of the ring's radius, 0...depth) the surface is pressed at angle `th`
  /// and height `u` (0 at the bed, 1 at the rim). `heightRatio` is height ÷ radius, so
  /// knurled diamonds come out about as tall as wide. The pattern runs down to the plate.
  public func press(_ th: Double, _ u: Double, heightRatio: Double) -> Double {
    let k = Double(grooves)
    let d: Double
    switch finish {
    case .lowPoly, .smooth: return 0
    case .fluted: d = 0.5 * (1 - cos(k * th))
    case .spiral: d = 0.5 * (1 - cos(k * (th - spin * Double.pi / 180 * u)))
    case .ripple: d = 0.5 * (1 - cos(2 * Double.pi * Double(ripples) * u))
    case .knurled:
      let m = max(2, (k * heightRatio / (2 * Double.pi * 0.85)).rounded())
      let a = k * th, b = 2 * Double.pi * m * u
      d = 0.5 * (pow(sin((a + b) / 2), 2) + pow(sin((a - b) / 2), 2))
    }
    return depth * d
  }
}

/// Small, fast, repeatable random numbers (SplitMix64): the same seed gives the same crystal.
struct SplitMix {
  var state: UInt64
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
  /// 0..<1
  mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }
}

/// Lamp socket: the hole for its shade ring, how far the socket body reaches above the plate,
/// the bulb base radius, and how much lower the bulb sits than in an E27.
public struct SocketSpec: Sendable, Equatable {
  public let hole: Double
  public let top: Double
  public let base: Double
  public let drop: Double
}

public enum SocketKind: String, CaseIterable, Codable, Sendable, Identifiable {
  case e27, e14, m10, custom
  public var id: String { rawValue }

  public static let e27Spec = SocketSpec(hole: 41, top: 22, base: 14, drop: 0)
  public static let e14Spec = SocketSpec(hole: 29, top: 18, base: 10, drop: 6)
  /// Pendant sets and lamp bases with an M10 threaded tube: the tube goes through a 10.5 mm
  /// hole and the whole E27 socket (about 70 mm with its nut) sits inside the shade, so the
  /// bulb is 48 mm further in than with the E27 shade ring.
  public static let m10Spec = SocketSpec(hole: 10.5, top: 70, base: 14, drop: -48)

  public var label: String {
    switch self {
    case .e27: "E27 big socket"
    case .e14: "E14 small socket"
    case .m10: "Pendant cord (M10)"
    case .custom: "Custom hole"
    }
  }

  public var shortName: String {
    switch self {
    case .e27: "E27"
    case .e14: "E14"
    case .m10: "M10"
    case .custom: "Custom"
    }
  }

  /// A custom hole uses the E27 socket body from 35 mm up, the E14 one below.
  public func spec(customHole: Double) -> SocketSpec {
    switch self {
    case .e27: return Self.e27Spec
    case .e14: return Self.e14Spec
    case .m10: return Self.m10Spec
    case .custom:
      let h = min(LampSpec.customHoleRange.upperBound, max(LampSpec.customHoleRange.lowerBound, customHole))
      let body = h >= 35 ? Self.e27Spec : Self.e14Spec
      return SocketSpec(hole: h, top: body.top, base: body.base, drop: body.drop)
    }
  }
}

/// Light bulbs: glass diameter, glass top above the plate (in an E27), vertical stretch of the
/// glass (ST64 is taller than round) and neck radius.
public struct BulbSpec: Sendable, Equatable {
  public let diameter: Double
  public let top: Double
  public let stretch: Double
  public let neck: Double
}

public enum BulbKind: String, CaseIterable, Codable, Sendable, Identifiable {
  case a60, g45, st64, g95, g125
  public var id: String { rawValue }

  public var spec: BulbSpec {
    switch self {
    case .a60: BulbSpec(diameter: 60, top: 102, stretch: 1, neck: 20)
    case .g45: BulbSpec(diameter: 45, top: 75, stretch: 1, neck: 15)
    case .st64: BulbSpec(diameter: 64, top: 137, stretch: 1.45, neck: 18)
    case .g95: BulbSpec(diameter: 95, top: 132, stretch: 1, neck: 20)
    case .g125: BulbSpec(diameter: 125, top: 167, stretch: 1, neck: 22)
    }
  }

  public var label: String {
    switch self {
    case .a60: "A60 classic"
    case .g45: "G45 mini globe"
    case .st64: "ST64 Edison"
    case .g95: "G95 globe"
    case .g125: "G125 big globe"
    }
  }

  public var code: String {
    switch self {
    case .a60: "A60"
    case .g45: "G45"
    case .st64: "ST64"
    case .g95: "G95"
    case .g125: "G125"
    }
  }
}

/// Preview colours (the STL has no colour; this only shows how a filament would look).
public enum ShadeColor: String, CaseIterable, Codable, Sendable, Identifiable {
  case natural, white, black, grey, red, orange, yellow, green, blue
  public var id: String { rawValue }
  public var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

  /// sRGB 0xRRGGBB. Natural is lighter on a light background than on a dark one.
  public func hex(dark: Bool) -> UInt32 {
    switch self {
    case .natural: dark ? 0xD9D7D0 : 0xECEBE6
    case .white: 0xFAFAF8
    case .black: 0x26272A
    case .grey: 0x8C9096
    case .red: 0xC8312B
    case .orange: 0xE8772E
    case .yellow: 0xF2C230
    case .green: 0x3E8E4F
    case .blue: 0x2F5FB3
    }
  }

  /// Edge lines: light on dark filament, dark on light filament.
  public func edgeHex(dark: Bool) -> UInt32 {
    let c = hex(dark: dark)
    let r = Double((c >> 16) & 0xFF) / 255, g = Double((c >> 8) & 0xFF) / 255, b = Double(c & 0xFF) / 255
    let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    return lum < 0.25 ? 0xC9CDD2 : 0x1E2228
  }
}

/// The printer's build volume in mm.
public struct PrinterBed: Codable, Hashable, Sendable {
  public var x: Double
  public var y: Double
  public var z: Double
  public init(x: Double, y: Double, z: Double) { self.x = x; self.y = y; self.z = z }

  public static let standard = PrinterBed(x: 220, y: 220, z: 250)
  /// Common plate sizes for the picker (plain sizes, no printer names); anything else is
  /// typed in as the user's own size.
  public static let presets: [PrinterBed] = [
    PrinterBed(x: 180, y: 180, z: 180),
    PrinterBed(x: 220, y: 220, z: 250),
    PrinterBed(x: 235, y: 235, z: 250),
    PrinterBed(x: 256, y: 256, z: 256),
    PrinterBed(x: 300, y: 300, z: 300),
    PrinterBed(x: 350, y: 350, z: 350),
  ]
  /// What can be entered for each side, mm.
  public static let sideRange: ClosedRange<Double> = 80...600
  /// Room left on the plate around a model (2.5 mm a side) for a skirt or brim.
  public static let margin = 5.0

  public var label: String { "\(Self.mm(x)) × \(Self.mm(y)) × \(Self.mm(z)) mm" }

  /// Whether a model of this size fits, with `margin` left on the plate.
  public func holds(width: Double, depth: Double, height: Double) -> Bool {
    width <= x - Self.margin && depth <= y - Self.margin && height <= z
  }

  static func mm(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }

  public func clamped() -> PrinterBed {
    let r = Self.sideRange
    return PrinterBed(x: min(r.upperBound, max(r.lowerBound, x)),
                      y: min(r.upperBound, max(r.lowerBound, y)),
                      z: min(r.upperBound, max(r.lowerBound, z)))
  }
}
