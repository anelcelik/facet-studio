import Foundation
import XCTest
@testable import FacetCore

/// Open or doubled edges (0 for a closed, consistently oriented solid) and broken triangles.
func meshProblems(_ m: ShadeModel) -> (open: Int, broken: Int) {
  struct K: Hashable { let x: Int64, y: Int64, z: Int64 }
  func k(_ v: Vec3) -> K { K(x: Int64((v.x * 1e6).rounded()), y: Int64((v.y * 1e6).rounded()), z: Int64((v.z * 1e6).rounded())) }
  struct E: Hashable { let a: K, b: K }
  var edges: [E: Int] = [:]
  var broken = 0
  var t = 0
  while t < m.triangles.count {
    let p = [m.triangles[t], m.triangles[t + 1], m.triangles[t + 2]]
    t += 3
    let n = cross(p[1] - p[0], p[2] - p[0])
    if (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot() <= 1e-6 || !p.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) {
      broken += 1
    }
    let v = p.map(k)
    for e in 0..<3 { edges[E(a: v[e], b: v[(e + 1) % 3]), default: 0] += 1 }
  }
  var open = 0
  for (e, c) in edges where c != 1 || edges[E(a: e.b, b: e.a)] != 1 { open += 1 }
  return (open, broken)
}

final class VesselTests: XCTestCase {
  static let bigBed = PrinterBed(x: 350, y: 350, z: 350)

  /// Every shape of both kinds with low-poly and smooth styles at their ends, lid and foot on
  /// and off, small and big.
  static var designs: [Vessel] {
    var out: [Vessel] = []
    var n = 0
    let looks: [(Finish, Int, Int, Int, Int, Int, Int, Int)] = [
      // finish, poly, ribs, waves, crystal, grooves, depth, spin
      (.lowPoly, 1, 0, 0, 0, 20, 4, 90), (.lowPoly, 3, 20, 0, 0, 20, 4, 90), (.lowPoly, 6, 0, 15, 100, 20, 4, 90),
      (.lowPoly, 2, 10, 7, 50, 20, 4, 90), (.smooth, 3, 0, 0, 0, 20, 4, 90), (.fluted, 3, 0, 0, 0, 40, 8, 90),
      (.spiral, 3, 0, 0, 0, 40, 8, 180), (.ripple, 3, 0, 0, 0, 20, 8, 90), (.knurled, 3, 0, 0, 0, 8, 8, 90),
    ]
    for shape in VesselShape.allCases {
      for l in looks {
        var v = Vessel(kind: shape.kind, shape: shape)
        v.finish = l.0; v.poly = l.1; v.ribs = l.2; v.waves = l.3; v.crystal = l.4; v.seed = n
        v.grooves = l.5; v.depth = l.6; v.spin = l.7
        v.diameter = [50, 120, 220][n % 3]
        v.height = [25, 80, 160][(n / 3) % 3]
        v.wall = [1.2, 1.8, 3.0][(n / 2) % 3]
        v.lid = n % 2 == 0
        v.stackable = n % 4 < 2
        out.append(v.clamped(to: bigBed))
        n += 1
      }
    }
    return out
  }

  func testEveryPartIsClosed() {
    for v in Self.designs {
      let m = v.build()
      for (name, part) in [("body", m.body), ("lid", m.lid)] {
        guard let part else { continue }
        let p = meshProblems(part)
        XCTAssertEqual(p.open, 0, "\(v.fileBase) \(name): open edges")
        XCTAssertEqual(p.broken, 0, "\(v.fileBase) \(name): broken triangles")
        XCTAssertGreaterThan(part.volume, 0, "\(v.fileBase) \(name)")
      }
      XCTAssertEqual(meshProblems(m.plate).open, 0, v.fileBase)
    }
  }

