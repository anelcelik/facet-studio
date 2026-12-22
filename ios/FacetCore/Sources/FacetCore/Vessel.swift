import Foundation

/// Sizes shared by bowls, containers and boxes (mm).
public enum VesselSpec {
  public static let diameterRange: ClosedRange<Int> = 40...400
  public static let heightRange: ClosedRange<Int> = 20...400
  /// Floor thickness.
  public static let floor = 2.0
  /// Stacking foot: straight part, and the play per side inside the rim below.
  public static let footHeight = 4.0
  public static let stackPlay = 0.5
  /// Lid: plate thickness, how far it reaches past the rim, the plug that goes into the rim
  /// (height, wall, play per side), and the gap beside the model on the plate.
  public static let lidThickness = 2.0
  public static let lidOverhang = 1.0
  public static let plugHeight = 5.0
  public static let plugWall = 1.6
  public static let lidPlay = 0.35
  public static let partGap = 8.0
}

public enum VesselKind: String, Codable, CaseIterable, Sendable, Identifiable {
  case bowl, container
  public var id: String { rawValue }
  public var label: String { self == .bowl ? "Bowl" : "Container" }
}

/// Outlines of round bowls and containers: radius from the base (u = 0) to the rim (u = 1),
/// 1 at the widest point.
public enum VesselShape: String, Codable, CaseIterable, Sendable, Identifiable {
  case round, wide, flared, deep
  case straight, tapered, barrel, pot

  public var id: String { rawValue }
  public var label: String {
    switch self {
    case .round: "Round"
    case .wide: "Wide"
    case .flared: "Flared"
    case .deep: "Deep"
    case .straight: "Straight"
    case .tapered: "Tapered"
    case .barrel: "Barrel"
    case .pot: "Pot"
    }
  }
  public var kind: VesselKind {
    switch self {
    case .round, .wide, .flared, .deep: .bowl
    default: .container
    }
  }
  public static func shapes(for kind: VesselKind) -> [VesselShape] { allCases.filter { $0.kind == kind } }

  public func radius(_ u: Double) -> Double {
    switch self {
    case .round: 0.55 + 0.45 * sin(u * Double.pi / 2)
    case .wide: 0.62 + 0.38 * (1 - (1 - u) * (1 - u))
    case .flared: 0.5 + 0.5 * u
    case .deep: 0.72 + 0.28 * sin(u * Double.pi / 2)
    case .straight: 1
    case .tapered: 0.85 + 0.15 * u
    case .barrel: 0.88 + 0.12 * sin(u * Double.pi)
    case .pot: 0.78 + 0.22 * sin(min(1, u / 0.35) * Double.pi / 2)
    }
  }
}

/// Everything the user picks for a bowl or a container.
public struct Vessel: Codable, Hashable, Sendable, StyleSettings {
  public var kind: VesselKind
  public var shape: VesselShape
  /// Widest outside diameter and height without the lid, mm.
  public var diameter: Int
  public var height: Int
  public var wall: Double
  public var lid: Bool
  /// The lid screws on (containers only): a round cap and a threaded neck instead of the plug.
  public var screw: Bool
  public var stackable: Bool
  public var color: ShadeColor
  public var poly: Int
  public var twist: Int
  public var pattern: FacetPattern
  public var ribs: Int
  public var waves: Int
  public var crystal: Int
  public var seed: Int
  public var finish: Finish
  public var grooves: Int
  public var depth: Int
  public var ripples: Int
  public var spin: Int

  public init(kind: VesselKind = .bowl, shape: VesselShape? = nil, diameter: Int? = nil, height: Int? = nil,
              wall: Double = 1.8, lid: Bool = false, screw: Bool = false, stackable: Bool = false, color: ShadeColor = .natural,
              poly: Int = 3, twist: Int = 0, pattern: FacetPattern = .diamonds, ribs: Int = 0, waves: Int = 0,
              crystal: Int = 0, seed: Int = 1, finish: Finish = .lowPoly, grooves: Int = 20, depth: Int = 4,
              ripples: Int = 4, spin: Int = 90) {
    self.kind = kind
    self.shape = shape ?? (kind == .bowl ? .round : .straight)
    self.diameter = diameter ?? (kind == .bowl ? 150 : 90)
    self.height = height ?? (kind == .bowl ? 70 : 100)
    self.wall = wall; self.lid = lid; self.screw = screw; self.stackable = stackable; self.color = color
    self.poly = poly; self.twist = twist; self.pattern = pattern; self.ribs = ribs; self.waves = waves
    self.crystal = crystal; self.seed = seed; self.finish = finish; self.grooves = grooves; self.depth = depth
    self.ripples = ripples; self.spin = spin
  }

