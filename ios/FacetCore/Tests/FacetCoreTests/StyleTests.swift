import Foundation
import XCTest
@testable import FacetCore

/// The options the app adds to the web page: more shapes, twist, height, pattern, the bulb
/// warning and the ⓘ notes.
final class StyleTests: XCTestCase {
  func testPlainStyleKeepsTheWebPageName() {
    XCTAssertEqual(LampShade.standard.fileBase, "lampshade-globe_E27_D170_poly3_w1.8")
    XCTAssertEqual(LampShade.standard.style, .plain)
    let d = LampShade(shape: .bell, twist: 30, stretch: 120, pattern: .panels)
    XCTAssertEqual(d.fileBase, "lampshade-bell_E27_D170_poly3_w1.8_h120_twist30_panels")
  }

  func testEveryOptionMakesADifferentFile() {
    let base = LampShade.standard
    var keys: Set<String> = [base.geometryKey]
    for change in [{ (d: inout LampShade) in d.twist = 20 }, { $0.stretch = 130 }, { $0.pattern = .panels }, { $0.shape = .gem }] {
      var d = base
      change(&d)
      XCTAssertTrue(keys.insert(d.geometryKey).inserted, d.geometryKey)
    }
  }

  func testSnapping() {
    let d = LampShade(twist: 47, stretch: 200).clamped(to: .standard)
    XCTAssertEqual(d.twist, 45)
    XCTAssertEqual(d.stretch, 150)
    XCTAssertEqual(LampShade(twist: -10, stretch: 10).clamped(to: .standard).twist, 0)
    XCTAssertEqual(LampShade(twist: -10, stretch: 10).clamped(to: .standard).stretch, 70)
  }

  func testHeightStretchesTheShade() {
    let plain = LampShade(shape: .drum, diameter: 170).build()
    let tall = LampShade(shape: .drum, diameter: 170, stretch: 150).build()
    XCTAssertEqual(tall.height / plain.height, 1.5, accuracy: 0.03)
    XCTAssertEqual(tall.width, plain.width, accuracy: 1e-9)
  }

  func testTwistTurnsTheTopNotThePlate() {
    let plain = LampShade(shape: .cone, poly: 1).build()
    let twisted = LampShade(shape: .cone, poly: 1, twist: 60).build()
    XCTAssertEqual(twisted.triangleCount, plain.triangleCount)
    XCTAssertEqual(twisted.height, plain.height, accuracy: 1e-9)
    XCTAssertEqual(twisted.topOpening, plain.topOpening, accuracy: 1e-9)
    // The bed face (z = 0) is the same, the top ring is turned.
    let bed = { (m: ShadeModel) in Set(m.triangles.filter { $0.z == 0 }.map { "\(Int($0.x * 1000)),\(Int($0.y * 1000))" }) }
    XCTAssertEqual(bed(twisted), bed(plain))
    XCTAssertNotEqual(twisted.triangles, plain.triangles)
  }

  func testExtentsMatchStyledModels() {
    for d in MeshTests.styledDesigns {
      let m = d.build()
      let e = shadeExtents(shape: d.shape, diameter: Double(d.diameter), poly: d.poly, wall: d.steppedWall, style: d.style)
      XCTAssertEqual(e.width, m.width, accuracy: 1e-9, d.fileBase)
      XCTAssertEqual(e.depth, m.depth, accuracy: 1e-9, d.fileBase)
      XCTAssertEqual(e.height, m.height, accuracy: 1e-9, d.fileBase)
    }
  }

  /// The added shapes print without supports as they come (plain style, any poly).
  func testNewShapesPrintWithoutSupports() {
    for shape in [ShadeShape.bell, .cone, .drum, .gem, .hourglass] {
      for poly in 1...6 {
        let r = LampShadeReport(design: LampShade(shape: shape, poly: poly), bed: .standard)
        XCTAssertEqual(r.overhangLine.tone, .ok, "\(shape) poly \(poly): \(r.overhangLine.text)")
        XCTAssertNil(r.bulbProblem, "\(shape) poly \(poly): A60 should fit at 170 mm")
      }
    }
  }

  func testOldSavedDesignHasNoStyle() throws {
    let json = #"{"shape":"egg","diameter":150,"poly":2,"wall":1.6,"socket":"e14","customHole":41,"bulb":"g45","color":"red"}"#
    let d = try JSONDecoder().decode(LampShade.self, from: Data(json.utf8))
    XCTAssertEqual(d.twist, 0)
    XCTAssertEqual(d.stretch, 100)
    XCTAssertEqual(d.pattern, .diamonds)
    let back = try JSONDecoder().decode(LampShade.self, from: JSONEncoder().encode(LampShade(twist: 35, stretch: 80, pattern: .panels)))
    XCTAssertEqual(back.twist, 35)
    XCTAssertEqual(back.pattern, .panels)
  }

  func testBulbTooBigIsExplainedAndFixable() {
    let small = LampShade(shape: .globe, diameter: 100, poly: 3, bulb: .g95)
    let r = LampShadeReport(design: small, bed: .standard)
    XCTAssertNotNil(r.bulbProblem)
    XCTAssertTrue(r.bulbWarning!.hasPrefix("The G95 globe bulb is too big for this shade"), r.bulbWarning!)
    let fix = small.diameterForBulb(bed: .standard)
    XCTAssertNotNil(fix)
    var fixed = small
    fixed.diameter = fix!
    XCTAssertNil(LampShadeReport(design: fixed, bed: .standard).bulbProblem)
    fixed.diameter = fix! - 1
    XCTAssertNotNil(LampShadeReport(design: fixed, bed: .standard).bulbProblem)
    // A fitting bulb: no warning.
    XCTAssertNil(LampShadeReport(design: .standard, bed: .standard).bulbWarning)
  }