  /// The foot goes into the rim below with the play, and the body is wider than that rim, so
  /// it rests on it.
  func testFootFitsTheRimBelow() {
    var feet = 0
    for v in Self.designs {
      let d = Double(v.diameter), h = Double(v.height)
      guard case .foot(let rf) = v.stacking(diameter: d, height: h) else { continue }
      feet += 1
      let body = v.build().body
      let rim = inRadius(body.innerRings.last!)
      let footRing = body.triangles.filter { $0.z < 1e-9 }.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }.max()!
      XCTAssertLessThanOrEqual(footRing, rim - VesselSpec.stackPlay + 1e-6, v.fileBase)
      XCTAssertLessThanOrEqual(footRing, rf + 1e-6, v.fileBase)
      XCTAssertGreaterThan(d / 2 * v.shape.radius(0), rim - VesselSpec.stackPlay, v.fileBase)
    }
    XCTAssertGreaterThan(feet, 5)
  }

  func testLidPlugFitsTheRim() {
    for v in Self.designs where v.lid {
      let m = v.build()
      let lid = m.lid!
      let rim = inRadius(m.body.innerRings.last!)
      // Plug: the lid's corners above the plate, furthest out.
      let plug = lid.triangles.filter { $0.z > VesselSpec.lidThickness + 0.1 }.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }.max()!
      XCTAssertEqual(plug, rim - VesselSpec.lidPlay, accuracy: 1e-6, v.fileBase)
      // The plate reaches past the rim all round: every rim corner is inside the lid's edge.
      let rimR = m.body.outerTop.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }.max()!
      let lidR = lid.triangles.filter { $0.z < 1e-9 }.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }.max()!
      XCTAssertEqual(lidR, rimR + VesselSpec.lidOverhang, accuracy: 1e-6, v.fileBase)
      XCTAssertGreaterThan(inRadius(lid.triangles.filter { $0.z < 1e-9 && ($0.x * $0.x + $0.y * $0.y) > 1 }.sorted {
        atan2($0.y, $0.x) < atan2($1.y, $1.x) }), 0, v.fileBase)
      XCTAssertEqual(lid.height, VesselSpec.lidThickness + VesselSpec.plugHeight, accuracy: 1e-9)
      XCTAssertLessThanOrEqual(lid.overhang, 1, "the lid prints without supports")
    }
  }

  func testBowlsNestAndStraightContainersNeedAFoot() {
    for s in VesselShape.shapes(for: .bowl) { XCTAssertTrue(Vessel(kind: .bowl, shape: s).nests, "\(s)") }
    XCTAssertFalse(Vessel(kind: .container, shape: .straight).nests)
    XCTAssertFalse(Vessel(kind: .container, shape: .barrel).nests)
    var v = Vessel(kind: .container, shape: .straight, stackable: true)
    XCTAssertEqual(v.fileBase, "container-straight_D90_H100_poly3_w1.8_stack")
    v.stackable = false
    XCTAssertEqual(v.fileBase, "container-straight_D90_H100_poly3_w1.8")
    // Stackable on a bowl changes nothing: same file.
    XCTAssertEqual(Vessel(kind: .bowl, stackable: true).fileBase, Vessel(kind: .bowl).fileBase)
  }

  func testCapacity() {
    // Straight smooth container: a cylinder inside the wall, from the floor to the rim.
    let v = Vessel(kind: .container, shape: .straight, diameter: 90, height: 100, wall: 1.8, finish: .smooth)
    let r = 45 - 1.8
    let want = Double.pi * r * r * (100 - VesselSpec.floor) / 1000
    XCTAssertEqual(v.build().capacity, want, accuracy: want * 0.005)
  }

  func testNamesAndKeys() {
    XCTAssertEqual(Vessel(kind: .bowl).fileBase, "bowl-round_D150_H70_poly3_w1.8")
    XCTAssertEqual(Vessel(kind: .bowl, lid: true, finish: .fluted).fileBase, "bowl-round_D150_H70_fluted20-d4_w1.8_lid")
    XCTAssertEqual(Vessel(kind: .container, twist: 30).fileBase, "container-straight_D90_H100_poly3_w1.8_twist30")
    // Colour doesn't change the file.
    XCTAssertEqual(Vessel(kind: .bowl, color: .black).geometryKey, Vessel(kind: .bowl).geometryKey)
  }

  func testOldSaveAndWrongShape() throws {
    let json = #"{"kind":"container","diameter":70}"#
    let v = try JSONDecoder().decode(Vessel.self, from: Data(json.utf8))
    XCTAssertEqual(v.shape, .straight)
    XCTAssertEqual(v.height, 100)
    XCTAssertEqual(v.diameter, 70)
    var w = Vessel(kind: .bowl, shape: .barrel)
    w = w.clamped(to: .standard)
    XCTAssertEqual(w.shape, .round)
  }

  func testSmallPrinterLimits() {
    let bed = PrinterBed(x: 120, y: 120, z: 100)
    let v = Vessel(kind: .container, diameter: 300, height: 300).clamped(to: bed)
    XCTAssertLessThanOrEqual(v.height, 100)
    XCTAssertTrue(v.fits(bed, diameter: v.diameter, height: v.height))
    XCTAssertFalse(v.fits(bed, diameter: v.diameter + 2, height: v.height))
  }

  func testDefaultsPrintWithoutSupports() {
    for s in VesselShape.allCases {
      for f in [Finish.lowPoly, .smooth, .fluted] {
        let m = Vessel(kind: s.kind, shape: s, lid: true, stackable: true, finish: f).build().plate
        XCTAssertLessThanOrEqual(Int(m.overhang.rounded()), 46, "\(s) \(f)")
      }
    }
  }
}

