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
  /// Degrees, 0...90 in 5° steps (`ShadeStyle.twistRange`).
  public var twist: Int
  /// Height in % of the shape's own, 70...150 in 5 % steps.
  public var stretch: Int
  public var pattern: FacetPattern
  /// % of the radius, 0...20 in 2 % steps (0: no ribs).
  public var ribs: Int
  /// % of the radius, 0...15 (0: no waves).
  public var waves: Int
  /// %, 0...100 in 5 % steps (0: smooth facets), and the random pattern's number.
  public var crystal: Int
  public var seed: Int
  /// Low-poly (the facets above) or a smooth finish with its own settings: grooves or bumps
  /// around (8...40), depth in % of the radius (1...10), ripples (2...12), spiral turn in degrees.
  public var finish: Finish
  public var grooves: Int
  public var depth: Int
  public var ripples: Int
  public var spin: Int

  public init(shape: ShadeShape = .globe, diameter: Int = 170, poly: Int = 3, wall: Double = 1.8,
              socket: SocketKind = .e27, customHole: Double = 41, bulb: BulbKind = .a60,
              color: ShadeColor = .natural, twist: Int = 0, stretch: Int = 100,
              pattern: FacetPattern = .diamonds, ribs: Int = 0, waves: Int = 0, crystal: Int = 0, seed: Int = 1,
              finish: Finish = .lowPoly, grooves: Int = 20, depth: Int = 4, ripples: Int = 4, spin: Int = 90) {
    self.shape = shape; self.diameter = diameter; self.poly = poly; self.wall = wall
    self.socket = socket; self.customHole = customHole; self.bulb = bulb; self.color = color
    self.twist = twist; self.stretch = stretch; self.pattern = pattern
    self.ribs = ribs; self.waves = waves; self.crystal = crystal; self.seed = seed
    self.finish = finish; self.grooves = grooves; self.depth = depth; self.ripples = ripples; self.spin = spin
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
    twist = (try? c.decodeIfPresent(Int.self, forKey: .twist)) ?? d.twist
    stretch = (try? c.decodeIfPresent(Int.self, forKey: .stretch)) ?? d.stretch
    pattern = (try? c.decodeIfPresent(FacetPattern.self, forKey: .pattern)) ?? d.pattern
    ribs = (try? c.decodeIfPresent(Int.self, forKey: .ribs)) ?? d.ribs
    waves = (try? c.decodeIfPresent(Int.self, forKey: .waves)) ?? d.waves
    crystal = (try? c.decodeIfPresent(Int.self, forKey: .crystal)) ?? d.crystal
    seed = (try? c.decodeIfPresent(Int.self, forKey: .seed)) ?? d.seed
    finish = (try? c.decodeIfPresent(Finish.self, forKey: .finish)) ?? d.finish
    grooves = (try? c.decodeIfPresent(Int.self, forKey: .grooves)) ?? d.grooves
    depth = (try? c.decodeIfPresent(Int.self, forKey: .depth)) ?? d.depth
    ripples = (try? c.decodeIfPresent(Int.self, forKey: .ripples)) ?? d.ripples
    spin = (try? c.decodeIfPresent(Int.self, forKey: .spin)) ?? d.spin
  }

  /// Twist and height snapped to their slider steps and ranges.
  public var steppedTwist: Int { Self.snap(twist, ShadeStyle.twistRange, ShadeStyle.twistStep) }
  public var steppedStretch: Int { Self.snap(stretch, ShadeStyle.heightRange, ShadeStyle.heightStep) }
  public var steppedRibs: Int { Self.snap(ribs, ShadeStyle.ribsRange, ShadeStyle.ribsStep) }
  public var steppedWaves: Int { Self.snap(waves, ShadeStyle.wavesRange, ShadeStyle.wavesStep) }
  public var steppedCrystal: Int { Self.snap(crystal, ShadeStyle.crystalRange, ShadeStyle.crystalStep) }
  public var steppedGrooves: Int { Self.snap(grooves, ShadeStyle.groovesRange, 1) }
  public var steppedDepth: Int { Self.snap(depth, ShadeStyle.depthRange, 1) }
  public var steppedRipples: Int { Self.snap(ripples, ShadeStyle.ripplesRange, 1) }
  public var steppedSpin: Int { Self.snap(spin, ShadeStyle.spinRange, ShadeStyle.spinStep) }
  public var isLowPoly: Bool { finish == .lowPoly }

  static func snap(_ v: Int, _ r: ClosedRange<Int>, _ step: Int) -> Int {
    let c = min(r.upperBound, max(r.lowerBound, v))
    return r.lowerBound + Int((Double(c - r.lowerBound) / Double(step)).rounded()) * step
  }

  public var style: ShadeStyle {
    // Only what the finish uses goes in, so unused settings never change the file.
    let stretch = Double(steppedStretch) / 100
    if isLowPoly {
      return ShadeStyle(twist: Double(steppedTwist), stretch: stretch, pattern: pattern,
                        ribs: Double(steppedRibs) / 100, waves: Double(steppedWaves) / 100,
                        crystal: Double(steppedCrystal) / 100,
                        seed: steppedCrystal == 0 ? 0 : UInt64(bitPattern: Int64(seed)))
    }
    let d = ShadeStyle()
    return ShadeStyle(stretch: stretch, finish: finish,
                      grooves: [.fluted, .spiral, .knurled].contains(finish) ? steppedGrooves : d.grooves,
                      depth: finish == .smooth ? d.depth : Double(steppedDepth) / 100,
                      ripples: finish == .ripple ? steppedRipples : d.ripples,
                      spin: finish == .spiral ? Double(steppedSpin) : d.spin)
  }

  /// Wall snapped to the slider's 0.2 mm steps.
  public var steppedWall: Double {
    let r = LampSpec.wallRange, s = LampSpec.wallStep
    let w = min(r.upperBound, max(r.lowerBound, wall))
    return ((r.lowerBound + ((w - r.lowerBound) / s).rounded() * s) * 10).rounded() / 10
  }

  /// Widest custom hole this shade's plate takes (60 mm at most).
  public var maxCustomHole: Double {
    let limit = maxHole(shape: shape, diameter: Double(diameter), poly: poly, wall: steppedWall, style: style)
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
    let e = shadeExtents(shape: shape, diameter: Double(diameter), poly: poly, wall: steppedWall, style: style)
    return bed.holds(width: e.width, depth: e.depth, height: e.height)
  }

  /// Smallest diameter whose bottom plate takes the socket's hole (with the 3 mm plate ring).
  public var smallestForSocket: Int {
    let hole = socket == .custom ? LampSpec.customHoleRange.lowerBound : socketSpec.hole
    let st = style
    func ok(_ d: Int) -> Bool { maxHole(shape: shape, diameter: Double(d), poly: poly, wall: steppedWall, style: st) >= hole }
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
    d.twist = steppedTwist
    d.stretch = steppedStretch
    d.ribs = steppedRibs
    d.waves = steppedWaves
    d.crystal = steppedCrystal
    d.grooves = steppedGrooves
    d.depth = steppedDepth
    d.ripples = steppedRipples
    d.spin = steppedSpin
    let range = d.sizeRange(for: bed)
    d.diameter = min(range.upperBound, max(range.lowerBound, diameter))
    d.customHole = d.steppedCustomHole  // after the size: the plate limit depends on it
    return d
  }

  public func build() -> ShadeModel {
    buildShade(shape: shape, diameter: Double(diameter), poly: poly, wall: steppedWall, hole: socketSpec.hole, style: style)
  }

  /// The smallest size on this printer at which the bulb fits (doesn't touch the wall, goes in
  /// through the top and stays inside), nil when no size does. The fit only gets better as
  /// the shade grows, so a binary search finds it.
  public func diameterForBulb(bed: PrinterBed) -> Int? {
    let range = clamped(to: bed).sizeRange(for: bed)
    func ok(_ size: Int) -> Bool {
      var d = self
      d.diameter = size
      return LampShadeReport(design: d.clamped(to: bed), bed: bed).bulbProblem == nil
    }
    guard ok(range.upperBound) else { return nil }
    if ok(range.lowerBound) { return range.lowerBound }
    var lo = range.lowerBound, hi = range.upperBound
    while hi - lo > 1 { let mid = (lo + hi) / 2; if ok(mid) { hi = mid } else { lo = mid } }
    return hi
  }

  /// The bulb as it sits in this socket.
  public var placedBulb: BulbSpec {
    let b = bulb.spec
    return BulbSpec(diameter: b.diameter, top: b.top - socketSpec.drop, stretch: b.stretch, neck: b.neck)
  }

  /// File name without extension, as the web page names it.
  public var fileBase: String {
    let socketPart = socket == .custom ? "H" + Self.mm(steppedCustomHole) : socket.shortName
    let look: String
    switch finish {
    case .lowPoly: look = "poly\(poly)"
    case .smooth: look = "smooth"
    case .fluted: look = "fluted\(steppedGrooves)-d\(steppedDepth)"
    case .spiral: look = "spiral\(steppedGrooves)-d\(steppedDepth)-\(steppedSpin)"
    case .ripple: look = "ripple\(steppedRipples)-d\(steppedDepth)"
    case .knurled: look = "knurled\(steppedGrooves)-d\(steppedDepth)"
    }
    var name = "lampshade-\(shape.rawValue)_\(socketPart)_D\(diameter)_\(look)_w" + String(format: "%.1f", steppedWall)
    // The added options only show in the name when they change the shade.
    if steppedStretch != 100 { name += "_h\(steppedStretch)" }
    guard isLowPoly else { return name }
    if steppedTwist != 0 { name += "_twist\(steppedTwist)" }
    if pattern != .diamonds { name += "_\(pattern.rawValue)" }
    if steppedRibs != 0 { name += "_ribs\(steppedRibs)" }
    if steppedWaves != 0 { name += "_waves\(steppedWaves)" }
    if steppedCrystal != 0 { name += "_crystal\(steppedCrystal)-\(seed)" }
    return name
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
  /// Shown behind an ⓘ button.
  public var note: String? = nil
}

