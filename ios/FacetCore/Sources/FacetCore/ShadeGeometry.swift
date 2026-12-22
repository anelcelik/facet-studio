import Foundation

public typealias Vec3 = SIMD3<Double>

@inline(__always) func cross(_ a: Vec3, _ b: Vec3) -> Vec3 {
  Vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
@inline(__always) func dot(_ a: Vec3, _ b: Vec3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }

/// A finished shade: a closed, printable triangle mesh in printer coordinates
/// (Z up, plate on the bed at z = 0) plus the figures shown under Details.
public struct ShadeModel: Sendable {
  /// Three corners per triangle, counter-clockwise seen from outside.
  public let triangles: [Vec3]
  public let sides: Int
  public let rows: Int
  /// mm³
  public let volume: Double
  /// Steepest downward-facing surface, degrees.
  public let overhang: Double
  public let width: Double
  public let depth: Double
  public let height: Double
  /// Across the flats of the top opening.
  public let topOpening: Double
  /// Narrowest inner radius of each ring and its height.
  public let innerProfile: [(r: Double, z: Double)]
  /// Finely meshed (not low-poly): draw it with smooth shading and no facet lines.
  public let smooth: Bool
  /// The outer top ring (a lid follows it) and every inner ring (capacity).
  var outerTop: [Vec3] = []
  var innerRings: [[Vec3]] = []

  public var triangleCount: Int { triangles.count / 3 }
}

/// Builds the shade as the web page does: an outer and an inner faceted shell (rings offset
/// by half a facet every other row), a flat top rim, and a bottom plate with a round hole for
/// the socket's shade ring. With `.plain` style the triangles are exactly the web page's;
/// the style can turn the rings (twist), stretch the height and line the rows up (panels).
public func buildShade(shape: ShadeShape, diameter: Double, poly: Int, wall: Double, hole: Double,
                       style: ShadeStyle = .plain) -> ShadeModel {
  let (S, N) = style.grid(poly: poly)
  let (prof, inner) = outlines(shape: shape, diameter: diameter, rows: N, wall: wall, style: style)
  return buildShell(prof: prof, inner: inner, sides: S, wall: wall, style: style, R: diameter / 2,
                    bottom: .hole(hole), plate: LampSpec.plate)
}

/// The bottom of a shell: the lamp shade's plate with a socket hole, or a closed floor.
public enum ShellBottom: Sendable, Equatable {
  case hole(Double)
  case solid
}

/// Keeps every triangle facing away from the solid: `ref` points outwards.
struct MeshBuilder {
  var tris: [Vec3] = []
  mutating func add(_ a: Vec3, _ b: Vec3, _ c: Vec3, _ ref: Vec3) {
    let n = cross(b - a, c - a)
    if dot(n, ref) < 0 { tris.append(a); tris.append(c); tris.append(b) } else { tris.append(a); tris.append(b); tris.append(c) }
  }
  static func centroid(_ a: Vec3, _ b: Vec3, _ c: Vec3) -> Vec3 { (a + b + c) / 3 }

  /// Ring `A` to the ring of the same size `B` beside it, quad by quad.
  mutating func band(_ A: [Vec3], _ B: [Vec3], _ ref: (Vec3) -> Vec3) {
    let n = A.count
    for j in 0..<n {
      let a0 = A[j], a1 = A[(j + 1) % n], b0 = B[j], b1 = B[(j + 1) % n]
      add(a0, a1, b1, ref(Self.centroid(a0, a1, b1)))
      add(a0, b1, b0, ref(Self.centroid(a0, b1, b0)))
    }
  }

  /// A flat ring (star-shaped around the axis, corners in order of angle) filled to its centre.
  mutating func fan(_ A: [Vec3], _ ref: Vec3) {
    let c = Vec3(0, 0, A[0].z)
    for j in 0..<A.count { add(c, A[j], A[(j + 1) % A.count], ref) }
  }

  /// Both loops start at angle 0, corners in order of angle; joined in that order.
  mutating func zipByAngle(_ A: [Vec3], _ B: [Vec3], _ ref: Vec3) {
    let na = A.count, nb = B.count
    var i = 0, j = 0
    while i < na || j < nb {
      if i < na && (j >= nb || (i + 1) * nb <= (j + 1) * na) {
        add(A[i], A[(i + 1) % na], B[j % nb], ref); i += 1
      } else {
        add(A[i % na], B[(j + 1) % nb], B[j], ref); j += 1
      }
    }
  }

  /// Two flat loops around the axis (corners in order of angle, any starting angle), joined
  /// by the real angles of their edges' middles: each corner fans to the points of the other
  /// loop nearest to it (up to halfway along its sides), which it can see when the loops keep
  /// their distance (see `ringToCircle`). Uneven corners (crystal) still pair up.
  mutating func zipAngles(_ A: [Vec3], _ B: [Vec3], _ ref: Vec3) { zipAngles(A, B) { _ in ref } }

  /// `zipAngles` for loops at different heights (a shoulder): `ref` gives each triangle's
  /// outside from its centre.
  mutating func zipAngles(_ A: [Vec3], _ B: [Vec3], ref: (Vec3) -> Vec3) {
    let twoPi = 2 * Double.pi
    let a0 = atan2(A[0].y, A[0].x)
    func rel(_ p: Vec3) -> Double {
      var t = atan2(p.y, p.x) - a0
      while t < 0 { t += twoPi }
      while t >= twoPi { t -= twoPi }
      return t
    }
    let start = B.indices.min { rel(B[$0]) < rel(B[$1]) }!
    let Bs = Array(B[start...] + B[..<start])
    let na = A.count, nb = Bs.count
    let ta = A.map(rel) + [twoPi], tb = Bs.map(rel) + [rel(Bs[0]) + twoPi]
    var i = 0, j = 0
    while i < na || j < nb {
      if i < na && (j >= nb || ta[i] + ta[i + 1] <= tb[j] + tb[j + 1]) {
        let a = A[i], b = A[(i + 1) % na], c = Bs[j % nb]
        add(a, b, c, ref(Self.centroid(a, b, c))); i += 1
      } else {
        let a = A[i % na], b = Bs[(j + 1) % nb], c = Bs[j % nb]
        add(a, b, c, ref(Self.centroid(a, b, c))); j += 1
      }
    }
  }

  /// A flat ring that may zigzag, joined to the circle `circle` (radius `r`) inside it: first
  /// along the ring's own rays to a plain polygon (a wedge between two rays can't fold), whose
  /// flats stay outside the circle even at the widest gap between corners, then that polygon
  /// to the circle by angle.
  mutating func ringToCircle(_ A: [Vec3], _ circle: [Vec3], r: Double, _ ref: Vec3) {
    let rmin = A.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }.min() ?? r
    var gap = 0.0
    for j in A.indices {
      let p = A[j], q = A[(j + 1) % A.count]
      var d = atan2(q.y, q.x) - atan2(p.y, p.x)
      while d < 0 { d += 2 * Double.pi }
      gap = max(gap, d)
    }
    let need = r / cos(min(gap, 3) / 2)  // the polygon's flats reach the circle at this radius
    let rc = need < rmin ? (need + rmin) / 2 : rmin * 0.999
    let C = A.map { p -> Vec3 in
      let l = (p.x * p.x + p.y * p.y).squareRoot()
      return Vec3(p.x / l * rc, p.y / l * rc, p.z)
    }
    for j in 0..<A.count {
      let k = (j + 1) % A.count
      add(A[j], A[k], C[k], ref)
      add(A[j], C[k], C[j], ref)
    }
    zipAngles(C, circle, ref)
  }

  static func circle(_ r: Double, _ z: Double, _ n: Int, start: Double = 0) -> [Vec3] {
    (0..<n).map { m in
      let a = start + 2 * Double.pi * Double(m) / Double(n)
      return Vec3(r * cos(a), r * sin(a), z)
    }
  }
}

