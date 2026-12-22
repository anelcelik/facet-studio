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
    view.accessibilityLabel = "3D preview of the lamp shade and bulb on the printer bed. Drag to turn, pinch to zoom."
    context.coordinator.show(report: report, dark: dark, lampOn: lampOn, recenter: recenter)
  }
}

/// A bowl, container or box (and its lid) on the printer bed.
struct ModelPreview: UIViewRepresentable {
  let report: ContainerReport
  /// "bowl", "container" or "box", for VoiceOver.
  let name: String
  let color: ShadeColor
  let dark: Bool
  let recenter: Int

  func makeCoordinator() -> PreviewScene { PreviewScene() }

  func makeUIView(context: Context) -> SCNView { context.coordinator.view }

  func updateUIView(_ view: SCNView, context: Context) {
    view.accessibilityLabel = "3D preview of the \(name)" + (report.lid != nil ? " and its lid" : "")
      + " on the printer bed. Drag to turn, pinch to zoom."
    context.coordinator.show(model: report.plate, key: report.geometryKey, color: color, bed: report.bed, dark: dark,
                             recenter: recenter)
  }
}

@MainActor
final class PreviewScene {
  let view = SizedSCNView(frame: .zero, options: nil)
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
  private var shownRecenter = 0
  /// Size the camera is framed for, and the distance it was framed at.
  private var framedSpan = 0.0
  private var homeDistance = 0.0
  private var latest = (span: 0.0, height: 0.0)
  private var reframe: Task<Void, Never>?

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
    view.accessibilityLabel = "3D preview on the printer bed. Drag to turn, pinch to zoom."
    // A new size (first layout, rotation, split view): frame again for it, keeping the angle.
    view.onResize = { [weak self] in
      guard let self, self.framedSpan > 0 else { return }
      self.frame(animated: false, keepAngle: true)
    }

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

  /// The mesh and its look (colour, dark mode, glow), rebuilt only when they change.
  private func showMesh(_ m: ShadeModel, key: String, color: ShadeColor, dark: Bool, glow: Double) {
    if key != shownGeometry {
      shownGeometry = key
      shadeNode.geometry = LampParts.shadeGeometry(m)
      // Facet lines only for low-poly: on a smooth finish the shading shows the pattern.
      edgeNode.geometry = LampParts.lineGeometry(m.smooth ? [] : m.featureEdges())
      shownLook = nil
    }
    let look = "\(color.rawValue)-\(dark)-\(glow)"
    if look != shownLook {
      shownLook = look
      shadeNode.geometry?.materials = [LampParts.shadeMaterial(color, dark: dark, glow: glow)]
      let edges = SCNMaterial()
      edges.lightingModel = .constant
      edges.diffuse.contents = UIColor(hex: color.edgeHex(dark: dark))
      edges.transparency = 0.7
      edgeNode.geometry?.materials = [edges]
    }
  }

  /// A bowl, container or box: no bulb.
  func show(model m: ShadeModel, key: String, color: ShadeColor, bed: PrinterBed, dark: Bool, recenter: Int) {
    showMesh(m, key: key, color: color, dark: dark, glow: 0)
    if shownBulb != "none" {
      shownBulb = "none"
      bulbNode.childNodes.forEach { $0.removeFromParentNode() }
      bulbLight.light?.intensity = 0
    }
    if bed != shownBed || dark != shownDark {
      shownBed = bed
      shownDark = dark
      buildBed(bed, dark: dark)
    }
    follow(span: max(m.width, m.depth, m.height), height: m.height, recenter: recenter)
  }

  func show(report: LampShadeReport, dark: Bool, lampOn: Bool, recenter: Int) {
    let d = report.design
    let m = report.model
    // A lit shade glows a little, light filaments more than dark ones.
    showMesh(m, key: d.geometryKey, color: d.color, dark: dark, glow: lampOn ? 0.18 : 0)

    let warn = report.bulbProblem != nil
    let s = d.socketSpec
    let bulbKey = "\(d.bulb.rawValue)-\(s.top)-\(s.base)-\(s.drop)-\(lampOn)-\(warn)"
    if bulbKey != shownBulb {
      shownBulb = bulbKey
      bulbNode.childNodes.forEach { $0.removeFromParentNode() }
      bulbNode.addChildNode(LampParts.bulb(d.placedBulb, socket: s, lit: lampOn, warn: warn))
      bulbLight.position = SCNVector3(0, 0, Float(LampParts.bulbCentre(d.placedBulb)))
      bulbLight.light?.intensity = lampOn ? 1100 : 0
    }

    if report.bed != shownBed || dark != shownDark {
      shownBed = report.bed
      shownDark = dark
      buildBed(report.bed, dark: dark)
    }

    follow(span: max(Double(d.diameter), m.height), height: m.height, recenter: recenter)
  }