  public static func standard(_ kind: VesselKind) -> Vessel { Vessel(kind: kind) }

  // Missing keys fall back to the standard values of the saved kind.
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let k = (try? c.decodeIfPresent(VesselKind.self, forKey: .kind)) ?? .bowl
    let d = Vessel.standard(k)
    kind = k
    shape = (try? c.decodeIfPresent(VesselShape.self, forKey: .shape)) ?? d.shape
    diameter = (try? c.decodeIfPresent(Int.self, forKey: .diameter)) ?? d.diameter
    height = (try? c.decodeIfPresent(Int.self, forKey: .height)) ?? d.height
    wall = (try? c.decodeIfPresent(Double.self, forKey: .wall)) ?? d.wall
    lid = (try? c.decodeIfPresent(Bool.self, forKey: .lid)) ?? d.lid
    screw = (try? c.decodeIfPresent(Bool.self, forKey: .screw)) ?? d.screw
    stackable = (try? c.decodeIfPresent(Bool.self, forKey: .stackable)) ?? d.stackable
    color = (try? c.decodeIfPresent(ShadeColor.self, forKey: .color)) ?? d.color
    poly = (try? c.decodeIfPresent(Int.self, forKey: .poly)) ?? d.poly
    twist = (try? c.decodeIfPresent(Int.self, forKey: .twist)) ?? d.twist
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

  public var steppedWall: Double { snapWall(wall) }
  public var style: ShadeStyle { shellStyle(stretch: 1) }

  /// A screw cap is made: containers with a lid set to screw on.
  public var screwLid: Bool { lid && screw && kind == .container }

  /// The body's outline and inner outline, and where its stacking foot ends (nil: none).
  struct Outline {
    var prof: [(r: Double, z: Double)]
    var inner: [(r: Double, z: Double)]
    var sides: Int
    /// Rings below this are the foot (plain); the pattern starts at `pressFrom`.
    var firstRow = 0
    var pressFrom = 0.0
  }

  func outline(diameter: Double, height: Double, foot: Double?) -> Outline {
    let st = style
    let (S, N) = st.grid(poly: poly)
    let R = diameter / 2, w = steppedWall
    var prof: [(r: Double, z: Double)] = []
    var firstRow = 0, start = 0.0
    if let rf = foot {
      // Plain foot, then a 45° step out to the body: it seats on the rim below.
      let r0 = R * shape.radius(0)
      let fh = VesselSpec.footHeight
      prof = [(rf, 0), (rf, fh)]
      start = fh + (r0 - rf)
      firstRow = 2
    }
    for i in 0...N {
      let u = Double(i) / Double(N)
      prof.append((R * shape.radius(u), start + (height - start) * u))
    }
    if st.waves > 0 {
      for i in stride(from: firstRow + 1, through: prof.count - 1, by: 2) { prof[i].r *= 1 - st.waves }
    }
    let inner = innerOutline(prof, wall: w, plate: VesselSpec.floor, style: st)
    return Outline(prof: prof, inner: inner, sides: S, firstRow: firstRow, pressFrom: start)
  }

  /// Narrowest radius inside the rim, measured without a foot (what a lid's plug or the next
  /// one's foot must pass).
  func rimInner(diameter: Double, height: Double) -> Double {
    let o = outline(diameter: diameter, height: height, foot: nil)
    return inRadius(shellRings(prof: o.prof, inner: o.inner, sides: o.sides, wall: steppedWall, style: style,
                               R: diameter / 2, part: .rimInner).inner[0])
  }

  /// How it stacks: `.foot(r)` adds a foot of radius r that fits the rim below; `.nests` when
  /// the base already fits inside the rim (bowls, tapered shapes).
  public enum Stacking: Sendable, Equatable {
    case off, nests, foot(Double)
  }