/// Size, volume and steepest overhang of a finished triangle list.
func meshFigures(_ tris: [Vec3]) -> (width: Double, depth: Double, height: Double, volume: Double, overhang: Double) {
  var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
  var maxZ = 0.0, vol = 0.0, down = 0.0  // steepest downward face as -nz/|n| (one asin at the end)
  for v in tris {
    minX = min(minX, v.x); maxX = max(maxX, v.x)
    minY = min(minY, v.y); maxY = max(maxY, v.y)
    maxZ = max(maxZ, v.z)
  }
  var t = 0
  while t < tris.count {
    let a = tris[t], b = tris[t + 1], c = tris[t + 2]
    t += 3
    vol += dot(a, cross(b, c)) / 6
    if a.z < 0.01 && b.z < 0.01 && c.z < 0.01 { continue }  // face on the bed
    let n = cross(b - a, c - a)
    let l = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
    if l > 0 && n.z < 0 { down = max(down, -n.z / l) }
  }
  return (maxX - minX, maxY - minY, maxZ, vol, asin(min(1, down)) * 180 / Double.pi)
}

/// An outer and an inner shell from their outlines, a flat top rim, and the bottom: the lamp
/// shade's plate with its socket hole, or a closed floor `plate` mm thick. `pressFrom`: the
/// smooth finishes' pattern starts at this height (below it, a stacking foot stays plain);
/// `firstRow`: low-poly rings below it are plain base rings.
func buildShell(prof: [(r: Double, z: Double)], inner: [(r: Double, z: Double)], sides S: Int, wall: Double,
                style: ShadeStyle, R: Double, bottom: ShellBottom, plate: Double,
                pressFrom: Double = 0, firstRow: Int = 0,
                top: ((_ outer: [Vec3], _ inner: [Vec3], inout MeshBuilder) -> Void)? = nil) -> ShadeModel {
  let N = prof.count - 1
  var mb = MeshBuilder()
  mb.tris.reserveCapacity((4 * S * N + 6 * S + 4 * LampSpec.holeSegments) * 3)
  func outward(_ p: Vec3) -> Vec3 { Vec3(p.x, p.y, 0) }
  func inward(_ p: Vec3) -> Vec3 { Vec3(-p.x, -p.y, 0) }

  let (O, I) = shellRings(prof: prof, inner: inner, sides: S, wall: wall, style: style, R: R,
                          pressFrom: pressFrom, firstRow: firstRow)
  let n = O[0].count  // corners per ring: S, or 2S with ribs

  func strip(_ A: [Vec3], _ B: [Vec3], _ parity: Int, outer: Bool) {
    for j in 0..<n {
      let a0 = A[j], a1 = A[(j + 1) % n], b0 = B[j], b1 = B[(j + 1) % n]
      let ref = outer ? outward : inward
      if parity == 0 {
        mb.add(a0, a1, b0, ref(MeshBuilder.centroid(a0, a1, b0)))
        mb.add(b0, a1, b1, ref(MeshBuilder.centroid(b0, a1, b1)))
      } else {
        mb.add(a0, a1, b1, ref(MeshBuilder.centroid(a0, a1, b1)))
        mb.add(a0, b1, b0, ref(MeshBuilder.centroid(a0, b1, b0)))
      }
    }
  }
  for i in 0..<N {
    let parity = max(0, i - firstRow) % 2
    strip(O[i], O[i + 1], parity, outer: true)
    strip(I[i], I[i + 1], parity, outer: false)
  }
  let up = Vec3(0, 0, 1), down = Vec3(0, 0, -1)
  if let top {
    top(O[N], I[N], &mb)  // something else closes the top (a screw neck)
  } else {
    for j in 0..<n {
      let o0 = O[N][j], o1 = O[N][(j + 1) % n], i0 = I[N][j], i1 = I[N][(j + 1) % n]
      mb.add(o0, o1, i1, up)
      mb.add(o0, i1, i0, up)
    }
  }

  switch bottom {
  case .solid:
    // Closed floor: both rings are star-shaped around the axis, so a fan fills them.
    mb.fan(O[0], down)
    mb.fan(I[0], up)
  case .hole(let hole):
    // Bottom plate with the socket hole.
    let h = hole / 2, segs = LampSpec.holeSegments
    let c0 = MeshBuilder.circle(h, 0, segs), cT = MeshBuilder.circle(h, plate, segs)
    func zipLoops(_ A: [Vec3], _ B: [Vec3], _ ref: Vec3) {
      let na = A.count, nb = B.count
      var i = 0, j = 0
      func d2(_ p: Vec3, _ q: Vec3) -> Double { (p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y) }
      while i < na || j < nb {
        // Stitch with the shorter diagonal so no triangle folds into the hole.
        let advA = j >= nb || (i < na && d2(A[(i + 1) % na], B[j % nb]) <= d2(A[i % na], B[(j + 1) % nb]))
        if advA { mb.add(A[i % na], A[(i + 1) % na], B[j % nb], ref); i += 1 }
        else { mb.add(A[i % na], B[(j + 1) % nb], B[j % nb], ref); j += 1 }
      }
    }
    if style.finish == .lowPoly && n == S {
      zipLoops(O[0], c0, down)
      zipLoops(I[0], cT, up)
    } else if style.finish != .lowPoly {
      // A pressed ring can zigzag hard next to the hole: step to a circle along its rays first.
      mb.ringToCircle(O[0], c0, r: h, down)
      mb.ringToCircle(I[0], cT, r: h, up)
    } else {
      // With ribs the bottom ring has extra corners on its flats; next to a small hole the
      // shorter-diagonal rule can then run round the hole and fold the plate, so ribbed rings
      // are joined in order of angle instead.
      mb.zipByAngle(O[0], c0, down)
      mb.zipByAngle(I[0], cT, up)
    }
    for m in 0..<segs {
      let a = c0[m], b = c0[(m + 1) % segs], c = cT[(m + 1) % segs], d = cT[m]
      mb.add(a, b, c, inward(MeshBuilder.centroid(a, b, c)))
      mb.add(a, c, d, inward(MeshBuilder.centroid(a, c, d)))
    }
  }

  let f = meshFigures(mb.tris)
  // For a plain ring the inner radius is the flats, r·cos(π/S), as on the web page.
  return ShadeModel(
    triangles: mb.tris, sides: S, rows: N, volume: f.volume, overhang: f.overhang,
    width: f.width, depth: f.depth, height: f.height,
    topOpening: 2 * inRadius(I[N]),
    innerProfile: (0...N).map { (r: inRadius(I[$0]), z: inner[$0].z) },
    smooth: style.finish != .lowPoly,
    outerTop: O[N], innerRings: I
  )
}

