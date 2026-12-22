import Foundation
import XCTest
@testable import FacetCore

final class FinishTests: XCTestCase {
  func testLowPolyIsTheWebPageShade() {
    XCTAssertEqual(LampShade.standard.style, ShadeStyle(twist: 0, stretch: 1, pattern: .diamonds))
    XCTAssertEqual(LampShade.standard.fileBase, "lampshade-globe_E27_D170_poly3_w1.8")
    XCTAssertFalse(LampShade.standard.build().smooth)
  }

  /// Low-poly settings don't change a smooth file, and settings a finish doesn't use don't
  /// either: same file, same name, so the free download isn't used up by a hidden slider.
  func testUnusedSettingsDontChangeTheFile() {
    let base = LampShade(finish: .fluted)
    var other = base
    other.poly = 6; other.twist = 40; other.pattern = .panels; other.ribs = 10; other.waves = 5
    other.crystal = 50; other.seed = 9; other.ripples = 9; other.spin = 30
    XCTAssertEqual(other.style, base.style)
    XCTAssertEqual(other.fileBase, base.fileBase)
    XCTAssertEqual(other.build().triangles, base.build().triangles)
    var smooth = LampShade(finish: .smooth)
    let key = smooth.fileBase
    smooth.grooves = 33; smooth.depth = 7
    XCTAssertEqual(smooth.fileBase, key)
  }

  func testNames() {
    XCTAssertEqual(LampShade(finish: .smooth).fileBase, "lampshade-globe_E27_D170_smooth_w1.8")
    XCTAssertEqual(LampShade(finish: .fluted, grooves: 24, depth: 3).fileBase, "lampshade-globe_E27_D170_fluted24-d3_w1.8")
    XCTAssertEqual(LampShade(stretch: 120, finish: .spiral, grooves: 16, depth: 4, spin: 90).fileBase,
                   "lampshade-globe_E27_D170_spiral16-d4-90_w1.8_h120")
    XCTAssertEqual(LampShade(finish: .ripple, depth: 5, ripples: 6).fileBase, "lampshade-globe_E27_D170_ripple6-d5_w1.8")
    XCTAssertEqual(LampShade(finish: .knurled, grooves: 20, depth: 2).fileBase, "lampshade-globe_E27_D170_knurled20-d2_w1.8")
    // Every finish and setting is its own file.
    var keys = Set<String>()
    for f in Finish.allCases { keys.insert(LampShade(finish: f).fileBase) }
    XCTAssertEqual(keys.count, Finish.allCases.count)
  }

  func testSnapping() {
    let d = LampShade(finish: .spiral, grooves: 99, depth: 0, ripples: 1, spin: 100)
    XCTAssertEqual(d.steppedGrooves, 40)
    XCTAssertEqual(d.steppedDepth, 1)
    XCTAssertEqual(d.steppedRipples, 2)
    XCTAssertEqual(d.steppedSpin, 105)
    let c = d.clamped(to: .standard)
    XCTAssertEqual([c.grooves, c.depth, c.ripples, c.spin], [40, 1, 2, 105])
  }

  /// The pattern only presses in, so the size stays the real widest point.
  func testPatternsStayInsideTheSize() {
    let plain = LampShade(finish: .smooth).build()
    for f in Finish.allCases where f != .lowPoly {
      let m = LampShade(finish: f, depth: 8).build()
      XCTAssertLessThanOrEqual(m.width, plain.width + 1e-6, "\(f)")
      XCTAssertLessThanOrEqual(m.width, 170 + 1e-6, "\(f)")
      XCTAssertTrue(m.smooth)
    }
  }

  /// Grooves go in by the depth: the widest ring's corners run from r down to r·(1 − depth).
  func testGroovesAreAsDeepAsSet() {
    for depth in [2, 8] {
      let d = LampShade(finish: .fluted, grooves: 20, depth: depth)
      let (S, N) = d.style.grid(poly: d.poly)
      let (prof, inner) = outlines(shape: d.shape, diameter: 170, rows: N, wall: d.steppedWall, style: d.style)
      let i = prof.indices.max { prof[$0].r < prof[$1].r }!
      let ring = shellRings(prof: prof, inner: inner, sides: S, wall: d.steppedWall, style: d.style, R: 85).outer[i]
      let radii = ring.map { ($0.x * $0.x + $0.y * $0.y).squareRoot() }
      XCTAssertEqual(radii.max()!, prof[i].r, accuracy: 1e-9)
      XCTAssertEqual(1 - radii.min()! / radii.max()!, Double(depth) / 100, accuracy: 1e-6, "depth \(depth)")
    }
  }

