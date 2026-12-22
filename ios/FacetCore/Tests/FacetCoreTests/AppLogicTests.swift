import Foundation
import XCTest
@testable import FacetCore

final class AllowanceTests: XCTestCase {
  let t0 = Date(timeIntervalSince1970: 1_800_000_000)
  let day: TimeInterval = 24 * 60 * 60

  func testFirstDownloadIsFree() {
    let a = FreeAllowance()
    XCTAssertEqual(a.status(design: "A", now: t0), .available)
    XCTAssertTrue(a.canDownloadFree(design: "A", now: t0))
    XCTAssertNil(a.nextFree(now: t0))
  }

  func testOnePerWeek() {
    var a = FreeAllowance()
    a.record(design: "A", now: t0)
    let next = t0.addingTimeInterval(7 * day)
    XCTAssertEqual(a.status(design: "B", now: t0.addingTimeInterval(3 * day)), .used(nextFree: next))
    XCTAssertFalse(a.canDownloadFree(design: "B", now: t0.addingTimeInterval(7 * day - 1)))
    XCTAssertTrue(a.canDownloadFree(design: "B", now: next))
    XCTAssertEqual(a.status(design: "B", now: next), .available)
  }

  func testSameDesignAgainIsFreeAndKeepsTheWeek() {
    var a = FreeAllowance()
    a.record(design: "A", now: t0)
    let later = t0.addingTimeInterval(2 * day)
    XCTAssertEqual(a.status(design: "A", now: later), .sameDesign(nextFree: t0.addingTimeInterval(7 * day)))
    XCTAssertTrue(a.canDownloadFree(design: "A", now: later))
    a.record(design: "A", now: later)
    XCTAssertEqual(a.lastFreeDownload, t0)  // the week still runs from the first one
  }

  func testNewWeekStartsAtTheNextFreeDownload() {
    var a = FreeAllowance()
    a.record(design: "A", now: t0)
    let t1 = t0.addingTimeInterval(10 * day)
    a.record(design: "B", now: t1)
    XCTAssertEqual(a.lastFreeDownload, t1)
    XCTAssertEqual(a.lastFreeDesign, "B")
    XCTAssertFalse(a.canDownloadFree(design: "A", now: t1.addingTimeInterval(day)))
  }

  func testSurvivesEncoding() throws {
    var a = FreeAllowance()
    a.record(design: "A", now: t0)
    let back = try JSONDecoder().decode(FreeAllowance.self, from: JSONEncoder().encode(a))
    XCTAssertEqual(back, a)
  }

  func testRatingRule() {
    var r = RatingRule()
    XCTAssertFalse(r.downloadFinished(now: t0))                         // 1st
    XCTAssertTrue(r.downloadFinished(now: t0))                          // 2nd: ask
    XCTAssertFalse(r.downloadFinished(now: t0.addingTimeInterval(30 * day)))
    XCTAssertTrue(r.downloadFinished(now: t0.addingTimeInterval(121 * day)))
  }
}

final class ReportTests: XCTestCase {
  func testStandardDesignTexts() {
    let r = LampShadeReport(design: .standard, bed: .standard)
    XCTAssertEqual(r.sizeText, "Ø 170 mm")
    XCTAssertEqual(r.polyText, "8 sides × 5 rows")
    XCTAssertEqual(r.wallText, "1.8 mm (~4 perimeters)")
    XCTAssertTrue(r.fitsBed)
    let lines = r.lines(costText: "$2.10")
    XCTAssertEqual(lines.map(\.id), ["foot", "height", "top", "hole", "bed", "bulb", "over", "fil", "cost", "time"])
    XCTAssertEqual(lines.first { $0.id == "hole" }?.value, "Ø 41 mm (E27)")
    XCTAssertEqual(lines.first { $0.id == "cost" }?.value, "~$2.10")
    XCTAssertEqual(r.lines(costText: nil).first { $0.id == "cost" }?.value, "enter a price")
    XCTAssertTrue(lines.first { $0.id == "time" }!.value.contains(" h "))
  }

