import FacetCore
import SceneKit
import SwiftUI
import UIKit

/// The shade at real size in a furnished room: living room, kids' room, hallway or bedroom.
/// Low-poly furniture to match the shades. Lamp off: daylight from the window; lamp on:
/// evening, the room dark and the shade glowing. Drag to look around, pinch to zoom.
struct RoomPreview: UIViewRepresentable {
  let room: RoomKind
  let report: LampShadeReport
  let lampOn: Bool
  let recenter: Int

  func makeCoordinator() -> RoomScene { RoomScene() }
  func makeUIView(context: Context) -> SCNView { context.coordinator.view }
  func updateUIView(_ view: SCNView, context: Context) {
    context.coordinator.show(room: room, report: report, lampOn: lampOn, recenter: recenter)
  }
}

/// Where a lamp goes in a room (scene coordinates: millimetres, Y up, floor at y = 0).
struct LampSpot {
  enum Kind { case pendant, table }
  let kind: Kind
  /// Pendant: where the top of the plate hangs. Table: where the lamp base stands.
  let position: SCNVector3
  /// Table lamps: colour of the base and stem.
  var base: UInt32 = 0xEDE8E0
  var stem: Double = 240
}

struct RoomLayout {
  let root: SCNNode
  let spots: [LampSpot]
  let target: SCNVector3
  let distance: Float
  let yaw: Float
  let pitch: Float
  let fov: CGFloat
  /// Where the daylight comes from (it shines towards the room's middle).
  let sun: SCNVector3
  let glass: [SCNMaterial]
}

@MainActor
final class RoomScene: NSObject {
  let view = SCNView(frame: .zero, options: nil)
  private let scene = SCNScene()
  private var roomNode = SCNNode()
  private let lampsNode = SCNNode()
  private let ambient = SCNNode()
  private let sun = SCNNode()
  private let rig = SCNNode()
  private let tilt = SCNNode()
  private let cameraNode = SCNNode()

  private var layout: RoomLayout?
  private var shownRoom: RoomKind?
  private var shownLamp: String?
  private var shownLit: Bool?
  private var shownRecenter = 0
  private var shadeGeometry: SCNGeometry?
  private var shadeKey: String?

  // Looking around: offsets from the room's own camera angle.
  private var yaw: Float = 0
  private var pitch: Float = 0
  private var zoom: Float = 1
  private var start: (yaw: Float, pitch: Float, zoom: Float) = (0, 0, 1)

  static let ceiling = 2600.0