  /// The camera stays put while a slider moves, so the model visibly grows or shrinks on the
  /// plate; a moment after it stops, the view glides to the new size (keeping the user's angle).
  private func follow(span: Double, height: Double, recenter: Int) {
    latest = (span, height)
    if framedSpan == 0 {
      frame(animated: false, keepAngle: false)
    } else if recenter != shownRecenter {
      shownRecenter = recenter
      frame(animated: true, keepAngle: false)
    } else if abs(framedSpan - span) > 0.12 * framedSpan {
      reframe?.cancel()
      reframe = Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        self?.frame(animated: true, keepAngle: true)
      }
    }
  }

  private func frame(animated: Bool, keepAngle: Bool) {
    let (span, height) = latest
    // The camera's angle of view is measured top to bottom: in a preview narrower than it is
    // tall (iPad) it sees less across, so it steps back until wide models fit side to side.
    let size = view.bounds.size
    let aspect = size.width > 1 && size.height > 1 ? Double(size.width / size.height) : 1
    let dist = span * 2.6 * max(1, 0.9 / max(0.3, aspect))
    let target = SCNVector3(0, Float(height * 0.45), 0)
    var pos = SCNVector3(Float(dist * 0.62), Float(height * 0.9 + dist * 0.35), Float(dist * 0.72))
    let home = Double(simd_length(SIMD3(pos.x - target.x, pos.y - target.y, pos.z - target.z)))
    if keepAngle && homeDistance > 0 {
      let old = view.defaultCameraController.target
      let c = cameraNode.position
      let v = SIMD3(c.x - old.x, c.y - old.y, c.z - old.z)
      let len = simd_length(v)
      if len > 1 {
        let zoom = Double(len) / homeDistance   // keeps the user's pinch
        let u = v / len * Float(home * zoom)
        pos = SCNVector3(target.x + u.x, target.y + u.y, target.z + u.z)
      }
    }
    framedSpan = span
    homeDistance = home
    SCNTransaction.begin()
    SCNTransaction.animationDuration = animated ? 0.55 : 0
    SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    cameraNode.position = pos
    cameraNode.look(at: target)
    SCNTransaction.commit()
    view.defaultCameraController.target = target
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
    let g = LampParts.lineGeometry(pts)
    let mat = SCNMaterial()
    mat.lightingModel = .constant
    mat.diffuse.contents = UIColor(hex: dark ? 0xA8AFB7 : 0x4A525C)
    mat.transparency = 0.35
    g.materials = [mat]
    bedNode.geometry = g
  }
}