  func testInnerWallStaysOrdered() {
    for d in MeshTests.finishDesigns {
      let m = d.build()
      for k in 1..<m.innerProfile.count {
        XCTAssertGreaterThan(m.innerProfile[k].z, m.innerProfile[k - 1].z, d.fileBase)
      }
      XCTAssertGreaterThan(m.innerProfile.map(\.r).min()!, 4, d.fileBase)
    }
  }

  func testExtentsMatchTheModel() {
    for d in MeshTests.finishDesigns {
      let m = d.build()
      let e = shadeExtents(shape: d.shape, diameter: Double(d.diameter), poly: d.poly, wall: d.steppedWall, style: d.style)
      XCTAssertEqual(e.width, m.width, accuracy: 1e-9, d.fileBase)
      XCTAssertEqual(e.height, m.height, accuracy: 1e-9, d.fileBase)
    }
  }

  /// The socket hole leaves the plate ring even where the grooves run down to the plate.
  func testHolesLeaveThePlateRing() {
    for d in MeshTests.finishDesigns {
      let limit = maxHole(shape: d.shape, diameter: Double(d.diameter), poly: d.poly, wall: d.steppedWall, style: d.style)
      XCTAssertLessThanOrEqual(d.socketSpec.hole, limit, d.fileBase)
    }
  }

  /// The default settings of every finish print like the plain smooth shade: no extra overhang
  /// on any shape (1° of mesh noise).
  func testDefaultsAddNoOverhang() {
    for shape in ShadeShape.allCases {
      let base = LampShade(shape: shape, finish: .smooth).build().overhang
      for f in [Finish.fluted, .ripple] {
        let o = LampShade(shape: shape, finish: f).build().overhang
        XCTAssertLessThanOrEqual(o, max(base, 46) + 1, "\(shape) \(f)")
      }
      // Spiral and knurl lean a little: at most 8° more than plain, and under 58°.
      for f in [Finish.spiral, .knurled] {
        let o = LampShade(shape: shape, finish: f).build().overhang
        XCTAssertLessThanOrEqual(o, max(base, 46) + 8, "\(shape) \(f)")
        XCTAssertLessThan(o, 58, "\(shape) \(f)")
      }
    }
  }

  func testOverhangWarningMatchesTheNumber() {
    for d in MeshTests.finishDesigns.prefix(40) {
      let r = LampShadeReport(design: d, bed: .standard)
      let n = Int(r.overhangLine.text.prefix { $0.isNumber })!
      XCTAssertEqual(r.overhangLine.tone == .warn, n > 46, r.overhangLine.text)
    }
  }

  func testSmoothShadingKeepsCrispRims() {
    let m = LampShade(finish: .fluted).build()
    let s = m.smoothShaded()
    XCTAssertEqual(s.positions.count, m.triangles.count * 3)
    XCTAssertEqual(s.normals.count, s.positions.count)
    // Plate underside stays flat: its normals point down (the outer edge leans up to ~11°).
    for i in stride(from: 0, to: s.positions.count, by: 9) where s.positions[i + 2] == 0 && s.positions[i + 5] == 0 && s.positions[i + 8] == 0 {
      for k in 0..<3 { XCTAssertEqual(s.normals[i + k * 3 + 2], -1, accuracy: 0.02) }
    }
  }

  func testOldSavedDesignIsLowPoly() throws {
    let json = #"{"shape":"globe","diameter":170,"poly":3,"wall":1.8,"socket":"e27","customHole":41,"bulb":"a60","color":"natural","ribs":10}"#
    let d = try JSONDecoder().decode(LampShade.self, from: Data(json.utf8))
    XCTAssertEqual(d.finish, .lowPoly)
    XCTAssertEqual(d.ribs, 10)
    XCTAssertEqual(d.grooves, 20)
  }

  func testBuildsAreQuickEnough() {
    // Biggest grid: 240 × 72. Debug build on Linux; the phone runs an optimised build.
    let t0 = Date()
    _ = LampShade(shape: .gem, diameter: 300, finish: .spiral, grooves: 40, depth: 8, spin: 180).build()
    XCTAssertLessThan(Date().timeIntervalSince(t0), 1.5)
  }
}