  override init() {
    super.init()
    view.scene = scene
    view.backgroundColor = .clear
    view.isOpaque = false
    view.antialiasingMode = .multisampling4X
    view.allowsCameraControl = false
    view.accessibilityLabel = "The lamp shade in a room, at real size. Drag to look around, pinch to zoom."

    scene.rootNode.addChildNode(roomNode)
    scene.rootNode.addChildNode(lampsNode)

    let camera = SCNCamera()
    camera.zNear = 50
    camera.zFar = 40000
    cameraNode.camera = camera
    tilt.addChildNode(cameraNode)
    rig.addChildNode(tilt)
    scene.rootNode.addChildNode(rig)
    view.pointOfView = cameraNode

    ambient.light = SCNLight()
    ambient.light!.type = .ambient
    scene.rootNode.addChildNode(ambient)

    let s = SCNLight()
    s.type = .directional
    s.castsShadow = true
    s.shadowMapSize = CGSize(width: 2048, height: 2048)
    s.shadowSampleCount = 8
    s.shadowRadius = 4
    s.shadowColor = UIColor(white: 0, alpha: 0.32)
    s.automaticallyAdjustsShadowProjection = true
    s.maximumShadowDistance = 16000
    s.zNear = 100
    s.zFar = 30000
    sun.light = s
    scene.rootNode.addChildNode(sun)

    view.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan(_:))))
    view.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
  }

  func show(room: RoomKind, report: LampShadeReport, lampOn: Bool, recenter: Int) {
    if room != shownRoom {
      shownRoom = room
      roomNode.removeFromParentNode()
      let l = Rooms.build(room)
      layout = l
      roomNode = l.root
      scene.rootNode.addChildNode(roomNode)
      sun.position = l.sun
      sun.look(at: SCNVector3(0, 0, -600))
      cameraNode.camera?.fieldOfView = l.fov
      yaw = 0; pitch = 0; zoom = 1
      applyCamera()
      shownLamp = nil
      shownLit = nil
    }
    if recenter != shownRecenter {
      shownRecenter = recenter
      yaw = 0; pitch = 0; zoom = 1
      SCNTransaction.begin()
      SCNTransaction.animationDuration = 0.5
      applyCamera()
      SCNTransaction.commit()
    }

    let d = report.design
    if d.geometryKey != shadeKey {
      shadeKey = d.geometryKey
      shadeGeometry = LampParts.shadeGeometry(report.model)
    }
    let key = "\(d.geometryKey)-\(d.color.rawValue)-\(d.bulb.rawValue)-\(lampOn)-\(room.rawValue)"
    if key != shownLamp {
      shownLamp = key
      buildLamps(report, lit: lampOn)
    }
    if lampOn != shownLit {
      shownLit = lampOn
      setDaylight(!lampOn)
    }
  }

  // MARK: Light

  private func setDaylight(_ day: Bool) {
    ambient.light!.color = day ? UIColor(white: 1, alpha: 1) : UIColor(hex: 0x7C8BAE)
    ambient.light!.intensity = day ? 520 : 150
    sun.light!.color = UIColor(hex: 0xFFF1DC)
    sun.light!.intensity = day ? 820 : 0
    sun.light!.castsShadow = day
    for g in layout?.glass ?? [] {
      g.diffuse.contents = UIColor(hex: day ? 0xC4E1EE : 0x1A2340)
      g.emission.contents = UIColor(hex: day ? 0xD8EEF7 : 0x2A3A66)
      g.emission.intensity = day ? 0.7 : 0.35
    }
  }

  private func buildLamps(_ report: LampShadeReport, lit: Bool) {
    lampsNode.childNodes.forEach { $0.removeFromParentNode() }
    guard let layout, let geometry = shadeGeometry else { return }
    let d = report.design
    let shadeMat = LampParts.shadeMaterial(d.color, dark: false, glow: lit ? 0.85 : 0)
    let single = layout.spots.count == 1
    for spot in layout.spots {
      lampsNode.addChildNode(lamp(report, geometry: geometry, material: shadeMat, spot: spot, lit: lit, shadows: single))
    }
  }

  /// One lamp: shade, bulb, socket and cord or base, built in printer coordinates and turned
  /// plate-up (pendant) or plate-down (table lamp).
  private func lamp(_ report: LampShadeReport, geometry: SCNGeometry, material: SCNMaterial, spot: LampSpot,
                    lit: Bool, shadows: Bool) -> SCNNode {
    let d = report.design
    let socket = d.socketSpec
    let inner = SCNNode()
    let shade = SCNNode(geometry: geometry)
    shade.geometry?.materials = [material]
    inner.addChildNode(shade)
    let bulb = d.placedBulb
    inner.addChildNode(LampParts.bulb(bulb, socket: socket, lit: lit, warn: false))
    let housing = socket.hole / 2 + 3
    let wrap = SCNNode()
    wrap.addChildNode(inner)

    switch spot.kind {
    case .pendant:
      inner.eulerAngles.x = .pi / 2   // printer Z points down: plate on top
      let cordTop = Self.ceiling - Double(spot.position.y)
      inner.addChildNode(LampParts.rod(radius: housing, from: -34, to: 0, color: 0x2B2B2B))
      inner.addChildNode(LampParts.rod(radius: 3, from: -cordTop, to: -34, color: 0x2B2B2B, segments: 8))
      inner.addChildNode(LampParts.rod(radius: 55, from: -cordTop, to: -cordTop + 22, color: 0xF2F0EB))
      wrap.position = spot.position
    case .table:
      inner.eulerAngles.x = -.pi / 2  // printer Z points up: plate at the bottom
      let s = spot.stem
      inner.addChildNode(LampParts.rod(radius: housing, from: -34, to: 0, color: spot.base))
      inner.addChildNode(LampParts.rod(radius: 9, from: -34 - s, to: -34, color: spot.base, segments: 12))
      inner.addChildNode(LampParts.rod(radius: 78, from: -34 - s - 24, to: -34 - s, color: spot.base, segments: 10))
      wrap.position = SCNVector3(spot.position.x, spot.position.y + Float(34 + s + 24), spot.position.z)
    }

    if lit {
      let glow = SCNNode()
      glow.light = SCNLight()
      glow.light!.type = .omni
      glow.light!.color = LampParts.bulbGlow
      glow.light!.intensity = spot.kind == .pendant ? 1500 : 1250
      glow.light!.attenuationStartDistance = 0
      glow.light!.attenuationEndDistance = 4200
      glow.light!.attenuationFalloffExponent = 1.4
      glow.position = SCNVector3(0, 0, Float(LampParts.bulbCentre(bulb)))
      inner.addChildNode(glow)
      if spot.kind == .pendant && shadows {
        // The open bottom throws a pool of light (and the table's shadow) on the floor.
        let pool = SCNNode()
        pool.light = SCNLight()
        pool.light!.type = .spot
        pool.light!.color = LampParts.bulbGlow
        pool.light!.intensity = 1300
        pool.light!.spotInnerAngle = 40
        pool.light!.spotOuterAngle = 110
        pool.light!.castsShadow = true
        pool.light!.shadowRadius = 8
        pool.light!.shadowSampleCount = 8
        pool.light!.shadowColor = UIColor(white: 0, alpha: 0.45)
        pool.light!.zNear = 20
        pool.light!.zFar = 6000
        pool.light!.attenuationEndDistance = 5000
        pool.position = SCNVector3(0, 0, Float(LampParts.bulbCentre(bulb)))
        pool.eulerAngles.x = .pi   // a spot shines along its -Z: here printer +Z, which is down
        inner.addChildNode(pool)
      }
    }
    return wrap
  }

  // MARK: Camera

  private func applyCamera() {
    guard let l = layout else { return }
    let y = min(1.3, max(-0.25, l.yaw + yaw))
    let p = min(0.8, max(0.02, l.pitch + pitch))
    rig.position = l.target
    rig.eulerAngles.y = y
    tilt.eulerAngles.x = -p
    cameraNode.position = SCNVector3(0, 0, l.distance * zoom)
  }

  @objc private func pan(_ g: UIPanGestureRecognizer) {
    if g.state == .began { start = (yaw, pitch, zoom) }
    let t = g.translation(in: view)
    guard let l = layout else { return }
    yaw = min(1.3 - l.yaw, max(-0.25 - l.yaw, start.yaw - Float(t.x) * 0.005))
    pitch = min(0.8 - l.pitch, max(0.02 - l.pitch, start.pitch + Float(t.y) * 0.004))
    applyCamera()
  }

  @objc private func pinch(_ g: UIPinchGestureRecognizer) {
    if g.state == .began { start = (yaw, pitch, zoom) }
    zoom = min(1.35, max(0.3, start.zoom / Float(max(0.1, g.scale))))
    applyCamera()
  }
}

