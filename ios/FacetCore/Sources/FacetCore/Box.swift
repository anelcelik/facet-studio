import Foundation

/// Everything the user picks for a box: a rounded rectangle with straight walls.
public struct BoxDesign: Codable, Hashable, Sendable {
  /// Outside, mm.
  public var width: Int
  public var depth: Int
  public var height: Int
  /// Corner radius outside, mm.
  public var corner: Int
  public var wall: Double
  public var lid: Bool
  public var stackable: Bool
  public var color: ShadeColor

  public static let sideRange: ClosedRange<Int> = 30...400
  public static let heightRange: ClosedRange<Int> = 15...400
  public static let cornerRange: ClosedRange<Int> = 1...30

  public init(width: Int = 120, depth: Int = 80, height: Int = 60, corner: Int = 8, wall: Double = 1.6,
              lid: Bool = false, stackable: Bool = false, color: ShadeColor = .natural) {
    self.width = width; self.depth = depth; self.height = height; self.corner = corner
    self.wall = wall; self.lid = lid; self.stackable = stackable; self.color = color
  }

  public static let standard = BoxDesign()

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let d = BoxDesign.standard
    width = (try? c.decodeIfPresent(Int.self, forKey: .width)) ?? d.width
    depth = (try? c.decodeIfPresent(Int.self, forKey: .depth)) ?? d.depth
    height = (try? c.decodeIfPresent(Int.self, forKey: .height)) ?? d.height
    corner = (try? c.decodeIfPresent(Int.self, forKey: .corner)) ?? d.corner
    wall = (try? c.decodeIfPresent(Double.self, forKey: .wall)) ?? d.wall
    lid = (try? c.decodeIfPresent(Bool.self, forKey: .lid)) ?? d.lid
    stackable = (try? c.decodeIfPresent(Bool.self, forKey: .stackable)) ?? d.stackable
    color = (try? c.decodeIfPresent(ShadeColor.self, forKey: .color)) ?? d.color
  }

  public var steppedWall: Double { snapWall(wall) }

  /// Corner radius used: at least the wall + 0.5 mm, so the inside corners stay round (a
  /// stackable box: past its foot's inside, so the step stays 45° round the corners too), and
  /// at most half the shorter side.
  var radius: Double {
    let t = steppedWall
    let least = stackable ? 2 * t + VesselSpec.stackPlay + 0.5 : t + 0.5
    return min(Double(min(width, depth)) / 2 - 1, max(least, Double(corner)))
  }

  public func clamped(to bed: PrinterBed) -> BoxDesign {
    var d = self
    d.wall = steppedWall
    let lim = sideLimit(bed)
    d.width = min(lim.width, max(Self.sideRange.lowerBound, width))
    d.depth = min(lim.depth, max(Self.sideRange.lowerBound, depth))
    d.height = min(heightLimit(bed), max(Self.heightRange.lowerBound, height))
    d.corner = min(Self.cornerRange.upperBound, max(Self.cornerRange.lowerBound, corner))
    return d
  }

  public func sideLimit(_ bed: PrinterBed) -> (width: Int, depth: Int) {
    (max(Self.sideRange.lowerBound, min(Self.sideRange.upperBound, Int(bed.x.rounded(.down)))),
     max(Self.sideRange.lowerBound, min(Self.sideRange.upperBound, Int(bed.y.rounded(.down)))))
  }

  public func heightLimit(_ bed: PrinterBed) -> Int {
    max(Self.heightRange.lowerBound, min(Self.heightRange.upperBound, Int(bed.z.rounded(.down))))
  }

  public var fileBase: String {
    var name = "box_\(width)x\(depth)x\(height)_r\(corner)_w" + String(format: "%.1f", steppedWall)
    if lid { name += "_lid" }
    if stackable { name += "_stack" }
    return name
  }

  public var geometryKey: String { fileBase }

  public func build() -> BoxModel {
    let t = steppedWall, w = Double(width), d = Double(depth), h = Double(height), r = radius
    let play = VesselSpec.stackPlay, fh = VesselSpec.footHeight, floor = VesselSpec.floor
    // Outer and inner outlines as (inset from the outside, height).
    var outer: [(inset: Double, z: Double)] = [(0, 0), (0, h)]
    var inner: [(inset: Double, z: Double)] = [(t, floor), (t, h)]
    if stackable {
      // A foot that fits inside the rim below (inset by the wall and the play), then a 45°
      // step out to the walls. The inner wall follows the step at the wall's thickness.
      let f = t + play
      outer = [(f, 0), (f, fh), (0, fh + f), (0, h)]
      inner = [(t + f, floor), (t + f, fh + t * (2.0.squareRoot() - 1)), (t, fh + play + t * 2.0.squareRoot()), (t, h)]
    }
    let O = outer.map { roundedRect(w, d, r, inset: $0.inset, z: $0.z) }
    let I = inner.map { roundedRect(w, d, r, inset: $0.inset, z: $0.z) }
    var mb = MeshBuilder()
    let up = Vec3(0, 0, 1), down = Vec3(0, 0, -1)
    for k in 1..<O.count { mb.band(O[k - 1], O[k]) { Vec3($0.x, $0.y, 0) } }
    for k in 1..<I.count { mb.band(I[k - 1], I[k]) { Vec3(-$0.x, -$0.y, 0) } }
    mb.band(O[O.count - 1], I[I.count - 1]) { _ in up }  // rim
    mb.fan(O[0], down)
    mb.fan(I[0], up)
    let body = boxModel(mb.tris)
    let innerW = w - 2 * t, innerD = d - 2 * t, ri = max(0.5, r - t)
    let capacity = (innerW * innerD - (4 - Double.pi) * ri * ri) * (h - floor) / 1000
    guard lid else { return BoxModel(body: body, lid: nil, capacity: capacity) }

    // Lid upside down: plate reaching past the walls, hollow plug inside the rim.
    let lt = VesselSpec.lidThickness, ph = VesselSpec.plugHeight
    let po = t + VesselSpec.lidPlay, pi = po + VesselSpec.plugWall
    let L0 = roundedRect(w, d, r, inset: -VesselSpec.lidOverhang, z: 0)
    let L1 = roundedRect(w, d, r, inset: -VesselSpec.lidOverhang, z: lt)
    let P1 = roundedRect(w, d, r, inset: po, z: lt), P2 = roundedRect(w, d, r, inset: po, z: lt + ph)
    let Q2 = roundedRect(w, d, r, inset: pi, z: lt + ph), Q1 = roundedRect(w, d, r, inset: pi, z: lt)
    var lb = MeshBuilder()
    lb.fan(L0, down)
    lb.band(L0, L1) { Vec3($0.x, $0.y, 0) }
    lb.band(L1, P1) { _ in up }
    lb.band(P1, P2) { Vec3($0.x, $0.y, 0) }
    lb.band(P2, Q2) { _ in up }
    lb.band(Q2, Q1) { Vec3(-$0.x, -$0.y, 0) }
    lb.fan(Q1, up)
    return BoxModel(body: body, lid: boxModel(lb.tris), capacity: capacity)
  }
}

