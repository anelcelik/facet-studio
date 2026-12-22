import FacetCore
import SceneKit
import SwiftUI
import UIKit

/// The 3D preview: the shade on the printer bed with the bulb inside, on graph paper.
/// Drag to turn, pinch to zoom. Built in printer coordinates (Z up) inside a node turned
/// to SceneKit's Y up, like the web page's three.js group.
struct ShadePreview: UIViewRepresentable {
  let report: LampShadeReport
  let dark: Bool
  let lampOn: Bool
  let recenter: Int

  func makeCoordinator() -> PreviewScene { PreviewScene() }

  func makeUIView(context: Context) -> SCNView { context.coordinator.view }

  func updateUIView(_ view: SCNView, context: Context) {
    context.coordinator.show(report: report, dark: dark, lampOn: lampOn, recenter: recenter)
  }
}

@MainActor
final class PreviewScene {
  let view = SCNView(frame: .zero, options: nil)
  private let scene = SCNScene()
  private let printer = SCNNode()   // Z-up container
  private let shadeNode = SCNNode()
  private let edgeNode = SCNNode()
  private let bulbNode = SCNNode()
  private let bulbLight = SCNNode()
  private let bedNode = SCNNode()
  private let cameraNode = SCNNode()

  private var shownGeometry: String?
  private var shownBulb: String?
  private var shownBed: PrinterBed?
  private var shownDark: Bool?
  private var shownLook: String?
  private var framedSpan = 0.0
  private var shownRecenter = 0
  private var lastHeight = 0.0

  init() {
    view.scene = scene
    view.backgroundColor = .clear
    view.isOpaque = false
    view.antialiasingMode = .multisampling4X
    view.allowsCameraControl = true
    view.defaultCameraController.interactionMode = .orbitTurntable
    view.defaultCameraController.inertiaEnabled = true
    view.defaultCameraController.maximumVerticalAngle = 85
    view.defaultCameraController.minimumVerticalAngle = -20
    view.cameraControlConfiguration.allowsTranslation = false
    view.accessibilityLabel = "3D preview of the lamp shade and bulb on the printer bed. Drag to turn, pinch to zoom."

    printer.eulerAngles.x = -.pi / 2
    scene.rootNode.addChildNode(printer)
    for n in [bedNode, shadeNode, edgeNode, bulbNode] { printer.addChildNode(n) }

    let camera = SCNCamera()
    camera.fieldOfView = 35
    camera.zNear = 1
    camera.zFar = 5000
    cameraNode.camera = camera
    scene.rootNode.addChildNode(cameraNode)
    view.pointOfView = cameraNode

    // Sky/ground-like light plus a key light from the front right, as on the web page.
    let ambient = SCNNode()
    ambient.light = SCNLight()
    ambient.light!.type = .ambient
    ambient.light!.color = UIColor(white: 0.62, alpha: 1)
    scene.rootNode.addChildNode(ambient)

    let key = SCNNode()
    key.light = SCNLight()
    key.light!.type = .directional
    key.light!.color = UIColor(white: 0.72, alpha: 1)
    key.position = SCNVector3(250, 400, 300)
    key.look(at: SCNVector3(0, 0, 0))
    scene.rootNode.addChildNode(key)

    let fill = SCNNode()
    fill.light = SCNLight()
    fill.light!.type = .directional
    fill.light!.color = UIColor(red: 0.30, green: 0.32, blue: 0.36, alpha: 1)
    fill.position = SCNVector3(-300, -120, -250)
    fill.look(at: SCNVector3(0, 0, 0))
    scene.rootNode.addChildNode(fill)

    bulbLight.light = SCNLight()
    bulbLight.light!.type = .omni
    bulbLight.light!.color = UIColor(hex: 0xE8A33D)
    bulbLight.light!.attenuationStartDistance = 0
    bulbLight.light!.attenuationEndDistance = 400
    bulbLight.light!.attenuationFalloffExponent = 2
    printer.addChildNode(bulbLight)
  }

