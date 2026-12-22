import Foundation

/// Everything the user picks for one lamp shade.
public struct LampShade: Codable, Hashable, Sendable {
  public var shape: ShadeShape
  /// mm
  public var diameter: Int
  /// 1...6
  public var poly: Int
  /// mm, 1.2...3.0 in 0.2 steps
  public var wall: Double
  public var socket: SocketKind
  /// mm, used when `socket` is `.custom`
  public var customHole: Double
  public var bulb: BulbKind
  public var color: ShadeColor

  public init(shape: ShadeShape = .globe, diameter: Int = 170, poly: Int = 3, wall: Double = 1.8,
              socket: SocketKind = .e27, customHole: Double = 41, bulb: BulbKind = .a60,
              color: ShadeColor = .natural) {
    self.shape = shape; self.diameter = diameter; self.poly = poly; self.wall = wall
    self.socket = socket; self.customHole = customHole; self.bulb = bulb; self.color = color
  }

  public static let standard = LampShade()

  // Missing keys (an older saved design) fall back to the standard values.
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let d = LampShade.standard
    shape = (try? c.decodeIfPresent(ShadeShape.self, forKey: .shape)) ?? d.shape
    diameter = (try? c.decodeIfPresent(Int.self, forKey: .diameter)) ?? d.diameter
    poly = (try? c.decodeIfPresent(Int.self, forKey: .poly)) ?? d.poly
    wall = (try? c.decodeIfPresent(Double.self, forKey: .wall)) ?? d.wall
    socket = (try? c.decodeIfPresent(SocketKind.self, forKey: .socket)) ?? d.socket
    customHole = (try? c.decodeIfPresent(Double.self, forKey: .customHole)) ?? d.customHole
    bulb = (try? c.decodeIfPresent(BulbKind.self, forKey: .bulb)) ?? d.bulb
    color = (try? c.decodeIfPresent(ShadeColor.self, forKey: .color)) ?? d.color
  }

  /// Wall snapped to the slider's 0.2 mm steps.
  public var steppedWall: Double {
    let r = LampSpec.wallRange, s = LampSpec.wallStep
    let w = min(r.upperBound, max(r.lowerBound, wall))
    return ((r.lowerBound + ((w - r.lowerBound) / s).rounded() * s) * 10).rounded() / 10
  }

  /// Widest custom hole this shade's plate takes (60 mm at most).
  public var maxCustomHole: Double {
    let limit = maxHole(shape: shape, diameter: Double(diameter), poly: poly, wall: steppedWall)
    return max(LampSpec.customHoleRange.lowerBound, min(LampSpec.customHoleRange.upperBound, limit))
  }

  /// Custom hole snapped to 0.5 mm and kept inside the plate.
  public var steppedCustomHole: Double {
    let h = (min(maxCustomHole, max(LampSpec.customHoleRange.lowerBound, customHole)) * 2).rounded() / 2
    return min(h, maxCustomHole)
  }

  public var socketSpec: SocketSpec { socket.spec(customHole: steppedCustomHole) }

  /// Whether this shape, facets and wall at `diameter` fit the printer.
  public func fits(_ bed: PrinterBed, diameter: Int) -> Bool {
    let e = shadeExtents(shape: shape, diameter: Double(diameter), poly: poly, wall: steppedWall)
    return bed.holds(width: e.width, depth: e.depth, height: e.height)
  }

  /// Smallest diameter whose bottom plate takes the socket's hole (with the 3 mm plate ring).
  public var smallestForSocket: Int {
    let hole = socket == .custom ? LampSpec.customHoleRange.lowerBound : socketSpec.hole
    func ok(_ d: Int) -> Bool { maxHole(shape: shape, diameter: Double(d), poly: poly, wall: steppedWall) >= hole }
    var lo = LampSpec.minDiameter, hi = LampSpec.maxDiameter
    if ok(lo) { return lo }
    while hi - lo > 1 { let mid = (lo + hi) / 2; if ok(mid) { hi = mid } else { lo = mid } }
    return hi
  }

  /// What the Size slider offers on this printer: from the smallest shade that takes the
  /// socket to the biggest one of this shape that fits the plate, height included. When even
  /// the smallest doesn't fit, both ends are the smallest (see `printerTooSmall`).
  public func sizeRange(for bed: PrinterBed) -> ClosedRange<Int> {
    let lower = smallestForSocket
    guard fits(bed, diameter: lower) else { return lower...lower }
    var lo = lower, hi = LampSpec.maxDiameter
    if fits(bed, diameter: hi) { return lower...hi }
    while hi - lo > 1 { let mid = (lo + hi) / 2; if fits(bed, diameter: mid) { lo = mid } else { hi = mid } }
    return lower...lo
  }

  /// Not even the smallest shade for this socket fits the printer.
  public func printerTooSmall(_ bed: PrinterBed) -> Bool { !fits(bed, diameter: smallestForSocket) }

  /// Keeps every value inside what the sliders and this printer allow.
  public func clamped(to bed: PrinterBed) -> LampShade {
    var d = self
    d.poly = min(Level.all.count, max(1, poly))
    d.wall = steppedWall
    let range = d.sizeRange(for: bed)
    d.diameter = min(range.upperBound, max(range.lowerBound, diameter))
    d.customHole = d.steppedCustomHole  // after the size: the plate limit depends on it
    return d
  }

  public func build() -> ShadeModel {
    buildShade(shape: shape, diameter: Double(diameter), poly: poly, wall: steppedWall, hole: socketSpec.hole)
  }

  /// The bulb as it sits in this socket.
  public var placedBulb: BulbSpec {
    let b = bulb.spec
    return BulbSpec(diameter: b.diameter, top: b.top - socketSpec.drop, stretch: b.stretch, neck: b.neck)
  }

  /// File name without extension, as the web page names it.
  public var fileBase: String {
    let socketPart = socket == .custom ? "H" + Self.mm(steppedCustomHole) : socket.shortName
    return "lampshade-\(shape.rawValue)_\(socketPart)_D\(diameter)_poly\(poly)_w" + String(format: "%.1f", steppedWall)
  }

  /// Two designs with the same key make the same STL (colour and bulb don't change the file).
  public var geometryKey: String { fileBase }

  /// 41 → "41", 41.5 → "41.5"
  static func mm(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
  }
}