  /// A G125 is 167 mm tall: a globe for it is ~230 mm wide, more than a 220 mm plate takes.
  func testNoSizeFitsTheBulbOnASmallPrinter() {
    XCTAssertNil(LampShade(shape: .globe, bulb: .g125).diameterForBulb(bed: .standard))
    XCTAssertNotNil(LampShade(shape: .globe, bulb: .g125).diameterForBulb(bed: PrinterBed(x: 300, y: 300, z: 300)))
  }

  func testTimeAndFilamentHaveNotes() {
    let lines = LampShadeReport(design: .standard, bed: .standard).lines(costText: nil)
    XCTAssertTrue(lines.first { $0.id == "time" }!.note!.contains("printer to printer"))
    XCTAssertNotNil(lines.first { $0.id == "fil" }!.note)
    XCTAssertNil(lines.first { $0.id == "foot" }!.note)
  }
}

/// Ribs, waves, crystal and the M10 pendant hole.
final class SurfaceTests: XCTestCase {
  func testOffMeansThePlainShade() {
    let plain = LampShade.standard.build()
    let off = LampShade(ribs: 0, waves: 0, crystal: 0, seed: 99).build()
    XCTAssertEqual(off.triangles, plain.triangles)
    XCTAssertEqual(LampShade(crystal: 0, seed: 99).geometryKey, LampShade.standard.geometryKey)
  }

  func testRibsAddACornerPerFacetAndStayInsideTheSize() {
    let plain = LampShade(poly: 3).build()
    let ribbed = LampShade(poly: 3, ribs: 20).build()
    XCTAssertGreaterThan(ribbed.triangleCount, plain.triangleCount)
    XCTAssertEqual(ribbed.width, plain.width, accuracy: 1e-9)  // the rib tips are the old corners
    XCTAssertLessThan(ribbed.volume, plain.volume)
    XCTAssertLessThan(ribbed.innerProfile[2].r, plain.innerProfile[2].r)
    XCTAssertEqual(ribbed.innerProfile[0].r, plain.innerProfile[0].r, accuracy: 1e-9)  // plate ring untouched
  }

  func testWavesFoldEveryOtherRow() {
    let plain = LampShade(shape: .drum, poly: 4).build()
    let waved = LampShade(shape: .drum, poly: 4, waves: 15).build()
    XCTAssertEqual(waved.triangleCount, plain.triangleCount)
    XCTAssertLessThan(waved.innerProfile[1].r, plain.innerProfile[1].r - 10)
    XCTAssertEqual(waved.innerProfile[2].r, plain.innerProfile[2].r, accuracy: 3)
  }

  /// The inner shell must still go up ring by ring and stay off the axis, or the wall folds
  /// through itself.
  func testInnerWallStaysOrdered() {
    for d in MeshTests.surfaceDesigns {
      let m = d.build()
      for k in 1..<m.innerProfile.count {
        XCTAssertGreaterThan(m.innerProfile[k].z, m.innerProfile[k - 1].z, d.fileBase)
      }
      XCTAssertGreaterThan(m.innerProfile.map(\.r).min()!, 5, d.fileBase)
    }
  }

  func testCrystalRepeatsForTheSameNumber() {
    let a = LampShade(crystal: 60, seed: 5).build()
    XCTAssertEqual(a.triangles, LampShade(crystal: 60, seed: 5).build().triangles)
    XCTAssertNotEqual(a.triangles, LampShade(crystal: 60, seed: 6).build().triangles)
    XCTAssertNotEqual(LampShade(crystal: 60, seed: 5).geometryKey, LampShade(crystal: 60, seed: 6).geometryKey)
    // Corners only move in, so it never gets wider than its size.
    XCTAssertLessThanOrEqual(a.width, LampShade.standard.build().width + 1e-9)
  }

  func testSurfaceExtentsMatchTheModel() {
    for d in MeshTests.surfaceDesigns {
      let m = d.build()
      let e = shadeExtents(shape: d.shape, diameter: Double(d.diameter), poly: d.poly, wall: d.steppedWall, style: d.style)
      XCTAssertEqual(e.width, m.width, accuracy: 1e-9, d.fileBase)
      XCTAssertEqual(e.height, m.height, accuracy: 1e-9, d.fileBase)
    }
  }

  func testNames() {
    XCTAssertEqual(LampShade(ribs: 10, waves: 5, crystal: 40, seed: 7).fileBase,
                   "lampshade-globe_E27_D170_poly3_w1.8_ribs10_waves5_crystal40-7")
    XCTAssertEqual(LampShade(socket: .m10).fileBase, "lampshade-globe_M10_D170_poly3_w1.8")
  }

  func testM10HoleHangsTheSocketInside() {
    let d = LampShade(socket: .m10)
    XCTAssertEqual(d.socketSpec.hole, 10.5)
    XCTAssertEqual(d.placedBulb.top, BulbKind.a60.spec.top + 48)
    let r = LampShadeReport(design: d, bed: .standard)
    XCTAssertEqual(r.lines(costText: nil).first { $0.id == "hole" }?.value, "Ø 10.5 mm (M10)")
    XCTAssertEqual(LampShade(diameter: 60, socket: .m10).clamped(to: .standard).diameter, 60)
  }

  func testOldSavedDesignHasNoSurface() throws {
    let json = #"{"shape":"globe","diameter":170,"poly":3,"wall":1.8,"socket":"e27","customHole":41,"bulb":"a60","color":"natural","twist":20}"#
    let d = try JSONDecoder().decode(LampShade.self, from: Data(json.utf8))
    XCTAssertEqual(d.ribs, 0)
    XCTAssertEqual(d.waves, 0)
    XCTAssertEqual(d.crystal, 0)
    XCTAssertEqual(d.twist, 20)
  }
}
