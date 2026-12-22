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

  public var triangleCount: Int { triangles.count / 3 }
}

/// Builds the shade as the web page does: an outer and an inner faceted shell (rings offset
/// by half a facet every other row), a flat top rim, and a bottom plate with a round hole for
/// the socket's shade ring. With `.plain` style the triangles are exactly the web page's;
/// the style can turn the rings (twist), stretch the height and line the rows up (panels).
public func buildShade(shape: ShadeShape, diameter: Double, poly: Int, wall: Double, hole: Double,
                       style: ShadeStyle = .plain) -> ShadeModel {
  let level = Level.of(poly)
  let S = level.sides, N = level.rows
  let plate = LampSpec.plate
  let (prof, inner) = outlines(shape: shape, diameter: diameter, rows: N, wall: wall, stretch: style.stretch)
  var tris: [Vec3] = []
  tris.reserveCapacity((4 * S * N + 2 * S + 2 * (S + LampSpec.holeSegments) + 2 * LampSpec.holeSegments) * 3)

  // Keeps every triangle facing away from the solid: `ref` points outwards.
  func add(_ a: Vec3, _ b: Vec3, _ c: Vec3, _ ref: Vec3) {
    let n = cross(b - a, c - a)
    if dot(n, ref) < 0 { tris.append(a); tris.append(c); tris.append(b) } else { tris.append(a); tris.append(b); tris.append(c) }
  }
  func centroid(_ a: Vec3, _ b: Vec3, _ c: Vec3) -> Vec3 { (a + b + c) / 3 }
  func outward(_ p: Vec3) -> Vec3 { Vec3(p.x, p.y, 0) }
  func inward(_ p: Vec3) -> Vec3 { Vec3(-p.x, -p.y, 0) }

  let O = prof.enumerated().map { ringPoints($0.element.r, $0.element.z, row: $0.offset, rows: N, sides: S, style: style) }
  let I = inner.enumerated().map { ringPoints($0.element.r, $0.element.z, row: $0.offset, rows: N, sides: S, style: style) }

  func strip(_ A: [Vec3], _ B: [Vec3], _ parity: Int, outer: Bool) {
    for j in 0..<S {
      let a0 = A[j], a1 = A[(j + 1) % S], b0 = B[j], b1 = B[(j + 1) % S]
      let ref = outer ? outward : inward
      if parity == 0 {
        add(a0, a1, b0, ref(centroid(a0, a1, b0)))
        add(b0, a1, b1, ref(centroid(b0, a1, b1)))
      } else {
        add(a0, a1, b1, ref(centroid(a0, a1, b1)))
        add(a0, b1, b0, ref(centroid(a0, b1, b0)))
      }
    }
  }
  for i in 0..<N {
    strip(O[i], O[i + 1], i % 2, outer: true)
    strip(I[i], I[i + 1], i % 2, outer: false)
  }
  let up = Vec3(0, 0, 1), down = Vec3(0, 0, -1)
  for j in 0..<S {
    let o0 = O[N][j], o1 = O[N][(j + 1) % S], i0 = I[N][j], i1 = I[N][(j + 1) % S]
    add(o0, o1, i1, up)
    add(o0, i1, i0, up)
  }

  // Bottom plate with the socket hole.
  let h = hole / 2, segs = LampSpec.holeSegments
  var c0: [Vec3] = [], cT: [Vec3] = []
  for m in 0..<segs {
    let a = 2 * Double.pi * Double(m) / Double(segs)
    c0.append(Vec3(h * cos(a), h * sin(a), 0))
    cT.append(Vec3(h * cos(a), h * sin(a), plate))
  }
  func zipLoops(_ A: [Vec3], _ B: [Vec3], _ ref: Vec3) {
    let na = A.count, nb = B.count
    var i = 0, j = 0
    func d2(_ p: Vec3, _ q: Vec3) -> Double { (p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y) }
    while i < na || j < nb {
      // Stitch with the shorter diagonal so no triangle folds into the hole.
      let advA = j >= nb || (i < na && d2(A[(i + 1) % na], B[j % nb]) <= d2(A[i % na], B[(j + 1) % nb]))
      if advA { add(A[i % na], A[(i + 1) % na], B[j % nb], ref); i += 1 }
      else { add(A[i % na], B[(j + 1) % nb], B[j % nb], ref); j += 1 }
    }
  }
  zipLoops(O[0], c0, down)
  zipLoops(I[0], cT, up)
  for m in 0..<segs {
    let a = c0[m], b = c0[(m + 1) % segs], c = cT[(m + 1) % segs], d = cT[m]
    add(a, b, c, inward(centroid(a, b, c)))
    add(a, c, d, inward(centroid(a, c, d)))
  }

  // Figures.
  var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity
  var maxZ = 0.0, vol = 0.0, over = 0.0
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
    if l > 0 && n.z < 0 { over = max(over, asin(min(1, -n.z / l)) * 180 / Double.pi) }
  }
  let cosS = cos(Double.pi / Double(S))
  return ShadeModel(
    triangles: tris, sides: S, rows: N, volume: vol, overhang: over,
    width: maxX - minX, depth: maxY - minY, height: maxZ,
    topOpening: 2 * inner[N].r * cosS,
    innerProfile: inner.map { (r: $0.r * cosS, z: $0.z) }
  )
}