  public func stacking(diameter: Double, height: Double) -> Stacking {
    if screwLid {
      // The foot goes into the neck (its round inside, measured across the flats of its corners).
      let rf = screwSizes(diameter: diameter, height: height).rni * cos(Double.pi / Double(ScrewSpec.segs))
        - VesselSpec.stackPlay
      if diameter / 2 * shape.radius(0) <= rf { return .nests }
      return stackable ? .foot(rf - 0.01) : .off
    }
    let rf = rimInner(diameter: diameter, height: height) - VesselSpec.stackPlay
    let base = diameter / 2 * shape.radius(0)
    if base <= rf { return .nests }
    guard stackable else { return .off }
    // The foot makes the body a little shorter, which can move the rim's inside by a hair:
    // measure it again with the foot and keep the smaller.
    let o = outline(diameter: diameter, height: height, foot: rf)
    let rings = shellRings(prof: o.prof, inner: o.inner, sides: o.sides, wall: steppedWall, style: style,
                           R: diameter / 2, pressFrom: o.pressFrom, firstRow: o.firstRow, part: .rimInner)
    return .foot(min(rf, inRadius(rings.inner[0]) - VesselSpec.stackPlay) - 0.01)
  }

  /// Whether this shape already stacks inside another (the Stackable switch does nothing).
  public var nests: Bool { stacking(diameter: Double(diameter), height: Double(height)) == .nests }

  /// The body alone.
  func buildBody(diameter: Double, height: Double) -> ShadeModel {
    buildBody(diameter: diameter, height: height, stacking: stacking(diameter: diameter, height: height))
  }

  func buildBody(diameter: Double, height: Double, stacking st: Stacking) -> ShadeModel {
    var foot: Double?
    if case .foot(let r) = st { foot = r }
    let o = outline(diameter: diameter, height: height, foot: foot)
    return buildShell(prof: o.prof, inner: o.inner, sides: o.sides, wall: steppedWall, style: style,
                      R: diameter / 2, bottom: .solid, plate: VesselSpec.floor,
                      pressFrom: o.pressFrom, firstRow: o.firstRow)
  }

  public func build() -> VesselModel {
    build(stacking: stacking(diameter: Double(diameter), height: Double(height)))
  }

  func build(stacking st: Stacking) -> VesselModel {
    if screwLid {
      var foot: Double?
      if case .foot(let r) = st { foot = r }
      let (o, neck) = screwBody(diameter: Double(diameter), height: Double(height), foot: foot)
      var body = buildShell(prof: o.prof, inner: o.inner, sides: o.sides, wall: steppedWall, style: style,
                            R: Double(diameter) / 2, bottom: .solid, plate: VesselSpec.floor,
                            pressFrom: o.pressFrom, firstRow: o.firstRow) { O, I, mb in
        neck.addNeck(outer: O, inner: I, to: &mb)
      }
      body.innerRings += neck.innerRings
      return VesselModel(body: body, lid: neck.buildCap())
    }
    let body = buildBody(diameter: Double(diameter), height: Double(height), stacking: st)
    guard lid else { return VesselModel(body: body, lid: nil) }
    let rp = inRadius(body.innerRings[body.innerRings.count - 1]) - VesselSpec.lidPlay
    return VesselModel(body: body, lid: buildLid(outline: body.outerTop, plugRadius: rp))
  }

  /// The cap's outside (inside the body's top outline all round), the neck under its thread and
  /// its inside, and how tall the shoulder from the body's top in to the neck must be to stay
  /// under 45° inside and out. The body's top ring is the same at any height, so these are too
  /// (the shoulder within `ScrewSpec.shoulderSpare`).
  func screwSizes(diameter: Double, height: Double) -> (rc: Double, rnr: Double, rni: Double, shoulder: Double) {
    let o = outline(diameter: diameter, height: height, foot: nil)
    let r = shellRings(prof: o.prof, inner: o.inner, sides: o.sides, wall: steppedWall, style: style,
                       R: diameter / 2, part: .top)
    let O = r.outer[0], I = r.inner[0]
    let rc = inRadius(O)
    let rnr = rc - ScrewSpec.capWall - ScrewSpec.depth - ScrewSpec.play
    let rni = rnr - steppedWall
    let need = max(O.map { radial($0) - rnr }.max()!, I.map { radial($0) - rni }.max()! + I[0].z - O[0].z)
    return (rc, rnr, rni, max(1, need) + ScrewSpec.shoulderSpare)
  }