/// The corners of one ring at radius `r` (`outer`: the outer ring's radius, which sets the
/// size of ribs and crystal for both shells).
/// - Diamonds: every other row is turned by half a facet. Twist turns row i by i/N of it.
/// - Ribs: a corner in the middle of each facet, pushed in.
/// - Crystal: corners moved in and sideways at random (the same for both shells).
/// The bottom ring is never ribbed or roughened, so the plate and its hole stay as they are.
func ringPoints(_ r: Double, _ z: Double, outer ro: Double, row i: Int, rows N: Int, sides S: Int,
                style: ShadeStyle) -> [Vec3] {
  let ribbed = style.ribs > 0
  let n = ribbed ? 2 * S : S
  let half = style.pattern == .diamonds ? Double(i % 2) * Double.pi / Double(S) : 0
  let turn = style.twist * Double.pi / 180 * Double(i) / Double(N)
  let flat = cos(Double.pi / Double(S))
  let rough = style.crystal > 0 && i > 0
  var rng = SplitMix(state: style.seed &+ UInt64(i) &* 0xD1B5_4A32_D192_ED03)
  return (0..<n).map { j in
    var p = 2 * Double.pi * Double(j) / Double(n) + half + turn
    var rr = r
    if ribbed && j % 2 == 1 {
      rr = r * flat - (i == 0 ? 0 : style.ribs * ro)
    }
    if rough {
      p += (rng.unit() - 0.5) * style.crystal * 0.6 * Double.pi / Double(n)
      rr -= rng.unit() * style.crystal * 0.14 * ro
    }
    return Vec3(rr * cos(p), rr * sin(p), z)
  }
}