/// The corners of one ring. Diamonds: every other row is turned by half a facet. Twist turns
/// row i by i/N of the twist (the bottom ring stays put, so the plate is the same).
func ringPoints(_ r: Double, _ z: Double, row i: Int, rows N: Int, sides S: Int, style: ShadeStyle) -> [Vec3] {
  let half = style.pattern == .diamonds ? Double(i % 2) * Double.pi / Double(S) : 0
  let turn = style.twist * Double.pi / 180 * Double(i) / Double(N)
  return (0..<S).map { j in
    let p = 2 * Double.pi * Double(j) / Double(S) + half + turn
    return Vec3(r * cos(p), r * sin(p), z)
  }
}

/// Width, depth and height of a shade without building the mesh (the ring corners are its
/// outermost points; the socket hole lies inside). Same numbers as `ShadeModel`'s.
public func shadeExtents(shape: ShadeShape, diameter: Double, poly: Int, wall: Double, style: ShadeStyle = .plain)
  -> (width: Double, depth: Double, height: Double) {
  let level = Level.of(poly)
  let (outer, inner) = outlines(shape: shape, diameter: diameter, rows: level.rows, wall: wall, stretch: style.stretch)
  var minX = Double.infinity, maxX = -Double.infinity, minY = Double.infinity, maxY = -Double.infinity, maxZ = 0.0
  for (i, p) in Array(outer.enumerated()) + Array(inner.enumerated()) {
    for v in ringPoints(p.r, p.z, row: i, rows: level.rows, sides: level.sides, style: style) {
      minX = min(minX, v.x); maxX = max(maxX, v.x)
      minY = min(minY, v.y); maxY = max(maxY, v.y)
      maxZ = max(maxZ, v.z)
    }
  }
  return (maxX - minX, maxY - minY, maxZ)
}

/// Outer outline (radius, height) of each ring, and the inner one: the wall offset inwards
/// by `wall`, mitred at the corners, starting on top of the plate. `stretch` scales the height.
func outlines(shape: ShadeShape, diameter: Double, rows N: Int, wall: Double, stretch: Double = 1)
  -> (outer: [(r: Double, z: Double)], inner: [(r: Double, z: Double)]) {
  let R = diameter / 2
  let plate = LampSpec.plate
  let prof = shape.rings(N).map { (r: $0.r * R, z: $0.z * R * stretch) }
  func ang(_ i: Int) -> Double { atan2(prof[i + 1].r - prof[i].r, prof[i + 1].z - prof[i].z) }
  var inner: [(r: Double, z: Double)] = []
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
  return (prof, inner)
}

/// Widest socket hole the bottom plate can take: the plate keeps at least `LampSpec.plateRing` mm
/// between the hole and the inner wall's flats. Rounded down to 0.5 mm.
public func maxHole(shape: ShadeShape, diameter: Double, poly: Int, wall: Double, stretch: Double = 1) -> Double {
  let level = Level.of(poly)
  let inner = outlines(shape: shape, diameter: diameter, rows: level.rows, wall: wall, stretch: stretch).inner
  let flats = inner[0].r * cos(Double.pi / Double(level.sides))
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