  /// The body's outline under the shoulder and the neck on it, the neck's rim at the full height.
  func screwBody(diameter: Double, height: Double, foot: Double?) -> (Outline, ScrewNeck) {
    let s = screwSizes(diameter: diameter, height: height)
    let spare = ScrewSpec.shoulderSpare
    var shoulder = s.shoulder
    var result: (Outline, ScrewNeck)!
    // The inner top ring sits a little differently on a shorter body: if the shoulder must be
    // taller than guessed, measure once more with that, so the neck keeps its full height.
    for _ in 0..<2 {
      let hb = height - ScrewSpec.neckHeight - shoulder
      let o = outline(diameter: diameter, height: hb, foot: foot)
      let r = shellRings(prof: o.prof, inner: o.inner, sides: o.sides, wall: steppedWall, style: style,
                         R: diameter / 2, pressFrom: o.pressFrom, firstRow: o.firstRow, part: .top)
      let O = r.outer[0], I = r.inner[0]
      let z0 = max(hb + shoulder, O[0].z + O.map { radial($0) - s.rnr }.max()! + spare,
                   I[0].z + I.map { radial($0) - s.rni }.max()! + spare)
      result = (o, ScrewNeck(rc: s.rc, rnr: s.rnr, rni: s.rni, z0: z0, top: height))
      if z0 <= hb + shoulder + 1e-9 { break }
      shoulder = z0 - hb + 0.1
    }
    return result
  }

  /// Lowest height with a screw neck: the neck, the shoulder and a body under them (with room
  /// for a stacking foot's step).
  var screwMinHeight: Int {
    let d = Double(diameter)
    let s = screwSizes(diameter: d, height: 100)
    var body = 12.0
    let rf = s.rni - VesselSpec.stackPlay, r0 = d / 2 * shape.radius(0)
    if stackable && r0 > rf { body = max(body, VesselSpec.footHeight + (r0 - rf) + 8) }
    return Int((ScrewSpec.neckHeight + s.shoulder + body).rounded(.up))
  }

  /// Body extents without the mesh: the outer rings are the outermost points (a foot sits
  /// inside them).
  func bodyExtents(diameter: Int, height: Int) -> (width: Double, depth: Double, height: Double) {
    var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
    let o = outline(diameter: Double(diameter), height: Double(height), foot: nil)
    let outer = shellRings(prof: o.prof, inner: o.inner, sides: o.sides, wall: steppedWall, style: style,
                           R: Double(diameter) / 2, part: .outer).outer
    for ring in outer {
      for v in ring { minX = min(minX, v.x); maxX = max(maxX, v.x); minY = min(minY, v.y); maxY = max(maxY, v.y) }
    }
    return (maxX - minX, maxY - minY, Double(height))
  }

  public func fits(_ bed: PrinterBed, diameter: Int, height: Int) -> Bool {
    let e = bodyExtents(diameter: diameter, height: height)
    return bed.holds(width: e.width, depth: e.depth, height: e.height)
  }

  /// Diameters the Size slider offers on this printer at this height.
  public func sizeRange(for bed: PrinterBed) -> ClosedRange<Int> {
    let r = VesselSpec.diameterRange, h = heightRange(for: bed).upperBound
    let height = min(self.height, h)
    let lo = r.lowerBound, hi = max(lo, min(r.upperBound, Int(min(bed.x, bed.y)) + 2))
    let e = bodyExtents(diameter: hi, height: height)
    if bed.holds(width: e.width, depth: e.depth, height: e.height) { return lo...hi }
    // The footprint grows about in step with the size: start from that guess, then walk to
    // the last size that fits (a step or two; each step is a full set of rings).
    let guess = Double(hi) * min(bed.x / e.width, bed.y / e.depth)
    var d = min(hi - 1, max(lo, Int(guess.rounded(.down))))
    if fits(bed, diameter: d, height: height) {
      while d + 1 < hi && fits(bed, diameter: d + 1, height: height) { d += 1 }
    } else {
      while d > lo && !fits(bed, diameter: d, height: height) { d -= 1 }
    }
    return lo...d
  }