/// dR/dz of the outline at each ring (from its neighbours; one-sided at the ends).
func slopes(_ prof: [(r: Double, z: Double)]) -> [Double] {
  let N = prof.count - 1
  return (0...N).map { i in
    let a = max(0, i - 1), b = min(N, i + 1)
    let dz = prof[b].z - prof[a].z
    return dz > 1e-9 ? (prof[b].r - prof[a].r) / dz : 0
  }
}

/// Outer radius and slope at height `z`, straight between rings.
func profileAt(_ prof: [(r: Double, z: Double)], _ sl: [Double], _ z: Double) -> (r: Double, s: Double) {
  var j = 0
  while j < prof.count - 2 && prof[j + 1].z < z { j += 1 }
  let dz = prof[j + 1].z - prof[j].z
  let f = dz > 1e-9 ? min(1, max(0, (z - prof[j].z) / dz)) : 0
  return (prof[j].r + (prof[j + 1].r - prof[j].r) * f, sl[j] + (sl[j + 1] - sl[j]) * f)
}

/// The corners of every outer and inner ring. Low-poly: `ringPoints` (outer and inner ring i
/// share their corners' angles and inward offsets, so the wall keeps its thickness through
/// ribs and crystal). Smooth finishes: the pattern presses the outer surface in by `press` ×
/// its radius; the inner surface is the outer one at the same height, moved in by the wall ×
/// how steep the surface is there (pattern and outline), so the wall stays `wall` thick
/// square to the surface and never crosses the outer one.
func shellRings(prof: [(r: Double, z: Double)], inner: [(r: Double, z: Double)], sides S: Int, wall: Double,
                style: ShadeStyle, R: Double, innerOnly: Bool = false, pressFrom: Double = 0,
                firstRow: Int = 0, part: RingPart = .all) -> (outer: [[Vec3]], inner: [[Vec3]]) {
  let N = prof.count - 1
  let skipOuter = innerOnly || part == .rimInner
  let outerIndices: [Int] = skipOuter ? [] : part == .top ? [N] : Array(0...N)
  let innerIndices: [Int] = part == .outer ? [] : part == .rimInner || part == .top ? [inner.count - 1] : Array(inner.indices)
  if style.finish == .lowPoly {
    // Rings below `firstRow` (a stacking foot) are plain base rings, like row 0.
    func row(_ i: Int) -> Int { max(0, i - firstRow) }
    let rows = N - firstRow
    let O = outerIndices.map { ringPoints(prof[$0].r, prof[$0].z, outer: prof[$0].r, row: row($0), rows: rows, sides: S, style: style) }
    let I = innerIndices.map { ringPoints(inner[$0].r, inner[$0].z, outer: prof[$0].r, row: row($0), rows: rows, sides: S, style: style) }
    return (O, I)
  }
  let top = prof[N].z, hr = (top - pressFrom) / R, sl = slopes(prof)
  func ring(_ z: Double, _ w: Double) -> [Vec3] {
    let (ro, s) = profileAt(prof, sl, z)
    let u = min(1, max(0, (z - pressFrom) / (top - pressFrom)))
    let plain = z < pressFrom - 1e-9
    return (0..<S).map { j in
      let th = 2 * Double.pi * Double(j) / Double(S)
      if plain {
        let r = ro - w * (1 + s * s).squareRoot()
        return Vec3(r * cos(th), r * sin(th), z)
      }
      let d = style.press(th, u, heightRatio: hr)
      var r = ro * (1 - d)
      if w > 0 {
        let e = 1e-4
        let dth = (style.press(th + e, u, heightRatio: hr) - style.press(th - e, u, heightRatio: hr)) / (2 * e)
        let du = (style.press(th, u + e, heightRatio: hr) - style.press(th, u - e, heightRatio: hr)) / (2 * e)
        let gth = dth / max(1e-6, 1 - d)            // (1/r)·dr/dθ
        let gz = s * (1 - d) - ro * du / (top - pressFrom)  // dr/dz
        r -= w * (1 + gth * gth + gz * gz).squareRoot()
      }
      return Vec3(r * cos(th), r * sin(th), z)
    }
  }
  let O = outerIndices.map { ring(prof[$0].z, 0) }
  let I = innerIndices.map { ring(inner[$0].z, wall) }
  return (O, I)
}

