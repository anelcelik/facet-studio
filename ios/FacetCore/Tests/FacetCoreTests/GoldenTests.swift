import Foundation
import XCTest
@testable import FacetCore

/// The Swift geometry against the web page's (reference/geometry.js → tools/golden.mjs).
final class GoldenTests: XCTestCase {
  struct Fit: Decodable { let gap: Double?; let over: Double; let passes: Bool }
  struct Case: Decodable {
    let shape: String, size: Int, level: Int, wall: Double, socket: String
    let S: Int, N: Int, triangles: Int
    let volume: Double, overhang: Double, width: Double, depth: Double, height: Double
    let topOpening: Double, innerProfile: [[Double]]
    let stlBytes: Int, stlHead: String
    let vertices: [Double]?
    let fits: [String: Fit]
  }
  struct File: Decodable { let cases: [Case] }

  static let golden: [Case] = {
    let url = Bundle.module.url(forResource: "golden", withExtension: "json")!
    return try! JSONDecoder().decode(File.self, from: Data(contentsOf: url)).cases
  }()

  func design(_ c: Case) -> LampShade {
    LampShade(shape: ShadeShape(rawValue: c.shape)!, diameter: c.size, poly: c.level, wall: c.wall,
           socket: c.socket == "E27" ? .e27 : .e14)
  }

  func testGoldenFileHasEveryCase() {
    XCTAssertEqual(Self.golden.count, 324)
  }

  func testFiguresMatchTheWebPage() {
    for c in Self.golden {
      let m = design(c).build()
      let name = "\(c.shape) D\(c.size) poly\(c.level) w\(c.wall) \(c.socket)"
      XCTAssertEqual(m.sides, c.S, name)
      XCTAssertEqual(m.rows, c.N, name)
      XCTAssertEqual(m.triangleCount, c.triangles, name)
      XCTAssertEqual(m.volume, c.volume, accuracy: 1e-6 * max(1, abs(c.volume)), name)
      XCTAssertEqual(m.overhang, c.overhang, accuracy: 1e-9, name)
      XCTAssertEqual(m.width, c.width, accuracy: 1e-9, name)
      XCTAssertEqual(m.depth, c.depth, accuracy: 1e-9, name)
      XCTAssertEqual(m.height, c.height, accuracy: 1e-9, name)
      XCTAssertEqual(m.topOpening, c.topOpening, accuracy: 1e-9, name)
      XCTAssertEqual(m.innerProfile.count, c.innerProfile.count, name)
      for (p, q) in zip(m.innerProfile, c.innerProfile) {
        XCTAssertEqual(p.r, q[0], accuracy: 1e-9, name)
        XCTAssertEqual(p.z, q[1], accuracy: 1e-9, name)
      }
    }
  }

  func testEveryVertexMatchesTheWebPage() {
    let full = Self.golden.filter { $0.vertices != nil }
    XCTAssertEqual(full.count, 7)
    for c in full {
      let m = design(c).build()
      let v = c.vertices!
      XCTAssertEqual(m.triangles.count * 3, v.count)
      for (i, p) in m.triangles.enumerated() {
        XCTAssertEqual(p.x, v[i * 3], accuracy: 2e-6, "\(c.shape) vertex \(i)")
        XCTAssertEqual(p.y, v[i * 3 + 1], accuracy: 2e-6, "\(c.shape) vertex \(i)")
        XCTAssertEqual(p.z, v[i * 3 + 2], accuracy: 2e-6, "\(c.shape) vertex \(i)")
      }
    }
  }

  func testBulbFitMatchesTheWebPage() {
    for c in Self.golden {
      let d = design(c)
      let m = d.build()
      for bulb in BulbKind.allCases {
        var dd = d
        dd.bulb = bulb
        let f = bulbFit(model: m, bulb: dd.placedBulb, socketTop: dd.socketSpec.top)
        let g = c.fits[bulb.code]!
        let name = "\(c.shape) D\(c.size) poly\(c.level) \(c.socket) \(bulb.code)"
        XCTAssertEqual(f.passes, g.passes, name)
        XCTAssertEqual(f.over, g.over, accuracy: 1e-9, name)
        if let gg = g.gap { XCTAssertEqual(f.gap ?? .nan, gg, accuracy: 1e-9, name) } else { XCTAssertNil(f.gap, name) }
      }
    }
  }

  /// Same size and triangle count as the web page's file; with the web page's header text the
  /// first 84 bytes are identical too (the app writes its own name there).
  func testSTLHeaderAndSizeMatchTheWebPage() {
    for c in Self.golden {
      let m = design(c).build()
      let stl = m.stlData()
      XCTAssertEqual(stl.count, c.stlBytes)
      XCTAssertEqual(m.stlData(header: "Facet Bulb lamp shade").prefix(84).base64EncodedString(), c.stlHead)
      XCTAssertEqual(stl.prefix(84).suffix(4), Data(base64Encoded: c.stlHead)!.suffix(4))
    }
  }
}
