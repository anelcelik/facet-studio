import Foundation
import XCTest
@testable import FacetCore

final class MeshTests: XCTestCase {
  /// Every combination the app can make, at the slider ends and a middle value.
  static var allDesigns: [LampShade] {
    var out: [LampShade] = []
    for shape in ShadeShape.allCases {
      for size in [100, 170, 215, 345] {
        for poly in 1...6 {
          for wall in [1.2, 2.0, 3.0] {
            for socket in SocketKind.allCases {
              // Custom: the widest hole allowed (the user asks for 60, the plate limit decides).
              out.append(LampShade(shape: shape, diameter: size, poly: poly, wall: wall, socket: socket,
                                customHole: 60).clamped(to: PrinterBed(x: 350, y: 350, z: 350)))
            }
          }
        }
      }
    }
    return out
  }

  /// Every shape with the twist, height and pattern options at their ends.
  static var styledDesigns: [LampShade] {
    var out: [LampShade] = []
    for shape in ShadeShape.allCases {
      for poly in [1, 3, 6] {
        for twist in [0, 45, 90] {
          for stretch in [70, 150] {
            for pattern in FacetPattern.allCases {
              out.append(LampShade(shape: shape, diameter: 170, poly: poly, twist: twist, stretch: stretch,
                                   pattern: pattern).clamped(to: PrinterBed(x: 350, y: 350, z: 350)))
            }
          }
        }
      }
    }
    return out
  }

  /// Ribs, waves and crystal at their ends, alone and together, on every shape, plus the
  /// M10 hole.
  static var surfaceDesigns: [LampShade] {
    var out: [LampShade] = []
    for shape in ShadeShape.allCases {
      for poly in [1, 2, 6] {
        for (ribs, waves, crystal) in [(20, 0, 0), (0, 15, 0), (0, 0, 100), (20, 15, 100), (10, 7, 50)] {
          for pattern in FacetPattern.allCases {
            for twist in [0, 90] {
              out.append(LampShade(shape: shape, diameter: 120, poly: poly, socket: poly == 2 ? .m10 : .e27, twist: twist,
                                   pattern: pattern, ribs: ribs, waves: waves, crystal: crystal, seed: poly * 7 + ribs)
                .clamped(to: PrinterBed(x: 350, y: 350, z: 350)))
            }
          }
        }
      }
    }
    return out
  }

  /// The smooth finishes on every shape with their settings at the ends, at small, middle and
  /// big sizes, every socket and wall.
  static var finishDesigns: [LampShade] {
    var out: [LampShade] = []
    var n = 0
    for shape in ShadeShape.allCases {
      var looks: [LampShade] = [LampShade(finish: .smooth)]
      for g in [8, 40] { for d in [1, 8] {
        looks.append(LampShade(finish: .fluted, grooves: g, depth: d))
        looks.append(LampShade(finish: .knurled, grooves: g, depth: d))
        for sp in [15, 180] { looks.append(LampShade(finish: .spiral, grooves: g, depth: d, spin: sp)) }
      } }
      for k in [2, 10] { for d in [1, 8] { looks.append(LampShade(finish: .ripple, depth: d, ripples: k)) } }
      for var l in looks {
        l.shape = shape
        l.diameter = [80, 170, 300][n % 3]
        l.wall = [1.2, 2.0, 3.0][(n / 3) % 3]
        l.socket = SocketKind.allCases[n % SocketKind.allCases.count]
        l.customHole = 60
        l.stretch = [70, 100, 150][(n / 2) % 3]
        out.append(l.clamped(to: PrinterBed(x: 350, y: 350, z: 350)))
        n += 1
      }
    }
    return out
  }

  /// Closed and consistently oriented: every directed edge has exactly one partner going the
  /// other way. That is what a slicer needs to see a solid.
  func testEveryShadeIsWatertight() {
    struct K: Hashable { let x: Int64, y: Int64, z: Int64 }
    func k(_ v: Vec3) -> K { K(x: Int64((v.x * 1e6).rounded()), y: Int64((v.y * 1e6).rounded()), z: Int64((v.z * 1e6).rounded())) }
    struct E: Hashable { let a: K, b: K }
    for d in Self.allDesigns + Self.styledDesigns + Self.surfaceDesigns + Self.finishDesigns {
      let m = d.build()
      var edges: [E: Int] = [:]
      var t = 0
      while t < m.triangles.count {
        let v = [m.triangles[t], m.triangles[t + 1], m.triangles[t + 2]].map(k)
        t += 3
        for e in 0..<3 { edges[E(a: v[e], b: v[(e + 1) % 3]), default: 0] += 1 }
      }
      var bad = 0
      for (e, n) in edges where n != 1 || edges[E(a: e.b, b: e.a)] != 1 { bad += 1 }
      XCTAssertEqual(bad, 0, "\(d.fileBase): \(bad) open or doubled edges")
      XCTAssertGreaterThan(m.volume, 0, d.fileBase)
    }
  }