/// Which rings `shellRings` works out: all, the outer ones only (sizes on the plate), only
/// the inner ring at the rim (what a lid's plug or a stacking foot must pass), or the outer and
/// inner ring at the top (where a screw neck starts).
enum RingPart { case all, outer, rimInner, top }

/// Distance from the axis to the nearest point of a ring's outline (the flats of a plain ring).
func inRadius(_ ring: [Vec3]) -> Double {
  var best = Double.infinity
  for k in ring.indices {
    let a = SIMD2(ring[k].x, ring[k].y), b = SIMD2(ring[(k + 1) % ring.count].x, ring[(k + 1) % ring.count].y)
    let e = b - a
    let t = max(0, min(1, -(a.x * e.x + a.y * e.y) / max(1e-12, e.x * e.x + e.y * e.y)))
    let q = a + e * t
    best = min(best, (q.x * q.x + q.y * q.y).squareRoot())
  }
  return best
}

/// Width, depth and height of a shade without building the mesh (the ring corners are its
/// outermost points; the socket hole lies inside). Same numbers as `ShadeModel`'s.
public func shadeExtents(shape: ShadeShape, diameter: Double, poly: Int, wall: Double, style: ShadeStyle = .plain)
  -> (width: Double, depth: Double, height: Double) {
  let (S, N) = style.grid(poly: poly)
  let (outer, inner) = outlines(shape: shape, diameter: diameter, rows: N, wall: wall, style: style)
  let (O, I) = shellRings(prof: outer, inner: inner, sides: S, wall: wall, style: style, R: diameter / 2)
  var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity, maxZ = 0.0
  for ring in O + I {
    for v in ring {
      minX = min(minX, v.x); maxX = max(maxX, v.x)
      minY = min(minY, v.y); maxY = max(maxY, v.y)
      maxZ = max(maxZ, v.z)
    }
  }
  return (maxX - minX, maxY - minY, maxZ)
}