public enum Tone: Sendable, Equatable { case plain, ok, warn }

public struct DetailLine: Identifiable, Sendable, Equatable {
  public let id: String
  public let label: String
  public let value: String
  public let tone: Tone
}

/// What the Details list shows for a lamp shade, worked out once per change.
public struct LampShadeReport: Sendable {
  public let design: LampShade
  public let model: ShadeModel
  public let fit: BulbFit
  public let bed: PrinterBed

  public init(design: LampShade, bed: PrinterBed) {
    self.design = design
    self.bed = bed
    model = design.build()
    fit = bulbFit(model: model, bulb: design.placedBulb, socketTop: design.socketSpec.top)
  }

  public var fitsBed: Bool { bed.holds(width: model.width, depth: model.depth, height: model.height) }

  /// Weight, length and time from the solid's volume (walls print solid).
  public var estimate: PrintEstimate { PrintEstimate(volume: model.volume) }

  // Texts beside the controls.
  public var sizeText: String { "Ø \(design.diameter) mm" }
  public var polyText: String { "\(model.sides) sides × \(model.rows) rows" }
  public var wallText: String {
    let w = design.steppedWall
    return String(format: "%.1f mm", w) + " (~\(Int((w / 0.45).rounded())) perimeters)"
  }

  public var bulbLine: (text: String, tone: Tone) {
    if !fit.passes { return ("won't go through the top", .warn) }
    if let g = fit.gap, g < 0 { return ("touches the shade", .warn) }
    if fit.over > 0 { return ("pokes out \(Int(fit.over.rounded(.up))) mm", .warn) }
    guard let g = fit.gap else { return ("fits", .ok) }
    if g < 10 { return ("fits, tight (\(Int(g.rounded(.down))) mm gap)", .warn) }
    return ("fits, \(Int(g.rounded(.down))) mm gap", .ok)
  }

  public var overhangLine: (text: String, tone: Tone) {
    let o = model.overhang
    return ("\(Int(o.rounded()))°" + (o > 46 ? ", support lowest row" : ""), o > 46 ? .warn : .ok)
  }

  /// `costText` is the price already formatted in the user's currency, nil when no price is set.
  public func lines(costText: String?) -> [DetailLine] {
    func mm(_ v: Double) -> String { "\(Int(v.rounded())) mm" }
    let s = design.socketSpec
    let holeName = design.socket == .custom ? "custom" : design.socket.shortName
    let est = estimate
    return [
      DetailLine(id: "foot", label: "Footprint", value: "\(Int(model.width.rounded())) × \(Int(model.depth.rounded())) mm", tone: .plain),
      DetailLine(id: "height", label: "Height", value: mm(model.height), tone: .plain),
      DetailLine(id: "top", label: "Top opening", value: mm(model.topOpening), tone: .plain),
      DetailLine(id: "hole", label: "Socket hole", value: "Ø \(LampShade.mm(s.hole)) mm (\(holeName))", tone: .plain),
      DetailLine(id: "bed", label: "Printer bed", value: fitsBed ? "fits" : "too big", tone: fitsBed ? .ok : .warn),
      DetailLine(id: "bulb", label: "Bulb", value: bulbLine.text, tone: bulbLine.tone),
      DetailLine(id: "over", label: "Steepest overhang", value: overhangLine.text, tone: overhangLine.tone),
      DetailLine(id: "fil", label: "Filament (PLA)", value: est.filamentText, tone: .plain),
      DetailLine(id: "cost", label: "Material cost", value: costText.map { "~" + $0 } ?? "enter a price", tone: .plain),
      DetailLine(id: "time", label: "Print time", value: est.timeText, tone: .plain),
    ]
  }
}