  func testNoFlatOrBrokenTriangles() {
    for d in Self.allDesigns + Self.styledDesigns + Self.surfaceDesigns + Self.finishDesigns {
      let m = d.build()
      var t = 0
      while t < m.triangles.count {
        let a = m.triangles[t], b = m.triangles[t + 1], c = m.triangles[t + 2]
        t += 3
        let n = cross(b - a, c - a)
        XCTAssertGreaterThan((n.x * n.x + n.y * n.y + n.z * n.z).squareRoot(), 1e-6, d.fileBase)
        for v in [a, b, c] { XCTAssertTrue(v.x.isFinite && v.y.isFinite && v.z.isFinite) }
      }
    }
  }

  func testSTLLayout() throws {
    let m = LampShade.standard.build()
    let stl = m.stlData()
    XCTAssertEqual(stl.count, 84 + 50 * m.triangleCount)
    XCTAssertEqual(String(decoding: stl.prefix(23), as: UTF8.self), "Facet Studio lamp shade")
    let count = stl[80..<84].enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * $1.offset) }
    XCTAssertEqual(Int(count), m.triangleCount)
    // First triangle's first corner (bytes 96...107) is the model's first vertex as Float32.
    func f(_ o: Int) -> Float {
      Float(bitPattern: stl[o..<(o + 4)].enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * $1.offset) })
    }
    XCTAssertEqual(f(96), Float(m.triangles[0].x))
    XCTAssertEqual(f(100), Float(m.triangles[0].y))
    XCTAssertEqual(f(104), Float(m.triangles[0].z))
    // Normal is a unit vector.
    let n = (f(84), f(88), f(92))
    XCTAssertEqual(n.0 * n.0 + n.1 * n.1 + n.2 * n.2, 1, accuracy: 1e-5)
  }

  func testFlatShadedBuffers() {
    let m = LampShade.standard.build()
    let f = m.flatShaded()
    XCTAssertEqual(f.positions.count, m.triangles.count * 3)
    XCTAssertEqual(f.normals.count, f.positions.count)
  }

  func testFeatureEdgesSkipTheRoundHoleAndFlatPlate() {
    let m = LampShade.standard.build()
    let e = m.featureEdges()
    XCTAssertEqual(e.count % 2, 0)
    XCTAssertGreaterThan(e.count, 0)
    // The plate's top and bottom are flat and the 96-sided hole bends only 3.75° per segment,
    // so no line may run up the hole wall (both ends on the hole radius, at different heights).
    // The two rim circles are real edges and stay.
    let h = LampShade.standard.socketSpec.hole / 2
    for i in stride(from: 0, to: e.count, by: 2) {
      let a = e[i], b = e[i + 1]
      let ra = (a.x * a.x + a.y * a.y).squareRoot(), rb = (b.x * b.x + b.y * b.y).squareRoot()
      XCTAssertFalse(abs(ra - h) < 1e-6 && abs(rb - h) < 1e-6 && abs(a.z - b.z) > 1e-6, "line up the socket hole")
    }
    // Fewer lines than triangle edges: the stitched plate has many coplanar neighbours.
    XCTAssertLessThan(e.count / 2, m.triangleCount * 3 / 2)
  }

  /// The standard sockets fit every shade the sliders can make, with the 3 mm plate ring.
  func testStandardHolesFitEveryShade() {
    for d in Self.allDesigns where d.socket != .custom {
      let limit = maxHole(shape: d.shape, diameter: Double(d.diameter), poly: d.poly, wall: d.steppedWall)
      XCTAssertLessThanOrEqual(d.socketSpec.hole, limit, d.fileBase)
    }
  }

  func testCustomHoleStopsAtThePlate() {
    let d = LampShade(shape: .globe, diameter: 100, poly: 1, wall: 3.0, socket: .custom, customHole: 60)
    XCTAssertLessThan(d.steppedCustomHole, 60)
    XCTAssertEqual(d.steppedCustomHole, d.maxCustomHole)
    let big = LampShade(shape: .globe, diameter: 300, poly: 6, wall: 1.2, socket: .custom, customHole: 60)
    XCTAssertEqual(big.steppedCustomHole, 60)
  }

  func testCustomSocketHole() {
    var d = LampShade.standard
    d.socket = .custom
    d.customHole = 33.3
    XCTAssertEqual(d.steppedCustomHole, 33.5)
    XCTAssertEqual(d.socketSpec.hole, 33.5)
    XCTAssertEqual(d.socketSpec.top, SocketKind.e14Spec.top)  // under 35 mm: E14 body
    XCTAssertEqual(d.fileBase, "lampshade-globe_H33.5_D170_poly3_w1.8")
    d.customHole = 40
    XCTAssertEqual(d.socketSpec.top, SocketKind.e27Spec.top)
    XCTAssertEqual(d.fileBase, "lampshade-globe_H40_D170_poly3_w1.8")
  }
}