/// Outer outline (radius, height) of each ring, and the inner one: the wall offset inwards
/// by `wall`, mitred at the corners, starting on top of the plate. The style's stretch scales
/// the height and its waves pull every other ring in (the inner wall follows the folds).
func outlines(shape: ShadeShape, diameter: Double, rows N: Int, wall: Double, style: ShadeStyle = .plain)
  -> (outer: [(r: Double, z: Double)], inner: [(r: Double, z: Double)]) {
  let R = diameter / 2
  var prof = shape.rings(N).map { (r: $0.r * R, z: $0.z * R * style.stretch) }
  if style.waves > 0 {
    for i in stride(from: 1, through: N, by: 2) { prof[i].r *= 1 - style.waves }
  }
  return (prof, innerOutline(prof, wall: wall, plate: LampSpec.plate, style: style))
}

/// The inner outline for an outer one: low-poly offsets the wall square to each facet row,
/// mitred at the corners, starting on top of the plate; smooth finishes keep the outer rings'
/// heights (see below).
func innerOutline(_ prof: [(r: Double, z: Double)], wall: Double, plate: Double, style: ShadeStyle)
  -> [(r: Double, z: Double)] {
  let N = prof.count - 1
  func ang(_ i: Int) -> Double { atan2(prof[i + 1].r - prof[i].r, prof[i + 1].z - prof[i].z) }
  var inner: [(r: Double, z: Double)] = []
  if style.finish != .lowPoly {
    // Smooth finishes: inner rings at the outer rings' heights (the plate's top for the first),
    // in by the wall measured square to the outline, so a pattern that changes with height
    // lines up inside and out and the rim stays flat.
    let sl = slopes(prof)
    for (i, p) in prof.enumerated() {
      let z = i == 0 ? plate : p.z
      let (r, s) = profileAt(prof, sl, z)
      inner.append((r - wall * (1 + s * s).squareRoot(), z))
    }
  } else {
  for (i, p) in prof.enumerated() {
    if i == 0 {
      let a = ang(0)
      inner.append((p.r + plate * tan(a) - wall / cos(a), plate))
    } else if i == N {
      let a = ang(N - 1)
      inner.append((p.r - wall * cos(a), p.z + wall * sin(a)))
    } else {
      let a1 = ang(i - 1), a2 = ang(i), b = (a1 + a2) / 2, m = wall / cos((a2 - a1) / 2)
      inner.append((p.r - m * cos(b), p.z + m * sin(b)))
    }
  }
  }
  // Fine grids: inner rings that would sit below the plate's top fold the wall. Spread them
  // evenly between the plate and the first ring clear of it (low-poly rows never need this).
  if let k = (1...N).first(where: { inner[$0].z > plate + 0.2 }), k > 1 {
    for i in 1..<k {
      let f = Double(i) / Double(k)
      inner[i] = (inner[0].r + (inner[k].r - inner[0].r) * f, inner[0].z + (inner[k].z - inner[0].z) * f)
    }
  }
  // At a sharp outward corner (the gem's waist) close rows push their inner points past each
  // other and the wall folds. Run the inner wall straight across that corner instead: it gets
  // a little thicker there, never thinner.
  let eps = 1e-3
  var i = 1
  while i <= N {
    if inner[i].z > inner[i - 1].z + eps { i += 1; continue }
    let zLow = inner[i].z, zHigh = inner[i - 1].z
    var a = i - 1
    while a > 0 && inner[a].z >= zLow - eps { a -= 1 }
    var b = i
    while b < N && inner[b].z <= zHigh + eps { b += 1 }
    for j in (a + 1)..<b {
      let f = Double(j - a) / Double(b - a)
      inner[j] = (inner[a].r + (inner[b].r - inner[a].r) * f, inner[a].z + (inner[b].z - inner[a].z) * f)
    }
    i = b + 1  // a..b now climbs; carry on above it
  }
  return inner
}