  func show(report: LampShadeReport, dark: Bool, lampOn: Bool, recenter: Int) {
    let d = report.design
    let m = report.model

    let geoKey = d.geometryKey
    if geoKey != shownGeometry {
      shownGeometry = geoKey
      shadeNode.geometry = Self.shadeGeometry(m)
      edgeNode.geometry = Self.lineGeometry(m.featureEdges())
      shownLook = nil
    }

    let look = "\(d.color.rawValue)-\(dark)-\(lampOn)"
    if look != shownLook {
      shownLook = look
      let shade = SCNMaterial()
      shade.lightingModel = .lambert
      shade.diffuse.contents = UIColor(hex: d.color.hex(dark: dark))
      shade.isDoubleSided = true
      if lampOn {
        // A lit shade glows a little, light filaments more than dark ones.
        let c = d.color.hex(dark: dark)
        let lum = (0.2126 * Double((c >> 16) & 0xFF) + 0.7152 * Double((c >> 8) & 0xFF) + 0.0722 * Double(c & 0xFF)) / 255
        shade.emission.contents = UIColor(hex: 0xFFB347)
        shade.emission.intensity = 0.03 + 0.14 * lum
      }
      shadeNode.geometry?.materials = [shade]

      let edges = SCNMaterial()
      edges.lightingModel = .constant
      edges.diffuse.contents = UIColor(hex: d.color.edgeHex(dark: dark))
      edges.transparency = 0.7
      edgeNode.geometry?.materials = [edges]
    }

    let bulbKey = "\(d.bulb.rawValue)-\(d.socketSpec.top)-\(d.socketSpec.base)-\(d.socketSpec.drop)-\(lampOn)"
    if bulbKey != shownBulb {
      shownBulb = bulbKey
      buildBulb(d.placedBulb, socket: d.socketSpec, lampOn: lampOn)
    }

    if report.bed != shownBed || dark != shownDark {
      shownBed = report.bed
      shownDark = dark
      buildBed(report.bed, dark: dark)
    }

    // Reframe when the size changes a lot, the first time, or on the recenter button.
    let span = max(Double(d.diameter), m.height)
    if framedSpan == 0 || abs(framedSpan - span) > 25 || recenter != shownRecenter {
      shownRecenter = recenter
      framedSpan = span
      frame(span: span, height: m.height)
    }
    lastHeight = m.height
  }

  private func frame(span: Double, height: Double) {
    let dist = span * 2.6
    cameraNode.position = SCNVector3(Float(dist * 0.62), Float(height * 0.9 + dist * 0.35), Float(dist * 0.72))
    let target = SCNVector3(0, Float(height * 0.45), 0)
    cameraNode.look(at: target)
    view.defaultCameraController.target = target
  }