final class BoxTests: XCTestCase {
  static var designs: [BoxDesign] {
    var out: [BoxDesign] = []
    var n = 0
    for (w, d) in [(30, 30), (120, 80), (300, 60)] {
      for h in [15, 60, 200] {
        for corner in [1, 8, 30] {
          for wall in [1.2, 3.0] {
            out.append(BoxDesign(width: w, depth: d, height: h, corner: corner, wall: wall, lid: n % 2 == 0,
                                 stackable: n % 3 != 0).clamped(to: VesselTests.bigBed))
            n += 1
          }
        }
      }
    }
    return out
  }

  func testEveryPartIsClosed() {
    for b in Self.designs {
      let m = b.build()
      for (name, part) in [("body", m.body), ("lid", m.lid)] {
        guard let part else { continue }
        let p = meshProblems(part)
        XCTAssertEqual(p.open, 0, "\(b.fileBase) \(name)")
        XCTAssertEqual(p.broken, 0, "\(b.fileBase) \(name)")
        XCTAssertGreaterThan(part.volume, 0, "\(b.fileBase) \(name)")
      }
      XCTAssertLessThanOrEqual(m.body.overhang, 46, b.fileBase)
    }
  }

  func testSizeAndFit() {
    let b = BoxDesign(width: 120, depth: 80, height: 60, lid: true, stackable: true)
    let m = b.build()
    XCTAssertEqual(m.body.width, 120, accuracy: 1e-9)
    XCTAssertEqual(m.body.depth, 80, accuracy: 1e-9)
    XCTAssertEqual(m.body.height, 60, accuracy: 1e-9)
    // Foot: inset by the wall and the play on every side.
    let foot = m.body.triangles.filter { $0.z < 1e-9 }
    XCTAssertEqual(foot.map(\.x).max()!, 60 - b.steppedWall - VesselSpec.stackPlay, accuracy: 1e-9)
    XCTAssertEqual(foot.map(\.y).max()!, 40 - b.steppedWall - VesselSpec.stackPlay, accuracy: 1e-9)
    // Lid: reaches 1 mm past the walls; its plug is inset by the wall and the lid play.
    let lid = m.lid!
    XCTAssertEqual(lid.width, 122, accuracy: 1e-9)
    let plug = lid.triangles.filter { $0.z > VesselSpec.lidThickness + 0.1 }
    XCTAssertEqual(plug.map(\.x).max()!, 60 - b.steppedWall - VesselSpec.lidPlay, accuracy: 1e-9)
  }