/// Widest socket hole the bottom plate can take: the plate keeps at least `LampSpec.plateRing` mm
/// between the hole and the inner wall's flats. Rounded down to 0.5 mm.
public func maxHole(shape: ShadeShape, diameter: Double, poly: Int, wall: Double, style: ShadeStyle = .plain) -> Double {
  let (S, N) = style.grid(poly: poly)
  let (outer, inner) = outlines(shape: shape, diameter: diameter, rows: N, wall: wall, style: style)
  // The plate's inner edge: the flats of the plain ring, or the pressed ring of a finish.
  let flats = style.finish == .lowPoly ? inner[0].r * cos(Double.pi / Double(S))
    : inRadius(shellRings(prof: outer, inner: Array(inner.prefix(1)), sides: S, wall: wall, style: style,
                          R: diameter / 2, innerOnly: true).inner[0])
  return ((flats - LampSpec.plateRing) * 2 * 2).rounded(.down) / 2
}

/// How a bulb sits in the shade.
public struct BulbFit: Sendable, Equatable {
  /// Smallest gap between glass and inner wall, mm (negative: they touch). nil when no part
  /// of the glass is beside the wall.
  public let gap: Double?
  /// How far the glass top is above the shade's top (positive: pokes out).
  public let over: Double
  /// Whether the bulb goes in through the top opening (2 mm play).
  public let passes: Bool
}

/// `bulb` is already lowered for the socket (`drop`).
public func bulbFit(model: ShadeModel, bulb: BulbSpec, socketTop: Double) -> BulbFit {
  let plate = LampSpec.plate
  let r = bulb.diameter / 2, rz = r * bulb.stretch, cz = plate + bulb.top - rz
  let prof = model.innerProfile
  var gap = Double.infinity
  for k in 0...40 {
    let z = cz - rz + (2 * rz) * Double(k) / 40
    if z <= plate + socketTop || z > prof[prof.count - 1].z { continue }
    let t = (z - cz) / rz
    let rb = r * max(0, 1 - t * t).squareRoot()
    var rs: Double?
    for i in 0..<(prof.count - 1) {
      let (r0, z0) = prof[i], (r1, z1) = prof[i + 1]
      if z >= min(z0, z1) && z <= max(z0, z1) {
        rs = z1 == z0 ? min(r0, r1) : r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        break
      }
    }
    if let rs { gap = min(gap, rs - rb) }
  }
  return BulbFit(gap: gap.isFinite ? gap : nil, over: plate + bulb.top - model.height,
                 passes: model.topOpening >= bulb.diameter + 2)
}
