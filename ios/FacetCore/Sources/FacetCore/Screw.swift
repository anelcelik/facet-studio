import Foundation

/// A screw-on cap for a round container, like a jar: a plain round neck with a thread on top of
/// the body, and a round cap with the matching thread inside. Both print without supports: the
/// thread's flanks are 45°, the shoulder under the neck is never steeper, and the cap prints
/// upside down.
public enum ScrewSpec {
  public static let pitch = 4.0
  /// How far the thread stands out. Its flanks rise over the same distance along the axis: 45°.
  public static let depth = 1.5
  /// Radial room between the two threads (about 0.4 mm square to the flanks).
  public static let play = 0.6
  public static let capWall = 2.0
  /// The neck above the shoulder: about 1¾ turns of thread, a little over 1½ in the cap.
  public static let neckHeight = 12.0
  /// The cap's skirt stops this far above the shoulder, so it never rubs on it.
  public static let capGap = 1.0
  /// Flat top of the thread, as a part of a pitch.
  static let crest = 0.125
  /// Thread-free band at both ends of the neck and of the cap's skirt.
  static let margin = 0.6
  /// The thread runs out over this much of a turn at both ends (helix angle).
  static let runOut = Double.pi / 3
  /// Rings along the axis are about this far apart, with this many corners each.
  static let step = 0.25
  static let segs = 120
  /// Room left on the shoulder so it stays under 45° when the body's top ring moves a little.
  static let shoulderSpare = 0.3
}

/// Distance from the axis.
@inline(__always) func radial(_ p: Vec3) -> Double { (p.x * p.x + p.y * p.y).squareRoot() }

/// Thread height 0…1 at `s`, the place within one pitch (0..<1): up a 45° flank, the flat
/// crest, down the other flank, the flat root.
func threadTooth(_ s: Double) -> Double {
  let a = ScrewSpec.depth / ScrewSpec.pitch, c = ScrewSpec.crest
  if s < a { return s / a }
  if s < a + c { return 1 }
  if s < 2 * a + c { return 1 - (s - a - c) / a }
  return 0
}

/// The neck and cap of one container, in the body's coordinates (the cap as it sits screwed on).
struct ScrewNeck {
  /// The cap's outside, the neck under the thread, the neck's inside.
  let rc: Double, rnr: Double, rni: Double
  /// Where the neck starts (top of the shoulder) and its rim, which the cap's top rests on.
  let z0: Double, top: Double

  var rings: Int { max(8, Int(((top - z0) / ScrewSpec.step).rounded())) }
  var dz: Double { (top - z0) / Double(rings) }
  /// The cap's skirt starts this many rings up the neck: both share the rings' heights, so
  /// their surfaces keep the play exactly.
  var gapRings: Int { max(1, Int((ScrewSpec.capGap / dz).rounded())) }
  var skirtBottom: Double { z0 + Double(gapRings) * dz }

  private func z(_ k: Int) -> Double { k == rings ? top : z0 + Double(k) * dz }

  /// Turns along the helix at (θ, z), counted from the neck's start. A right-hand thread: it
  /// climbs counter-clockwise seen from above, so the cap closes turning clockwise.
  private func turns(_ th: Double, _ z: Double) -> Double { (z - z0) / ScrewSpec.pitch - th / (2 * Double.pi) }

  /// 0 at the thread's ends, 1 between them, ramping over `ScrewSpec.runOut` along the helix.
  private func ramp(_ phi: Double, from a: Double, to b: Double) -> Double {
    let q = ScrewSpec.runOut
    return max(0, min(1, (phi - a) / q)) * max(0, min(1, (b - phi) / q))
  }

  /// Outer surface of the neck. The thread's turn k at angle θ is the helix angle φ = θ + 2πk;
  /// it runs out gently at both ends and stays `margin` clear of the neck's ends.
  func neckRadius(_ th: Double, _ z: Double) -> Double {
    let P = ScrewSpec.pitch, m = ScrewSpec.margin, L = top - z0
    let a = ScrewSpec.depth / P, span = 2 * a + ScrewSpec.crest
    let h = turns(th, z), k = h.rounded(.down)
    let phi = th + 2 * Double.pi * k
    let t = ramp(phi, from: 2 * Double.pi * m / P, to: 2 * Double.pi * ((L - m) / P - span))
    return rnr + ScrewSpec.depth * t * threadTooth(h - k)
  }