  func testCapacity() {
    let b = BoxDesign(width: 120, depth: 80, height: 60, corner: 8, wall: 1.6)
    let ri = 8 - 1.6
    let want = ((120 - 3.2) * (80 - 3.2) - (4 - Double.pi) * ri * ri) * (60 - VesselSpec.floor) / 1000
    XCTAssertEqual(b.build().capacity, want, accuracy: 1e-6)
  }

  func testNamesAndClamping() {
    XCTAssertEqual(BoxDesign().fileBase, "box_120x80x60_r8_w1.6")
    XCTAssertEqual(BoxDesign(lid: true, stackable: true).fileBase, "box_120x80x60_r8_w1.6_lid_stack")
    let small = BoxDesign(width: 500, depth: 500, height: 500).clamped(to: PrinterBed(x: 180, y: 150, z: 120))
    XCTAssertEqual([small.width, small.depth, small.height], [180, 150, 120])
  }
}

final class ContainerReportTests: XCTestCase {
  func testDetailsReadPlainly() {
    let v = Vessel(kind: .container, shape: .straight, diameter: 90, height: 100, lid: true, stackable: true)
    let r = ContainerReport(vessel: v, bed: .standard)
    let lines = Dictionary(uniqueKeysWithValues: r.lines(costText: nil).map { ($0.id, $0) })
    XCTAssertEqual(lines["foot"]?.value, "90 × 90 mm")
    XCTAssertEqual(lines["height"]?.value, "100 mm")
    XCTAssertEqual(lines["stack"]?.value, "foot fits the rim below")
    XCTAssertEqual(lines["bed"]?.value, "fits")
    XCTAssertNotNil(lines["lid"])
    XCTAssertEqual(lines["cost"]?.value, "enter a price")
    // A 90 mm straight container 100 mm high holds a little over half a litre.
    XCTAssertGreaterThan(r.capacity, 450)
    XCTAssertLessThan(r.capacity, 600)
    XCTAssertTrue(r.capacityText.hasSuffix(" ml"), r.capacityText)
    XCTAssertEqual(r.plate.height, r.body.height, accuracy: 1e-9)
    XCTAssertGreaterThan(r.plate.width, r.body.width + r.lid!.width)

    let bowl = ContainerReport(vessel: Vessel(kind: .bowl, shape: .round), bed: .standard)
    XCTAssertEqual(bowl.stacking, .nests)
    XCTAssertNil(bowl.lid)
    XCTAssertNil(bowl.lines(costText: nil).first { $0.id == "lid" })

    let big = ContainerReport(box: BoxDesign(width: 200, depth: 200, height: 100, lid: true), bed: .standard)
    XCTAssertTrue(big.bodyFits)
    XCTAssertFalse(big.plateFits)
    XCTAssertEqual(big.lines(costText: nil).first { $0.id == "bed" }?.value, "fits, lid on its own")
    XCTAssertTrue(big.capacityText.hasSuffix(" l"), big.capacityText)
    XCTAssertEqual(big.opening, "197 × 197 mm")
  }

  /// The parts sit in the middle of the plate.
  func testPlateIsCentred() {
    for r in [ContainerReport(vessel: Vessel(kind: .container, lid: true), bed: .standard),
              ContainerReport(box: BoxDesign(lid: true), bed: .standard)] {
      let xs = r.plate.triangles.map(\.x), ys = r.plate.triangles.map(\.y)
      XCTAssertEqual(xs.min()! + xs.max()!, 0, accuracy: 1e-6)
      XCTAssertEqual(ys.min()! + ys.max()!, 0, accuracy: 1e-6)
    }
  }
}