/// A rounded rectangle `w` × `d` with corner radius `r`, moved in by `inset` (out when negative),
/// at height `z`: 4 corners of 13 points, counter-clockwise from the right side. Insets share
/// the corner centres while the radius allows, so point k of two outlines lie on the same normal
/// and bands between them never fold; below 0.5 mm the radius stops and the centres move in.
func roundedRect(_ w: Double, _ d: Double, _ r: Double, inset: Double, z: Double) -> [Vec3] {
  let k = 12
  let rr = max(0.5, r - inset)
  let cx = w / 2 - inset - rr, cy = d / 2 - inset - rr
  var pts: [Vec3] = []
  for (q, c) in [(0, (cx, cy)), (1, (-cx, cy)), (2, (-cx, -cy)), (3, (cx, -cy))] {
    for s in 0...k {
      let a = Double.pi / 2 * (Double(q) + Double(s) / Double(k))
      pts.append(Vec3(c.0 + rr * cos(a), c.1 + rr * sin(a), z))
    }
  }
  return pts
}

func boxModel(_ tris: [Vec3]) -> ShadeModel {
  let f = meshFigures(tris)
  return ShadeModel(triangles: tris, sides: 4, rows: 1, volume: f.volume, overhang: f.overhang,
                    width: f.width, depth: f.depth, height: f.height, topOpening: 0, innerProfile: [], smooth: true)
}

/// A built box: the body, the lid beside it, and what it holds.
public struct BoxModel: Sendable {
  public let body: ShadeModel
  public let lid: ShadeModel?
  /// ml up to the rim.
  public let capacity: Double

  /// The lid goes beside the box's longer side, which keeps the two parts closest to square.
  public var plate: ShadeModel {
    guard let lid else { return body }
    return sideBySide(body, lid, alongY: body.depth < body.width)
  }
}