/// Why the chosen bulb doesn't work in this shade.
public enum BulbProblem: Sendable, Equatable {
  case wontGoIn
  case touches
  /// mm above the rim
  case pokesOut(Int)

  public var short: String {
    switch self {
    case .wontGoIn: "won't go in through the top"
    case .touches: "touches the shade"
    case .pokesOut(let mm): "sticks out \(mm) mm at the top"
    }
  }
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
  public var heightText: String { "\(Int(model.height.rounded())) mm" }
  public var twistText: String { design.steppedTwist == 0 ? "none" : "\(design.steppedTwist)°" }
  public var ribsText: String { design.steppedRibs == 0 ? "none" : "\(design.steppedRibs) % deep" }
  public var wavesText: String { design.steppedWaves == 0 ? "none" : "\(design.steppedWaves) % deep" }
  public var crystalText: String { design.steppedCrystal == 0 ? "none" : "\(design.steppedCrystal) %" }
  public var groovesText: String { "\(design.steppedGrooves)" }
  public var depthText: String {
    let mm = Double(design.steppedDepth) / 100 * Double(design.diameter) / 2
    return "\(design.steppedDepth) % (\(String(format: "%.1f", mm)) mm)"
  }
  public var ripplesText: String { "\(design.steppedRipples)" }
  public var spinText: String { "\(design.steppedSpin)°" }
  public var wallText: String {
    let w = design.steppedWall
    return String(format: "%.1f mm", w) + " (~\(Int((w / 0.45).rounded())) perimeters)"
  }