/// The preview pane: the printer plate on graph paper or a room, and the buttons over it.
struct PreviewPane: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var scheme
  @State private var hint = true

  var body: some View {
    let lamp = app.kind == .lampShade
    let inRoom = lamp && app.place != .printer
    ZStack(alignment: .bottom) {
      if let container = app.containerReport {
        GraphPaper().ignoresSafeArea()
        ModelPreview(report: container, name: app.kind.title.lowercased(), color: app.currentColor, dark: scheme == .dark, recenter: app.recenter)
      } else {
        switch app.place {
        case .printer:
          GraphPaper().ignoresSafeArea()
          ShadePreview(report: app.lampReport, dark: scheme == .dark, lampOn: app.lampOn, recenter: app.recenter)
        case .room(let room):
          Theme.paper.ignoresSafeArea()
          RoomPreview(room: room, report: app.lampReport, lampOn: app.lampOn, recenter: app.recenter)
        }
      }

      VStack(alignment: .leading, spacing: 8) {
        if app.bulbProblem { BulbBadge() }
        if inRoom { RoomNote() }
        if hint {
          Text(inRoom ? "Drag to look around, pinch to zoom" : lamp ? "Drag to turn, pinch to zoom · pick a room below" : "Drag to turn, pinch to zoom")
            .font(.caption)
            .foregroundStyle(Theme.muted)
            .transition(.opacity)
            .accessibilityHidden(true)
        }
        HStack(spacing: 10) {
          if lamp {
            PlaceBar()
            RoundButton(symbol: app.lampOn ? "lightbulb.fill" : "lightbulb",
                        label: inRoom ? (app.lampOn ? "Lamp off, daylight" : "Lamp on, evening")
                                      : (app.lampOn ? "Turn the bulb off" : "Turn the bulb on")) { app.lampOn.toggle() }
          } else {
            Spacer(minLength: 0)
          }
          RoundButton(symbol: "scope", label: "Reset the view") { app.recenter += 1 }
        }
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .task {
      try? await Task.sleep(for: .seconds(6))
      withAnimation(.easeOut(duration: 0.6)) { hint = false }
    }
  }
}

/// Where the shade is shown: the printer plate or one of the rooms, as named chips in a row
/// that scrolls, so the rooms are in sight.
private struct PlaceBar: View {
  @Environment(AppModel.self) private var app

  private var places: [(PreviewPlace, String, String)] {
    [(.printer, "Plate", "printer")] + RoomKind.allCases.map { (.room($0), $0.label, $0.symbol) }
  }

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        HStack(spacing: 6) {
          ForEach(places, id: \.1) { place, title, symbol in
            let on = app.place == place
            Button {
              withAnimation(.snappy) { app.place = place }
            } label: {
              Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .foregroundStyle(on ? Color(uiColor: .systemBackground) : .primary)
                .background(on ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.regularMaterial), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .id(title)
            .accessibilityLabel(place == .printer ? "On the printer plate" : title)
            .accessibilityAddTraits(on ? .isSelected : [])
          }
        }
        .padding(.vertical, 2)
      }
      .scrollIndicators(.hidden)
      .scrollClipDisabled(false)
      .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.9),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .leading, endPoint: .trailing))
      .onChange(of: app.place) { _, p in
        if let t = places.first(where: { $0.0 == p })?.1 { withAnimation { proxy.scrollTo(t, anchor: .center) } }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Show the shade")
  }
}

/// "Example only" under every room, with the full note behind ⓘ.
private struct RoomNote: View {
  var body: some View {
    HStack(spacing: 2) {
      Text(RoomKind.exampleShort)
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.leading, 12)
      InfoButton(title: "Example only", note: RoomKind.exampleNote)
    }
    .background(.regularMaterial, in: Capsule())
  }
}

/// Shown over the preview while the bulb doesn't fit; tap for the ways to fix it.
private struct BulbBadge: View {
  @Environment(AppModel.self) private var app
  @State private var open = false

  var body: some View {
    Button { open = true } label: {
      Label("Bulb too big", systemImage: "exclamationmark.triangle.fill")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.warn)
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(.regularMaterial, in: Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityHint("Shows ways to make the bulb fit")
    .confirmationDialog("Bulb too big", isPresented: $open, titleVisibility: .visible) {
      bulbFixButtons(app)
      Button("Keep It", role: .cancel) {}
    } message: {
      Text(app.lampReport.bulbWarning ?? "")
    }
  }
}

/// "Make the shade Ø 186 mm" and "Use the G45 mini globe bulb", when they exist.
@MainActor @ViewBuilder
func bulbFixButtons(_ app: AppModel) -> some View {
  let fixes = app.bulbFixes
  if let size = fixes.size {
    Button("Make the Shade Ø \(size) mm") { app.updateLamp { $0.diameter = size } }
  }
  if let bulb = fixes.bulb {
    Button("Use the \(bulb.label) Bulb") { app.updateLamp { $0.bulb = bulb } }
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

/// SCNView that says when its size changes, so the camera can be framed for the new shape.
final class SizedSCNView: SCNView {
  var onResize: (() -> Void)?
  private var lastSize = CGSize.zero

  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.size != lastSize else { return }
    lastSize = bounds.size
    onResize?()
  }
}