  private static func shadeGeometry(_ m: ShadeModel) -> SCNGeometry {
    let (pos, nor) = m.flatShaded()
    let count = pos.count / 3
    let vs = SCNGeometrySource(data: pos.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .vertex,
                               vectorCount: count, usesFloatComponents: true, componentsPerVector: 3,
                               bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
    let ns = SCNGeometrySource(data: nor.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .normal,
                               vectorCount: count, usesFloatComponents: true, componentsPerVector: 3,
                               bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
    let el = SCNGeometryElement(indices: (0..<UInt32(count)).map { $0 }, primitiveType: .triangles)
    return SCNGeometry(sources: [vs, ns], elements: [el])
  }

  private static func lineGeometry(_ pts: [Vec3]) -> SCNGeometry {
    let vs = SCNGeometrySource(vertices: pts.map { SCNVector3(Float($0.x), Float($0.y), Float($0.z)) })
    let el = SCNGeometryElement(indices: (0..<UInt32(pts.count)).map { $0 }, primitiveType: .line)
    return SCNGeometry(sources: [vs], elements: [el])
  }

  private func buildBulb(_ b: BulbSpec, socket: SocketSpec, lampOn: Bool) {
    bulbNode.childNodes.forEach { $0.removeFromParentNode() }
    let mat = SCNMaterial()
    mat.lightingModel = .lambert
    mat.diffuse.contents = UIColor(hex: 0xF6D79A)
    mat.emission.contents = UIColor(hex: 0xE8A33D)
    mat.emission.intensity = lampOn ? 0.55 : 0.12
    mat.transparency = 0.55
    mat.transparencyMode = .dualLayer

    let plate = LampSpec.plate
    let r = b.diameter / 2, rz = r * b.stretch, cz = plate + b.top - rz
    let sphere = SCNSphere(radius: CGFloat(r))
    sphere.segmentCount = 36
    sphere.materials = [mat]
    let glass = SCNNode(geometry: sphere)
    glass.position = SCNVector3(0, 0, Float(cz))
    glass.scale = SCNVector3(1, 1, Float(b.stretch))
    bulbNode.addChildNode(glass)

    let neckFrom = plate + socket.top
    let neckH = max(4, cz - neckFrom)
    let cone = SCNCone(topRadius: CGFloat(b.neck), bottomRadius: CGFloat(socket.base), height: CGFloat(neckH))
    cone.radialSegmentCount = 32
    cone.materials = [mat]
    let neck = SCNNode(geometry: cone)
    neck.eulerAngles.x = .pi / 2   // cone's Y (top = neck) becomes printer Z
    neck.position = SCNVector3(0, 0, Float(neckFrom + neckH / 2))
    bulbNode.addChildNode(neck)

    bulbLight.position = SCNVector3(0, 0, Float(cz))
    bulbLight.light?.intensity = lampOn ? 1100 : 0
  }

  /// Bed grid: lines every 20 mm across the bed, a little below z = 0 so the plate covers it.
  private func buildBed(_ bed: PrinterBed, dark: Bool) {
    var pts: [Vec3] = []
    let hx = bed.x / 2, hy = bed.y / 2, z = -0.3
    var x = -hx
    while x <= hx + 0.01 { pts.append(Vec3(x, -hy, z)); pts.append(Vec3(x, hy, z)); x += 20 }
    if abs(x - 20 - hx) > 0.01 { pts.append(Vec3(hx, -hy, z)); pts.append(Vec3(hx, hy, z)) }
    var y = -hy
    while y <= hy + 0.01 { pts.append(Vec3(-hx, y, z)); pts.append(Vec3(hx, y, z)); y += 20 }
    if abs(y - 20 - hy) > 0.01 { pts.append(Vec3(-hx, hy, z)); pts.append(Vec3(hx, hy, z)) }
    let g = Self.lineGeometry(pts)
    let mat = SCNMaterial()
    mat.lightingModel = .constant
    mat.diffuse.contents = UIColor(hex: dark ? 0xA8AFB7 : 0x4A525C)
    mat.transparency = 0.35
    g.materials = [mat]
    bedNode.geometry = g
  }
}

/// The preview pane: graph paper, the 3D view and its two buttons.
struct PreviewPane: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    ZStack(alignment: .bottomTrailing) {
      GraphPaper().ignoresSafeArea()
      ShadePreview(report: app.lampReport, dark: scheme == .dark, lampOn: app.lampOn, recenter: app.recenter)
      HStack(spacing: 10) {
        Text("Drag to turn, pinch to zoom")
          .font(.caption)
          .foregroundStyle(Theme.muted)
          .accessibilityHidden(true)
        Spacer()
        RoundButton(symbol: app.lampOn ? "lightbulb.fill" : "lightbulb",
                    label: app.lampOn ? "Turn the bulb off" : "Turn the bulb on") { app.lampOn.toggle() }
        RoundButton(symbol: "scope", label: "Reset the view") { app.recenter += 1 }
      }
      .padding(12)
    }
  }
}

struct RoundButton: View {
  let symbol: String
  let label: String
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .semibold))
        .frame(width: 44, height: 44)
        .background(.regularMaterial, in: Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }
}