  /// Heights the Height slider offers on this printer.
  public func heightRange(for bed: PrinterBed) -> ClosedRange<Int> {
    let r = VesselSpec.heightRange
    let lo = screwLid ? min(r.upperBound, max(r.lowerBound, screwMinHeight)) : r.lowerBound
    return lo...max(lo, min(r.upperBound, Int(bed.z.rounded(.down))))
  }

  public func clamped(to bed: PrinterBed) -> Vessel {
    var d = self
    d.wall = steppedWall
    d.snapStyle()
    if d.shape.kind != d.kind { d.shape = VesselShape.shapes(for: d.kind)[0] }
    let hr = d.heightRange(for: bed)
    d.height = min(hr.upperBound, max(hr.lowerBound, height))
    // Most changes keep a size that fits: only then is the size's limit worth working out.
    if !(VesselSpec.diameterRange.contains(diameter) && d.fits(bed, diameter: diameter, height: d.height)) {
      let sr = d.sizeRange(for: bed)
      d.diameter = min(sr.upperBound, max(sr.lowerBound, diameter))
    }
    return d
  }

  public var fileBase: String { fileBase(stacking: stacking(diameter: Double(diameter), height: Double(height))) }

  func fileBase(stacking st: Stacking) -> String {
    let nests = st == .nests
    var name = "\(kind.rawValue)-\(shape.rawValue)_D\(diameter)_H\(height)_\(lookName)_w" + String(format: "%.1f", steppedWall)
    name += lookSuffix
    if lid { name += screwLid ? "_screwlid" : "_lid" }
    if stackable && !nests { name += "_stack" }
    return name
  }

  public var geometryKey: String { fileBase }
}

/// A built bowl or container: the body, and the lid beside it on the plate.
public struct VesselModel: Sendable {
  public let body: ShadeModel
  /// The lid on its own, upside down at the origin (plate on the bed, plug up).
  public let lid: ShadeModel?

  /// Everything as one plate: the lid to the right of the body.
  public var plate: ShadeModel {
    guard let lid else { return body }
    return sideBySide(body, lid, alongY: false)
  }

  /// What it holds up to the rim, ml.
  public var capacity: Double { capacityML(body.innerRings) }
}

/// Volume inside a stack of flat rings, ml (area by the shoelace rule, between rings as the
/// mean of the two).
func capacityML(_ rings: [[Vec3]]) -> Double {
  func area(_ r: [Vec3]) -> Double {
    var a = 0.0
    for k in r.indices { let p = r[k], q = r[(k + 1) % r.count]; a += p.x * q.y - q.x * p.y }
    return abs(a) / 2
  }
  var v = 0.0
  for k in 1..<max(1, rings.count) {
    v += (area(rings[k - 1]) + area(rings[k])) / 2 * (rings[k][0].z - rings[k - 1][0].z)
  }
  return v / 1000
}