  /// nil: the bulb fits (maybe tightly).
  public var bulbProblem: BulbProblem? {
    if !fit.passes { return .wontGoIn }
    if let g = fit.gap, g < 0 { return .touches }
    if fit.over > 0 { return .pokesOut(Int(fit.over.rounded(.up))) }
    return nil
  }

  /// "The A60 classic bulb is too big for this shade: it touches the shade."
  public var bulbWarning: String? {
    guard let p = bulbProblem else { return nil }
    return "The \(design.bulb.label) bulb is too big for this shade: it \(p.short)."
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
    // Judged on the number shown, so "46°" never comes with a warning.
    let o = Int(model.overhang.rounded())
    return ("\(o)°" + (o > 46 ? ", may need supports" : ""), o > 46 ? .warn : .ok)
  }

  public static let timeNote = "A rough guide, worked out from the amount of plastic. The real time varies from printer to printer and with your slicer settings: speed, layer height, walls and infill. Your slicer shows the exact time once you load the STL."
  public static let filamentNote = "Worked out from the shade's volume for PLA, printed solid. Your slicer's number can differ a little with its wall and infill settings."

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
      DetailLine(id: "fil", label: "Filament (PLA)", value: est.filamentText, tone: .plain,
                 note: Self.filamentNote),
      DetailLine(id: "cost", label: "Material cost", value: costText.map { "~" + $0 } ?? "enter a price", tone: .plain),
      DetailLine(id: "time", label: "Print time", value: est.timeText, tone: .plain, note: Self.timeNote),
    ]
  }
}