// MARK: - Building blocks

/// Adds low-poly furniture to a room. Positions are of the bottom centre (y = bottom).
@MainActor
final class RoomBuilder {
  let root = SCNNode()
  private var mats: [UInt32: SCNMaterial] = [:]
  private(set) var glass: [SCNMaterial] = []
  /// Walls and floor don't cast shadows, so daylight reaches the room whatever side it comes from.
  private let shell = SCNNode()

  init() { root.addChildNode(shell) }

  func mat(_ hex: UInt32) -> SCNMaterial {
    if let m = mats[hex] { return m }
    let m = LampParts.plain(hex)
    mats[hex] = m
    return m
  }

  @discardableResult
  func box(_ w: Double, _ h: Double, _ d: Double, _ hex: UInt32, x: Double, y: Double, z: Double,
           chamfer: Double = 0, turn: Double = 0, shell inShell: Bool = false) -> SCNNode {
    let g = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d), chamferRadius: CGFloat(min(chamfer, min(w, h, d) / 2)))
    g.chamferSegmentCount = chamfer > 0 ? 3 : 1
    g.materials = [mat(hex)]
    let n = SCNNode(geometry: g)
    n.position = SCNVector3(Float(x), Float(y + h / 2), Float(z))
    n.eulerAngles.y = Float(turn)
    if inShell { n.castsShadow = false; shell.addChildNode(n) } else { root.addChildNode(n) }
    return n
  }

  /// Upright cylinder.
  @discardableResult
  func cyl(_ r: Double, _ h: Double, _ hex: UInt32, x: Double, y: Double, z: Double, segments: Int = 16) -> SCNNode {
    let g = SCNCylinder(radius: CGFloat(r), height: CGFloat(h))
    g.radialSegmentCount = segments
    g.materials = [mat(hex)]
    let n = SCNNode(geometry: g)
    n.position = SCNVector3(Float(x), Float(y + h / 2), Float(z))
    root.addChildNode(n)
    return n
  }

  /// A round disc on the back wall, facing the room (mirrors, art).
  @discardableResult
  func disc(_ r: Double, thick: Double, _ hex: UInt32, x: Double, y: Double, z: Double, segments: Int = 40) -> SCNNode {
    let g = SCNCylinder(radius: CGFloat(r), height: CGFloat(thick))
    g.radialSegmentCount = segments
    g.materials = [mat(hex)]
    let n = SCNNode(geometry: g)
    n.eulerAngles.x = .pi / 2
    n.position = SCNVector3(Float(x), Float(y), Float(z))
    root.addChildNode(n)
    return n
  }

  /// A faceted blob (jittered icosahedron): leaves, a teddy bear.
  @discardableResult
  func blob(_ r: Double, _ hex: UInt32, x: Double, y: Double, z: Double, seed: UInt64) -> SCNNode {
    let t = (1 + 5.0.squareRoot()) / 2
    var v: [SIMD3<Double>] = [
      [-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t],
      [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1],
    ]
    var s = seed &* 6364136223846793005 &+ 1442695040888963407
    for i in v.indices {
      s = s &* 6364136223846793005 &+ 1442695040888963407
      let k = 0.85 + 0.3 * Double(s >> 40) / Double(1 << 24)
      let len = (v[i].x * v[i].x + v[i].y * v[i].y + v[i].z * v[i].z).squareRoot()
      v[i] = v[i] / len * r * k
    }
    let faces: [(Int, Int, Int)] = [
      (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
      (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1),
    ]
    var pos: [SCNVector3] = [], nor: [SCNVector3] = []
    for (a, b, c) in faces {
      let p = [v[a], v[b], v[c]]
      let e1 = p[1] - p[0], e2 = p[2] - p[0]
      var n = SIMD3(e1.y * e2.z - e1.z * e2.y, e1.z * e2.x - e1.x * e2.z, e1.x * e2.y - e1.y * e2.x)
      n /= max(1e-9, (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot())
      for q in p {
        pos.append(SCNVector3(Float(q.x), Float(q.y), Float(q.z)))
        nor.append(SCNVector3(Float(n.x), Float(n.y), Float(n.z)))
      }
    }
    let g = SCNGeometry(sources: [SCNGeometrySource(vertices: pos), SCNGeometrySource(normals: nor)],
                        elements: [SCNGeometryElement(indices: (0..<Int32(pos.count)).map { $0 }, primitiveType: .triangles)])
    g.materials = [mat(hex)]
    let n = SCNNode(geometry: g)
    n.position = SCNVector3(Float(x), Float(y), Float(z))
    root.addChildNode(n)
    return n
  }

  /// A flat cut-out (bunting flag, star) on a wall. `onLeftWall`: facing +X, else facing +Z.
  @discardableResult
  func cutout(_ path: UIBezierPath, _ hex: UInt32, x: Double, y: Double, z: Double, onLeftWall: Bool = false) -> SCNNode {
    let g = SCNShape(path: path, extrusionDepth: 4)
    g.materials = [mat(hex)]
    let n = SCNNode(geometry: g)
    n.position = SCNVector3(Float(x), Float(y), Float(z))
    if onLeftWall { n.eulerAngles.y = .pi / 2 }
    root.addChildNode(n)
    return n
  }

  static func star(_ r: Double) -> UIBezierPath {
    let p = UIBezierPath()
    for i in 0..<10 {
      let a = Double.pi / 2 + Double(i) * Double.pi / 5
      let rr = i % 2 == 0 ? r : r * 0.45
      let pt = CGPoint(x: rr * cos(a), y: rr * sin(a))
      if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.close()
    return p
  }

  static func flag(_ w: Double, _ h: Double) -> UIBezierPath {
    let p = UIBezierPath()
    p.move(to: CGPoint(x: -w / 2, y: 0))
    p.addLine(to: CGPoint(x: w / 2, y: 0))
    p.addLine(to: CGPoint(x: 0, y: -h))
    p.close()
    return p
  }

  enum Floor { case planks(UInt32), tiles(UInt32, UInt32) }

  /// Floor, back wall (inner face at z = -D/2) and left wall (inner face at x = -W/2), with
  /// skirting boards. The front and right stay open, like a doll's house.
  func room(width W: Double, depth D: Double, back: UInt32, left: UInt32, floor: Floor) {
    let H = RoomScene.ceiling
    box(W + 80, 70, D, 0x6E5640, x: -40, y: -100, z: 0, shell: true)
    switch floor {
    case .planks(let c):
      let pw = 190.0
      let n = Int((D / pw).rounded(.up))
      for i in 0..<n {
        let z0 = -D / 2 + Double(i) * pw, z1 = min(D / 2, z0 + pw)
        box(W, 30, z1 - z0 - 3, vary(c, i), x: 0, y: -30, z: (z0 + z1) / 2, shell: true)
      }
    case .tiles(let a, let b):
      let t = 300.0
      let nx = Int((W / t).rounded(.up)), nz = Int((D / t).rounded(.up))
      for i in 0..<nx {
        for j in 0..<nz {
          let w = min(t, W - Double(i) * t), d = min(t, D - Double(j) * t)
          box(w - 4, 30, d - 4, (i + j) % 2 == 0 ? a : b,
              x: -W / 2 + Double(i) * t + w / 2, y: -30, z: -D / 2 + Double(j) * t + d / 2, shell: true)
        }
      }
    }
    box(W + 80, H + 100, 80, back, x: -40, y: -100, z: -D / 2 - 40, shell: true)
    box(80, H + 100, D, left, x: -W / 2 - 40, y: -100, z: 0, shell: true)
    box(W, 90, 14, 0xF4F1EA, x: 0, y: 0, z: -D / 2 + 7, shell: true)
    box(14, 90, D, 0xF4F1EA, x: -W / 2 + 7, y: 0, z: 0, shell: true)
  }

  /// A window on the left wall, centred at `z`.
  func leftWindow(wallX: Double, z: Double, y0: Double, w: Double, h: Double, curtains: UInt32? = nil) {
    box(40, h, w, 0xF7F5F0, x: wallX + 20, y: y0, z: z, shell: true)
    glassPane(SCNVector3(Float(wallX + 42), Float(y0 + h / 2), Float(z)), size: (8, h - 90, w - 90))
    box(14, h - 90, 34, 0xF7F5F0, x: wallX + 48, y: y0 + 45, z: z, shell: true)
    box(14, 34, w - 90, 0xF7F5F0, x: wallX + 48, y: y0 + h * 0.62, z: z, shell: true)
    box(150, 30, w + 120, 0xF7F5F0, x: wallX + 75, y: y0 - 30, z: z, shell: true)
    if let c = curtains {
      for side in [-1.0, 1.0] {
        box(70, RoomScene.ceiling - 180, 300, c, x: wallX + 90, y: 0, z: z + side * (w / 2 + 170), chamfer: 30)
      }
      box(30, 30, w + 800, 0x8A8A8A, x: wallX + 90, y: RoomScene.ceiling - 170, z: z, shell: true)
    }
  }

  /// A window on the back wall, centred at `x`.
  func backWindow(wallZ: Double, x: Double, y0: Double, w: Double, h: Double) {
    box(w, h, 40, 0xF7F5F0, x: x, y: y0, z: wallZ + 20, shell: true)
    glassPane(SCNVector3(Float(x), Float(y0 + h / 2), Float(wallZ + 42)), size: (w - 90, h - 90, 8))
    box(34, h - 90, 14, 0xF7F5F0, x: x, y: y0 + 45, z: wallZ + 48, shell: true)
    box(w - 90, 34, 14, 0xF7F5F0, x: x, y: y0 + h * 0.62, z: wallZ + 48, shell: true)
    box(w + 120, 30, 150, 0xF7F5F0, x: x, y: y0 - 30, z: wallZ + 75, shell: true)
  }

  private func glassPane(_ centre: SCNVector3, size: (Double, Double, Double)) {
    let m = SCNMaterial()
    m.lightingModel = .constant
    let g = SCNBox(width: CGFloat(size.0), height: CGFloat(size.1), length: CGFloat(size.2), chamferRadius: 0)
    g.materials = [m]
    let n = SCNNode(geometry: g)
    n.position = centre
    n.castsShadow = false
    shell.addChildNode(n)
    glass.append(m)
  }

  /// A framed picture on the back wall with a simple abstract motif.
  func picture(wallZ: Double, x: Double, y: Double, w: Double, h: Double, paper: UInt32, motif: UInt32, round: Bool) {
    box(w, h, 30, 0x2B2B2B, x: x, y: y, z: wallZ + 15)
    box(w - 60, h - 60, 8, paper, x: x, y: y + 30, z: wallZ + 34)
    if round {
      disc(min(w, h) * 0.26, thick: 4, motif, x: x - w * 0.08, y: y + h * 0.52, z: wallZ + 40)
    } else {
      box(w - 60, h * 0.22, 4, motif, x: x, y: y + h * 0.3, z: wallZ + 40)
    }
  }

  /// A potted plant: pot plus three leafy blobs.
  func plant(x: Double, z: Double, pot: UInt32, size: Double = 1, seed: UInt64) {
    cyl(170 * size, 400 * size, pot, x: x, y: 0, z: z, segments: 10)
    blob(320 * size, 0x4F8A56, x: x, y: 760 * size, z: z, seed: seed)
    blob(250 * size, 0x3F7A49, x: x + 110 * size, y: 1080 * size, z: z + 60 * size, seed: seed + 1)
    blob(230 * size, 0x5C9A62, x: x - 120 * size, y: 1000 * size, z: z - 80 * size, seed: seed + 2)
  }

  private func vary(_ c: UInt32, _ i: Int) -> UInt32 {
    let f = [1.0, 0.95, 1.03, 0.97, 1.05, 0.93, 1.01][i % 7]
    func ch(_ s: UInt32) -> UInt32 { UInt32(min(255, max(0, Double((c >> s) & 0xFF) * f))) }
    return ch(16) << 16 | ch(8) << 8 | ch(0)
  }
}

// MARK: - The rooms

@MainActor
enum Rooms {
  static func build(_ kind: RoomKind) -> RoomLayout {
    switch kind {
    case .living: living()
    case .kids: kids()
    case .hallway: hallway()
    case .bedroom: bedroom()
    }
  }

  static func living() -> RoomLayout {
    let b = RoomBuilder()
    let W = 4400.0, D = 3800.0, back = -D / 2, left = -W / 2
    b.room(width: W, depth: D, back: 0xE7DFD2, left: 0xD8CFBF, floor: .planks(0xC49A6C))
    b.leftWindow(wallX: left, z: -200, y0: 850, w: 1500, h: 1350, curtains: 0xF1EBDD)

    // Rug, sofa with cushions, round coffee table.
    b.box(2800, 8, 1900, 0xA9B8BF, x: 0, y: 0, z: -560)
    b.box(2600, 9, 1700, 0xC5CFD3, x: 0, y: 0, z: -560)
    let sz = back + 40 + 450, sofa: UInt32 = 0x5D7889, cushion: UInt32 = 0x6C899A
    for (x, z) in [(-1000.0, sz - 380), (1000, sz - 380), (-1000, sz + 380), (1000, sz + 380)] {
      b.cyl(22, 90, 0x3A2E25, x: x, y: 0, z: z, segments: 8)
    }
    b.box(2200, 330, 900, sofa, x: 0, y: 90, z: sz, chamfer: 30)
    b.box(2200, 480, 220, sofa, x: 0, y: 420, z: back + 40 + 110, chamfer: 40)
    for side in [-1.0, 1.0] { b.box(220, 630, 900, sofa, x: side * 990, y: 90, z: sz, chamfer: 60) }
    for i in -1...1 {
      b.box(580, 140, 660, cushion, x: Double(i) * 588, y: 420, z: sz + 110, chamfer: 45)
      b.box(570, 420, 170, cushion, x: Double(i) * 588, y: 560, z: back + 40 + 220 + 85, chamfer: 60)
    }
    b.box(420, 400, 130, 0xD9A441, x: -640, y: 560, z: sz - 40, chamfer: 60, turn: 0.25)
    b.box(400, 380, 130, 0xC66B4E, x: 650, y: 560, z: sz - 40, chamfer: 60, turn: -0.2)

    let tz = -100.0
    b.cyl(250, 18, 0x2E2E2E, x: 0, y: 0, z: tz, segments: 20)
    b.cyl(60, 380, 0x2E2E2E, x: 0, y: 18, z: tz, segments: 12)
    b.cyl(480, 40, 0xA87B50, x: 0, y: 398, z: tz, segments: 36)
    b.box(280, 40, 200, 0x2F5FB3, x: 170, y: 438, z: tz + 50, turn: 0.3)
    b.box(250, 34, 180, 0xE9E3D6, x: 170, y: 478, z: tz + 50, turn: 0.12)
    b.cyl(110, 70, 0xE7E1D7, x: -190, y: 438, z: tz - 120, segments: 14)

    b.cyl(230, 560, 0xF0EDE6, x: 1470, y: 0, z: back + 420, segments: 20)
    b.box(240, 50, 180, 0xC8312B, x: 1470, y: 560, z: back + 420, turn: 0.4)
    b.plant(x: left + 380, z: back + 400, pot: 0xB5603E, seed: 3)
    b.picture(wallZ: back, x: -480, y: 1330, w: 700, h: 560, paper: 0xF4EFE6, motif: 0xE0A93C, round: true)
    b.picture(wallZ: back, x: 480, y: 1330, w: 700, h: 560, paper: 0xF4EFE6, motif: 0x6F9C8C, round: false)

    return RoomLayout(root: b.root, spots: [LampSpot(kind: .pendant, position: SCNVector3(0, 1950, Float(tz)))],
                      target: SCNVector3(-150, 1150, -650), distance: 3700, yaw: 0.42, pitch: 0.16, fov: 42,
                      sun: SCNVector3(-4000, 3600, 900), glass: b.glass)
  }

  static func kids() -> RoomLayout {
    let b = RoomBuilder()
    let W = 3800.0, D = 3400.0, back = -D / 2, left = -W / 2
    b.room(width: W, depth: D, back: 0xF2E3D3, left: 0xD5E4EB, floor: .planks(0xDDBE93))
    b.backWindow(wallZ: back, x: 750, y0: 1080, w: 1100, h: 1050)

    // Desk with chair and the desk lamp.
    let dz = back + 40 + 300
    b.box(1200, 30, 600, 0xF5F3EF, x: 750, y: 720, z: dz)
    for (x, z) in [(200.0, dz - 260), (1300, dz - 260), (200, dz + 260), (1300, dz + 260)] {
      b.box(40, 720, 40, 0xE9B44C, x: x, y: 0, z: z)
    }
    let cz = dz + 480
    for (x, z) in [(530.0, cz - 170), (870, cz - 170), (530, cz + 170), (870, cz + 170)] {
      b.cyl(15, 440, 0xF5F3EF, x: x, y: 0, z: z, segments: 8)
    }
    b.box(420, 40, 420, 0x6BB7CC, x: 700, y: 440, z: cz, chamfer: 12)
    b.box(420, 360, 40, 0x6BB7CC, x: 700, y: 480, z: cz + 190, chamfer: 12)
    b.cyl(40, 110, 0xE9604C, x: 1170, y: 750, z: dz - 140, segments: 10)
    for (i, c) in [UInt32(0x2F5FB3), 0xF2C230, 0x3E8E4F].enumerated() {
      b.cyl(6, 150, c, x: 1155 + Double(i) * 14, y: 780, z: dz - 140, segments: 6)
    }
    b.box(300, 30, 220, 0x7FB685, x: 980, y: 750, z: dz + 80, turn: 0.2)

    // Bed along the left wall with a teddy.
    let bx = left + 40 + 500, bz = back + 40 + 1025
    b.box(1000, 280, 2050, 0xF1EEE8, x: bx, y: 0, z: bz, chamfer: 20)
    b.box(940, 200, 1980, 0xFFFFFF, x: bx, y: 280, z: bz, chamfer: 40)
    b.box(960, 50, 1300, 0x7FB685, x: bx, y: 470, z: bz + 330, chamfer: 20)
    b.box(620, 130, 380, 0xFFFFFF, x: bx, y: 480, z: back + 40 + 260, chamfer: 60)
    b.box(1000, 760, 60, 0x6BB7CC, x: bx, y: 0, z: back + 70, chamfer: 30)
    b.blob(115, 0xB07A4F, x: bx + 200, y: 620, z: bz - 330, seed: 11)
    b.blob(80, 0xB07A4F, x: bx + 200, y: 790, z: bz - 330, seed: 12)

    // Bookshelf, rug, blocks, bunting and stars.
    b.box(700, 900, 300, 0xF5F3EF, x: -450, y: 0, z: back + 190)
    var bxk = -770.0
    for (i, c) in [UInt32(0xC8312B), 0x2F5FB3, 0xF2C230, 0x3E8E4F, 0xE8772E, 0x6BB7CC, 0x8E5BB5].enumerated() {
      let w = [52.0, 40, 60, 46, 56, 42, 50][i], h = [240.0, 210, 260, 200, 230, 250, 215][i]
      b.box(w, h, 180, c, x: bxk + w / 2, y: 900, z: back + 190)
      bxk += w + 6
    }
    b.cyl(850, 8, 0xF0C36A, x: 200, y: 0, z: -250, segments: 40)
    b.cyl(650, 9, 0xF6DB9F, x: 200, y: 0, z: -250, segments: 40)
    for (x, y, z, c, t) in [(0.0, 9.0, -200.0, UInt32(0xC8312B), 0.2), (115, 9, -185, 0x2F5FB3, 0.05), (58, 109, -195, 0xF2C230, 0.4),
                            (380, 9, 60, 0x3E8E4F, 0.6), (-260, 9, 110, 0xC8312B, 0.9)] {
      b.box(100, 100, 100, c, x: x, y: y, z: z, chamfer: 6, turn: t)
    }
    b.box(1800, 6, 4, 0x8A8A8A, x: -850, y: 2080, z: back + 4)
    for i in 0..<8 {
      let c = [UInt32(0xC8312B), 0xF2C230, 0x6BB7CC, 0x7FB685][i % 4]
      b.cutout(RoomBuilder.flag(170, 200), c, x: -1640 + Double(i) * 225, y: 2080, z: back + 2)
    }
    for (y, z, r) in [(1900.0, -350.0, 90.0), (2200, 80, 60), (1650, 300, 70), (2150, 520, 95)] {
      b.cutout(RoomBuilder.star(r), 0xF2C230, x: left + 2, y: y, z: z, onLeftWall: true)
    }

    return RoomLayout(root: b.root,
                      spots: [LampSpot(kind: .table, position: SCNVector3(420, 750, Float(dz - 60)), base: 0x6BB7CC, stem: 260)],
                      target: SCNVector3(150, 1000, -950), distance: 3400, yaw: 0.5, pitch: 0.18, fov: 44,
                      sun: SCNVector3(-2500, 3800, 2500), glass: b.glass)
  }

  static func hallway() -> RoomLayout {
    let b = RoomBuilder()
    let W = 5400.0, D = 1900.0, back = -D / 2, left = -W / 2
    b.room(width: W, depth: D, back: 0xE9E4DA, left: 0xDDD7CB, floor: .tiles(0xDAD5CD, 0xC7C1B7))
    // Panelling on the lower walls.
    b.box(W, 1000, 20, 0x8FA89A, x: 0, y: 0, z: back + 10, shell: true)
    b.box(W, 40, 40, 0x7F978A, x: 0, y: 1000, z: back + 20, shell: true)
    b.box(20, 1000, D, 0x8FA89A, x: left + 10, y: 0, z: 0, shell: true)
    b.box(40, 40, D, 0x7F978A, x: left + 20, y: 1000, z: 0, shell: true)

    b.box(4300, 8, 820, 0xA4503F, x: 300, y: 0, z: -120)
    b.box(4100, 9, 620, 0xC77A62, x: 300, y: 0, z: -120)

    // Console, round mirror, vase.
    let cz = back + 210
    b.box(1100, 30, 340, 0xA97C52, x: -1300, y: 800, z: cz)
    for (x, z) in [(-1820.0, cz - 140), (-780, cz - 140), (-1820, cz + 140), (-780, cz + 140)] {
      b.box(25, 800, 25, 0x2B2B2B, x: x, y: 0, z: z)
    }
    b.disc(380, thick: 30, 0xC9A35A, x: -1300, y: 1560, z: back + 15)
    b.disc(345, thick: 10, 0xC9D7DD, x: -1300, y: 1560, z: back + 34)
    b.cyl(70, 260, 0x2F5FB3, x: -1620, y: 830, z: cz, segments: 10)
    b.blob(150, 0x5C9A62, x: -1620, y: 1200, z: cz, seed: 21)
    b.cyl(120, 50, 0xE8E1D5, x: -1040, y: 830, z: cz, segments: 14)

    // Coats on a rail, bench and shoes.
    b.box(1000, 70, 25, 0xA97C52, x: 1250, y: 1700, z: back + 12)
    b.box(380, 850, 150, 0x3C4D60, x: 1000, y: 860, z: back + 100, chamfer: 40)
    b.box(360, 800, 150, 0xC29A5B, x: 1400, y: 910, z: back + 100, chamfer: 40)
    b.box(110, 620, 40, 0xC8312B, x: 1660, y: 1060, z: back + 60, chamfer: 15)
    let bz = back + 40 + 190
    b.box(1100, 50, 380, 0xA97C52, x: 1250, y: 430, z: bz)
    for side in [-1.0, 1.0] { b.box(40, 430, 340, 0x2B2B2B, x: 1250 + side * 500, y: 0, z: bz) }
    for (x, c) in [(1000.0, UInt32(0x3A3A3A)), (1140, 0x3A3A3A), (1380, 0xB5603E), (1520, 0xB5603E)] {
      b.box(110, 90, 260, c, x: x, y: 0, z: bz + 20, chamfer: 25)
    }

    // Door on the end wall, a tall plant at the far end.
    b.box(30, 2220, 1040, 0xF3F0EA, x: left + 15, y: 0, z: 80, shell: true)
    b.box(40, 2120, 900, 0xE6E1D6, x: left + 35, y: 0, z: 80, shell: true)
    b.cyl(16, 130, 0xC9A35A, x: left + 70, y: 1000, z: 80 + 360, segments: 8)
    b.plant(x: 2350, z: back + 300, pot: 0xEFEAE0, size: 1.15, seed: 31)

    let spots = [-1700.0, 0, 1700].map { LampSpot(kind: .pendant, position: SCNVector3(Float($0), 2250, -120)) }
    return RoomLayout(root: b.root, spots: spots,
                      target: SCNVector3(0, 1350, -450), distance: 5200, yaw: 0.3, pitch: 0.13, fov: 44,
                      sun: SCNVector3(-3000, 4000, 3000), glass: b.glass)
  }

  static func bedroom() -> RoomLayout {
    let b = RoomBuilder()
    let W = 4400.0, D = 3800.0, back = -D / 2, left = -W / 2
    b.room(width: W, depth: D, back: 0x5F6F7C, left: 0xE4DFD6, floor: .planks(0xB68F67))
    b.leftWindow(wallX: left, z: -150, y0: 850, w: 1300, h: 1350, curtains: 0xEDE7DC)

    b.box(2900, 8, 2500, 0xCFC7BA, x: 0, y: 0, z: -700)
    b.box(2700, 9, 2300, 0xE2DCD1, x: 0, y: 0, z: -700)

    // Bed with an upholstered headboard.
    let hz = back + 40 + 50, bz = back + 40 + 100 + 1075
    b.box(1900, 1150, 100, 0xC9C0B3, x: 0, y: 0, z: hz, chamfer: 40)
    for i in 0..<7 { b.box(200, 1000, 20, 0xBDB3A5, x: -720 + Double(i) * 240, y: 110, z: hz + 55, chamfer: 8) }
    b.box(1800, 300, 2150, 0xBDB4A6, x: 0, y: 0, z: bz, chamfer: 30)
    b.box(1700, 220, 2050, 0xF6F4EF, x: 0, y: 300, z: bz, chamfer: 50)
    b.box(1780, 110, 1500, 0xDCCDB8, x: 0, y: 470, z: bz + 300, chamfer: 50)
    b.box(1800, 60, 380, 0x6F8B76, x: 0, y: 560, z: bz + 760, chamfer: 25)
    for side in [-1.0, 1.0] {
      b.box(700, 160, 450, 0xFAF9F6, x: side * 380, y: 520, z: back + 40 + 100 + 280, chamfer: 70)
      b.box(480, 380, 140, 0xC58B5B, x: side * 330, y: 600, z: back + 40 + 100 + 540, chamfer: 60)
    }

    // Night stands with the two lamps, books, art, plant.
    let nz = back + 40 + 230
    var spots: [LampSpot] = []
    for side in [-1.0, 1.0] {
      b.box(500, 560, 420, 0x7B5D44, x: side * 1250, y: 0, z: nz, chamfer: 10)
      b.box(440, 10, 6, 0x5E4532, x: side * 1250, y: 300, z: nz + 212)
      b.box(220, 36, 160, side < 0 ? 0x2F5FB3 : 0xE9E3D6, x: side * 1250 + side * 110, y: 560, z: nz + 90, turn: 0.2)
      spots.append(LampSpot(kind: .table, position: SCNVector3(Float(side * 1250 - side * 40), 560, Float(nz - 40)), base: 0xEDE8E0, stem: 230))
    }
    b.picture(wallZ: back, x: 0, y: 1430, w: 1300, h: 500, paper: 0xEEE8DE, motif: 0xC8643F, round: true)
    b.plant(x: left + 380, z: back + 400, pot: 0xEFEAE0, seed: 41)

    return RoomLayout(root: b.root, spots: spots,
                      target: SCNVector3(0, 900, -1250), distance: 3900, yaw: 0.36, pitch: 0.17, fov: 42,
                      sun: SCNVector3(-4000, 3600, 1200), glass: b.glass)
  }
}