/// A lid printed upside down: a plate that follows `outline` (the body's outer top ring),
/// reaching `VesselSpec.lidOverhang` past it, with a hollow plug of radius `rp` that goes into
/// the rim. No supports: the plate lies on the bed, the plug stands on it.
func buildLid(outline: [Vec3], plugRadius rp: Double) -> ShadeModel {
  let t = VesselSpec.lidThickness, ph = VesselSpec.plugHeight
  let segs = 96
  // Extra corners along the outline's straight sides (≤ 4° apart, same shape): a coarse or
  // crystal rim can come within a millimetre or two of the plug, and every corner of the
  // plate's edge then has plug points close enough to join without folding.
  var dense: [Vec3] = []
  for j in outline.indices {
    let p = outline[j], q = outline[(j + 1) % outline.count]
    var d = atan2(q.y, q.x) - atan2(p.y, p.x)
    while d < 0 { d += 2 * Double.pi }
    let n = max(1, Int((d / (4 * Double.pi / 180)).rounded(.up)))
    for k in 0..<n { dense.append(p + (q - p) * (Double(k) / Double(n))) }
  }
  func grown(_ z: Double) -> [Vec3] {
    dense.map { p in
      let l = (p.x * p.x + p.y * p.y).squareRoot()
      let k = (l + VesselSpec.lidOverhang) / l
      return Vec3(p.x * k, p.y * k, z)
    }
  }
  let L0 = grown(0), L1 = grown(t)
  let ri = max(2, rp - VesselSpec.plugWall)
  // The plug's circles start where the outline does (a low-poly rim is turned), so the plate
  // top joins them in order of angle.
  let a0 = atan2(L1[0].y, L1[0].x)
  let P1 = MeshBuilder.circle(rp, t, segs, start: a0), P2 = MeshBuilder.circle(rp, t + ph, segs, start: a0)
  let Q2 = MeshBuilder.circle(ri, t + ph, segs, start: a0), Q1 = MeshBuilder.circle(ri, t, segs, start: a0)
  let up = Vec3(0, 0, 1), down = Vec3(0, 0, -1)
  var mb = MeshBuilder()
  mb.fan(L0, down)                                      // on the bed
  mb.band(L0, L1) { Vec3($0.x, $0.y, 0) }               // the plate's edge
  mb.ringToCircle(L1, P1, r: rp, up)                    // plate top around the plug
  mb.band(P1, P2) { Vec3($0.x, $0.y, 0) }               // plug outside
  mb.band(P2, Q2) { _ in up }                           // plug top
  mb.band(Q2, Q1) { Vec3(-$0.x, -$0.y, 0) }             // plug inside
  mb.fan(Q1, up)                                        // plate top inside the plug
  let f = meshFigures(mb.tris)
  return ShadeModel(triangles: mb.tris, sides: outline.count, rows: 1, volume: f.volume, overhang: f.overhang,
                    width: f.width, depth: f.depth, height: f.height, topOpening: 0, innerProfile: [],
                    smooth: false)
}

/// Two parts on one plate, `b` beside `a` (to the right, or in front with `alongY`, where the
/// preview's camera sees it rather than behind `a`) with a gap,
/// the pair centred on the bed. The figures come from the parts' own: no second pass over
/// every face.
func sideBySide(_ a: ShadeModel, _ b: ShadeModel, alongY: Bool) -> ShadeModel {
  func bounds(_ t: [Vec3]) -> (x0: Double, x1: Double, y0: Double, y1: Double) {
    var r = (x0: Double.infinity, x1: -Double.infinity, y0: Double.infinity, y1: -Double.infinity)
    for v in t { r.x0 = min(r.x0, v.x); r.x1 = max(r.x1, v.x); r.y0 = min(r.y0, v.y); r.y1 = max(r.y1, v.y) }
    return r
  }
  let p = bounds(a.triangles), q = bounds(b.triangles)
  let dx = alongY ? 0 : p.x1 + VesselSpec.partGap - q.x0
  let dy = alongY ? p.y0 - VesselSpec.partGap - q.y1 : 0
  let x0 = min(p.x0, q.x0 + dx), x1 = max(p.x1, q.x1 + dx)
  let y0 = min(p.y0, q.y0 + dy), y1 = max(p.y1, q.y1 + dy)
  let cx = (x0 + x1) / 2, cy = (y0 + y1) / 2
  var tris: [Vec3] = []
  tris.reserveCapacity(a.triangles.count + b.triangles.count)
  for v in a.triangles { tris.append(Vec3(v.x - cx, v.y - cy, v.z)) }
  for v in b.triangles { tris.append(Vec3(v.x + dx - cx, v.y + dy - cy, v.z)) }
  return ShadeModel(triangles: tris, sides: a.sides, rows: a.rows, volume: a.volume + b.volume,
                    overhang: max(a.overhang, b.overhang), width: x1 - x0, depth: y1 - y0,
                    height: max(a.height, b.height), topOpening: a.topOpening, innerProfile: a.innerProfile,
                    smooth: a.smooth)
}

/// What the Details list shows for a bowl, container or box, worked out once per change.
public struct ContainerReport: Sendable {
  public let fileBase: String
  public let geometryKey: String
  /// Everything that gets printed (the lid beside the body), the body and the lid alone.
  public let plate: ShadeModel
  public let body: ShadeModel
  public let lid: ShadeModel?
  /// ml up to the rim.
  public let capacity: Double
  public let stacking: Vessel.Stacking
  /// Round: across the narrowest part of the rim's inside; box: inside width and depth.
  public let opening: String
  public let bed: PrinterBed
  /// How the lid goes on, for Details (nil: no lid).
  public let lidText: String?