  /// Inner surface of the cap's skirt: the neck's thread with the play, its own thread filling
  /// the neck's grooves (counted from one crest's middle to the next) and running out the same
  /// way. Wherever it is, the cap is at least the neck's full thread plus the play, and the
  /// neck at most that thread: the two stay apart at every point of the turn.
  func capRadius(_ th: Double, _ z: Double) -> Double {
    let P = ScrewSpec.pitch, m = ScrewSpec.margin, L = top - z0
    let a = ScrewSpec.depth / P, c = ScrewSpec.crest, mid = a + c / 2
    let h = turns(th, z), k = (h - mid).rounded(.down), s = h - h.rounded(.down)
    let phi = th + 2 * Double.pi * k
    let gap = skirtBottom - z0
    let t = ramp(phi, from: 2 * Double.pi * ((gap + m) / P - (a + c)), to: 2 * Double.pi * ((L - m) / P - (1 + a)))
    return rnr + ScrewSpec.play + ScrewSpec.depth * (1 - t * (1 - threadTooth(s)))
  }

  private func ring(_ k: Int, _ r: (Double, Double) -> Double) -> [Vec3] {
    let zk = z(k), n = ScrewSpec.segs
    return (0..<n).map { m in
      let th = 2 * Double.pi * Double(m) / Double(n)
      let rr = r(th, zk)
      return Vec3(rr * cos(th), rr * sin(th), zk)
    }
  }

  /// Closes the body's top: the shoulder from the body's top rings in to the neck, the
  /// threaded neck, its rim and its inside.
  func addNeck(outer O: [Vec3], inner I: [Vec3], to mb: inout MeshBuilder) {
    let n = ScrewSpec.segs
    let neck = (0...rings).map { ring($0, neckRadius) }
    let in0 = MeshBuilder.circle(rni, z0, n), inTop = MeshBuilder.circle(rni, top, n)
    let out: (Vec3) -> Vec3 = { Vec3($0.x, $0.y, 0) }, inward: (Vec3) -> Vec3 = { Vec3(-$0.x, -$0.y, 0) }
    mb.zipAngles(O, neck[0], ref: out)                      // shoulder outside
    for k in 0..<rings { mb.band(neck[k], neck[k + 1], out) }
    mb.band(neck[rings], inTop) { _ in Vec3(0, 0, 1) }      // rim
    mb.band(inTop, in0, inward)                             // neck inside
    mb.zipAngles(in0, I, ref: inward)                       // shoulder inside
  }

  /// The neck's inside, for what the container holds and its opening.
  var innerRings: [[Vec3]] {
    [MeshBuilder.circle(rni, z0, ScrewSpec.segs), MeshBuilder.circle(rni, top, ScrewSpec.segs)]
  }

  /// The cap, turned over for printing (top on the bed, skirt up): a turn about the x axis, not
  /// a mirror, so the thread keeps its hand.
  func buildCap() -> ShadeModel {
    let n = ScrewSpec.segs, t = VesselSpec.lidThickness
    let skirt = (gapRings...rings).map { ring($0, capRadius) }
    let outBottom = MeshBuilder.circle(rc, skirtBottom, n), outTop = MeshBuilder.circle(rc, top + t, n)
    let out: (Vec3) -> Vec3 = { Vec3($0.x, $0.y, 0) }, inward: (Vec3) -> Vec3 = { Vec3(-$0.x, -$0.y, 0) }
    let up = Vec3(0, 0, 1), down = Vec3(0, 0, -1)
    var mb = MeshBuilder()
    mb.band(outBottom, outTop, out)                         // outside
    mb.fan(outTop, up)                                      // top
    mb.band(outBottom, skirt[0]) { _ in down }              // the skirt's edge
    for k in 0..<(skirt.count - 1) { mb.band(skirt[k], skirt[k + 1], inward) }
    mb.fan(skirt[skirt.count - 1], down)                    // under the top, inside
    let h = top + t
    let tris = mb.tris.map { Vec3($0.x, -$0.y, h - $0.z) }
    let f = meshFigures(tris)
    return ShadeModel(triangles: tris, sides: n, rows: skirt.count - 1, volume: f.volume, overhang: f.overhang,
                      width: f.width, depth: f.depth, height: f.height, topOpening: 0, innerProfile: [],
                      smooth: true)
  }
}