  func testHoursMinutes() {
    XCTAssertEqual(PrintEstimate.hoursMinutes(0), "0 h 00 min")
    XCTAssertEqual(PrintEstimate.hoursMinutes(65), "1 h 05 min")
    XCTAssertEqual(PrintEstimate.hoursMinutes(600), "10 h 00 min")
  }

  func testBigBulbInSmallShadeWarns() {
    let d = LampShade(shape: .globe, diameter: 100, poly: 1, bulb: .g125)
    let r = LampShadeReport(design: d, bed: .standard)
    XCTAssertEqual(r.bulbLine.tone, .warn)
  }

  func testTooBigForSmallBed() {
    let bed = PrinterBed(x: 180, y: 180, z: 120)
    let r = LampShadeReport(design: LampShade(shape: .egg, diameter: 175), bed: bed)
    XCTAssertFalse(r.fitsBed)  // 175 mm egg is ~174 mm tall
  }

  func testClampFollowsTheBed() {
    let small = PrinterBed(x: 180, y: 200, z: 180)
    var d = LampShade.standard
    d.diameter = 215
    let c = d.clamped(to: small)
    XCTAssertTrue(LampShadeReport(design: c, bed: small).fitsBed)
    XCTAssertEqual(c.diameter, d.sizeRange(for: small).upperBound)
    d.diameter = 20
    XCTAssertEqual(d.clamped(to: small).diameter, d.smallestForSocket)
    d.wall = 1.93
    XCTAssertEqual(d.clamped(to: small).wall, 2.0)
  }

  /// The quick extents are exactly the built model's.
  func testExtentsMatchTheModel() {
    for shape in ShadeShape.allCases {
      for size in [60, 100, 170, 333] {
        for poly in 1...6 {
          let m = buildShade(shape: shape, diameter: Double(size), poly: poly, wall: 2.2, hole: 20)
          let e = shadeExtents(shape: shape, diameter: Double(size), poly: poly, wall: 2.2)
          XCTAssertEqual(e.width, m.width, accuracy: 1e-9)
          XCTAssertEqual(e.depth, m.depth, accuracy: 1e-9)
          XCTAssertEqual(e.height, m.height, accuracy: 1e-9)
        }
      }
    }
  }

  /// The slider's top end is the biggest shade that fits, one more mm doesn't; its bottom end
  /// is the smallest that takes the socket.
  func testSizeRangeIsTheRealFit() {
    let beds = [PrinterBed.standard, PrinterBed(x: 180, y: 180, z: 180), PrinterBed(x: 300, y: 250, z: 140),
                PrinterBed(x: 120, y: 120, z: 120), PrinterBed(x: 350, y: 350, z: 350)]
    for bed in beds {
      for shape in ShadeShape.allCases {
        for poly in [1, 3, 6] {
          for socket in [SocketKind.e27, .e14] {
            let d = LampShade(shape: shape, poly: poly, socket: socket)
            let r = d.sizeRange(for: bed)
            if d.printerTooSmall(bed) { XCTAssertEqual(r.lowerBound, r.upperBound); continue }
            XCTAssertTrue(d.fits(bed, diameter: r.upperBound))
            if r.upperBound < LampSpec.maxDiameter { XCTAssertFalse(d.fits(bed, diameter: r.upperBound + 1)) }
            XCTAssertLessThanOrEqual(d.socketSpec.hole,
              maxHole(shape: shape, diameter: Double(r.lowerBound), poly: poly, wall: d.steppedWall))
            if r.lowerBound > LampSpec.minDiameter {
              XCTAssertGreaterThan(d.socketSpec.hole,
                maxHole(shape: shape, diameter: Double(r.lowerBound - 1), poly: poly, wall: d.steppedWall))
            }
          }
        }
      }
    }
  }

  func testBiggerPrinterBiggerShade() {
    let d = LampShade(shape: .globe, poly: 3)
    let small = d.sizeRange(for: PrinterBed(x: 180, y: 180, z: 180)).upperBound
    let mid = d.sizeRange(for: .standard).upperBound
    let big = d.sizeRange(for: PrinterBed(x: 350, y: 350, z: 350)).upperBound
    XCTAssertLessThan(small, mid)
    XCTAssertLessThan(mid, big)
  }