  public init(vessel v: Vessel, bed: PrinterBed) {
    let st = v.stacking(diameter: Double(v.diameter), height: Double(v.height))
    let m = v.build(stacking: st)
    fileBase = v.fileBase(stacking: st)
    geometryKey = fileBase
    plate = m.plate
    body = m.body
    lid = m.lid
    capacity = m.capacity
    stacking = st
    opening = "Ø \(Int((2 * inRadius(m.body.innerRings.last!)).rounded())) mm"
    self.bed = bed
    lidText = !v.lid ? nil : v.screwLid ? "screws on, prints upside down beside it" : "prints upside down, beside it"
  }

  public init(box b: BoxDesign, bed: PrinterBed) {
    let m = b.build()
    fileBase = b.fileBase
    geometryKey = b.geometryKey
    plate = m.plate
    body = m.body
    lid = m.lid
    capacity = m.capacity
    stacking = b.stackable ? .foot(0) : .off
    let t = b.steppedWall
    opening = "\(Int((Double(b.width) - 2 * t).rounded())) × \(Int((Double(b.depth) - 2 * t).rounded())) mm"
    self.bed = bed
    lidText = b.lid ? "prints upside down, beside it" : nil
  }

  public var estimate: PrintEstimate { PrintEstimate(volume: plate.volume) }

  public var bodyFits: Bool { bed.holds(width: body.width, depth: body.depth, height: body.height) }
  public var plateFits: Bool { bed.holds(width: plate.width, depth: plate.depth, height: plate.height) }

  public var capacityText: String {
    capacity >= 1000 ? String(format: "~%.1f l", capacity / 1000) : "~\(Int((capacity / 10).rounded()) * 10) ml"
  }

  public var overhangLine: (text: String, tone: Tone) {
    let o = Int(plate.overhang.rounded())
    return ("\(o)°" + (o > 46 ? ", may need supports" : ""), o > 46 ? .warn : .ok)
  }

  public static let capacityNote = "Up to the rim, worked out from the inside of the walls. Fill it a little less in real life."
  public static let bedNote = "The lid prints next to the body. If both don't fit your plate at once, use your slicer's \"split to objects\" and print the lid on its own."

  public func lines(costText: String?) -> [DetailLine] {
    func mm(_ v: Double) -> String { "\(Int(v.rounded())) mm" }
    let est = estimate
    let stackText: String
    switch stacking {
    case .off: stackText = "off"
    case .nests: stackText = "stacks inside another"
    case .foot: stackText = "foot fits the rim below"
    }
    let bedText: (String, Tone) = !bodyFits ? ("too big", .warn) : plateFits ? ("fits", .ok) : ("fits, lid on its own", .warn)
    var out = [
      DetailLine(id: "foot", label: "Footprint", value: "\(Int(body.width.rounded())) × \(Int(body.depth.rounded())) mm", tone: .plain),
      DetailLine(id: "height", label: "Height", value: mm(body.height), tone: .plain),
      DetailLine(id: "inside", label: "Inside", value: opening, tone: .plain),
      DetailLine(id: "capacity", label: "Holds", value: capacityText, tone: .plain, note: Self.capacityNote),
    ]
    if let lidText {
      out.append(DetailLine(id: "lid", label: "Lid", value: lidText, tone: .plain))
    }
    out += [
      DetailLine(id: "stack", label: "Stacking", value: stackText, tone: .plain),
      DetailLine(id: "bed", label: "Printer bed", value: bedText.0, tone: bedText.1, note: lid != nil ? Self.bedNote : nil),
      DetailLine(id: "over", label: "Steepest overhang", value: overhangLine.text, tone: overhangLine.tone),
      DetailLine(id: "fil", label: "Filament (PLA)", value: est.filamentText, tone: .plain,
                 note: LampShadeReport.filamentNote),
      DetailLine(id: "cost", label: "Material cost", value: costText.map { "~" + $0 } ?? "enter a price", tone: .plain),
      DetailLine(id: "time", label: "Print time", value: est.timeText, tone: .plain, note: LampShadeReport.timeNote),
    ]
    return out
  }
}
