import Foundation

/// The style settings every round model shares (lamp shade, bowl, container): the finish and
/// its settings, and for low-poly the facets, twist, pattern, ribs, waves and crystal.
public protocol StyleSettings {
  var poly: Int { get set }
  var twist: Int { get set }
  var pattern: FacetPattern { get set }
  var ribs: Int { get set }
  var waves: Int { get set }
  var crystal: Int { get set }
  var seed: Int { get set }
  var finish: Finish { get set }
  var grooves: Int { get set }
  var depth: Int { get set }
  var ripples: Int { get set }
  var spin: Int { get set }
}

/// `v` kept in `r` and snapped to `step` from its lower end.
func snapStep(_ v: Int, _ r: ClosedRange<Int>, _ step: Int) -> Int {
  let c = min(r.upperBound, max(r.lowerBound, v))
  return r.lowerBound + Int((Double(c - r.lowerBound) / Double(step)).rounded()) * step
}

/// Wall snapped to the slider's 0.2 mm steps.
func snapWall(_ wall: Double) -> Double {
  let r = LampSpec.wallRange, s = LampSpec.wallStep
  let w = min(r.upperBound, max(r.lowerBound, wall))
  return ((r.lowerBound + ((w - r.lowerBound) / s).rounded() * s) * 10).rounded() / 10
}

extension StyleSettings {
  /// Snapped to their slider steps and ranges.
  public var steppedTwist: Int { snapStep(twist, ShadeStyle.twistRange, ShadeStyle.twistStep) }
  public var steppedRibs: Int { snapStep(ribs, ShadeStyle.ribsRange, ShadeStyle.ribsStep) }
  public var steppedWaves: Int { snapStep(waves, ShadeStyle.wavesRange, ShadeStyle.wavesStep) }
  public var steppedCrystal: Int { snapStep(crystal, ShadeStyle.crystalRange, ShadeStyle.crystalStep) }
  public var steppedGrooves: Int { snapStep(grooves, ShadeStyle.groovesRange, 1) }
  public var steppedDepth: Int { snapStep(depth, ShadeStyle.depthRange, 1) }
  public var steppedRipples: Int { snapStep(ripples, ShadeStyle.ripplesRange, 1) }
  public var steppedSpin: Int { snapStep(spin, ShadeStyle.spinRange, ShadeStyle.spinStep) }
  public var isLowPoly: Bool { finish == .lowPoly }

  /// Only what the finish uses goes in, so unused settings never change the file.
  public func shellStyle(stretch: Double) -> ShadeStyle {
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

  /// The look in a file name: "poly3", "fluted20-d4", ...
  public var lookName: String {
    switch finish {
    case .lowPoly: "poly\(poly)"
    case .smooth: "smooth"
    case .fluted: "fluted\(steppedGrooves)-d\(steppedDepth)"
    case .spiral: "spiral\(steppedGrooves)-d\(steppedDepth)-\(steppedSpin)"
    case .ripple: "ripple\(steppedRipples)-d\(steppedDepth)"
    case .knurled: "knurled\(steppedGrooves)-d\(steppedDepth)"
    }
  }

  /// Low-poly options that change the file, for its name ("_twist30_panels_ribs10").
  public var lookSuffix: String {
    guard isLowPoly else { return "" }
    var name = ""
    if steppedTwist != 0 { name += "_twist\(steppedTwist)" }
    if pattern != .diamonds { name += "_\(pattern.rawValue)" }
    if steppedRibs != 0 { name += "_ribs\(steppedRibs)" }
    if steppedWaves != 0 { name += "_waves\(steppedWaves)" }
    if steppedCrystal != 0 { name += "_crystal\(steppedCrystal)-\(seed)" }
    return name
  }

  /// Every style setting kept inside its slider.
  public mutating func snapStyle() {
    poly = min(Level.all.count, max(1, poly))
    twist = steppedTwist
    ribs = steppedRibs
    waves = steppedWaves
    crystal = steppedCrystal
    grooves = steppedGrooves
    depth = steppedDepth
    ripples = steppedRipples
    spin = steppedSpin
  }
}

extension StyleSettings {
  // Texts beside the style sliders.
  public var twistText: String { steppedTwist == 0 ? "none" : "\(steppedTwist)°" }
  public var ribsText: String { steppedRibs == 0 ? "none" : "\(steppedRibs) % deep" }
  public var wavesText: String { steppedWaves == 0 ? "none" : "\(steppedWaves) % deep" }
  public var crystalText: String { steppedCrystal == 0 ? "none" : "\(steppedCrystal) %" }
  public var groovesText: String { "\(steppedGrooves)" }
  public var ripplesText: String { "\(steppedRipples)" }
  public var spinText: String { "\(steppedSpin)°" }
  public func depthText(diameter: Int) -> String {
    let mm = Double(steppedDepth) / 100 * Double(diameter) / 2
    return "\(steppedDepth) % (\(String(format: "%.1f", mm)) mm)"
  }
  /// "12 sides × 6 rows" for low-poly.
  public var polyText: String {
    let l = Level.of(poly)
    return "\(l.sides) sides × \(l.rows) rows"
  }
}