  /// On a low printer the tall egg tops out smaller than the flat globe.
  func testHeightLimitsTallShapes() {
    let low = PrinterBed(x: 300, y: 300, z: 150)
    let egg = LampShade(shape: .egg).sizeRange(for: low).upperBound
    let globe = LampShade(shape: .globe).sizeRange(for: low).upperBound
    XCTAssertLessThan(egg, globe)
    XCTAssertLessThanOrEqual(shadeExtents(shape: .egg, diameter: Double(egg), poly: 3, wall: 1.8).height, 150)
  }

  func testTooSmallPrinter() {
    let tiny = PrinterBed(x: 80, y: 80, z: 80)
    let d = LampShade(socket: .e27)
    XCTAssertTrue(d.printerTooSmall(tiny))
    XCTAssertEqual(d.clamped(to: tiny).diameter, d.smallestForSocket)
    XCTAssertFalse(LampShade(socket: .e14).smallestForSocket > LampShade(socket: .e27).smallestForSocket)
  }

  func testOldSavedDesignDecodes() throws {
    let json = #"{"shape":"egg","diameter":150}"#
    let d = try JSONDecoder().decode(LampShade.self, from: Data(json.utf8))
    XCTAssertEqual(d.shape, .egg)
    XCTAssertEqual(d.diameter, 150)
    XCTAssertEqual(d.poly, LampShade.standard.poly)
    XCTAssertEqual(d.color, .natural)
  }

  func testDefaultFilamentPrices() {
    XCTAssertEqual(Filament.defaultPerKg(currency: "CZK"), 500)
    XCTAssertEqual(Filament.defaultPerKg(currency: "usd"), 20)
    XCTAssertEqual(Filament.defaultPerKg(currency: nil), 20)
  }

  func testEdgeColourFollowsFilament() {
    XCTAssertEqual(ShadeColor.black.edgeHex(dark: false), 0xC9CDD2)
    XCTAssertEqual(ShadeColor.natural.edgeHex(dark: false), 0x1E2228)
  }
}

final class StoreSceneTests: XCTestCase {
  /// The screenshots should show designs that work: fits the bed, bulb fits with a green line.
  func testScenesShowGoodDesigns() {
    XCTAssertEqual(Set(StoreScene.all.map(\.name)).count, StoreScene.all.count)
    for s in StoreScene.all {
      let r = LampShadeReport(design: s.design, bed: .standard)
      XCTAssertEqual(s.design, s.design.clamped(to: .standard), s.name)
      XCTAssertTrue(r.fitsBed, s.name)
      XCTAssertEqual(r.bulbLine.tone, .ok, "\(s.name): \(r.bulbLine.text)")
    }
    // Bowl, container and box screens: printable as shown, no supports, closed mesh.
    for s in StoreScene.all where s.kind != .lampShade {
      let r: ContainerReport
      if s.kind == .box {
        let b = try! XCTUnwrap(s.box, s.name)
        XCTAssertEqual(b, b.clamped(to: .standard), s.name)
        r = ContainerReport(box: b, bed: .standard)
      } else {
        let v = try! XCTUnwrap(s.vessel, s.name)
        XCTAssertEqual(v.kind.rawValue, s.kind.rawValue, s.name)
        XCTAssertEqual(v, v.clamped(to: .standard), s.name)
        r = ContainerReport(vessel: v, bed: .standard)
      }
      XCTAssertTrue(r.plateFits, s.name)
      XCTAssertEqual(r.overhangLine.tone, .ok, "\(s.name): \(r.overhangLine.text)")
      XCTAssertEqual(meshProblems(r.plate).open, 0, s.name)
    }
    XCTAssertEqual(Set(StoreScene.all.map(\.kind)), Set(ModelKind.allCases))
    XCTAssertNotNil(StoreScene.named("globe"))
    XCTAssertNil(StoreScene.named("nope"))
    XCTAssertNil(StoreScene.named(nil))
  }
}
