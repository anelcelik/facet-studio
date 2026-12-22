import FacetCore
import SceneKit
import UIKit

/// SceneKit pieces shared by the printer preview and the rooms. All in printer coordinates
/// (millimetres, Z up, plate on z = 0); the caller turns them the right way up.
@MainActor
enum LampParts {
  /// Warm light of a lit bulb.
  static let bulbGlow = UIColor(hex: 0xFFB55C)

  /// Flat-shaded triangles, so every facet shows; smooth shading for the finely meshed finishes.
  static func shadeGeometry(_ m: ShadeModel) -> SCNGeometry {
    let (pos, nor) = m.smooth ? m.smoothShaded() : m.flatShaded()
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

  static func lineGeometry(_ pts: [Vec3]) -> SCNGeometry {
    let vs = SCNGeometrySource(vertices: pts.map { SCNVector3(Float($0.x), Float($0.y), Float($0.z)) })
    let el = SCNGeometryElement(indices: (0..<UInt32(pts.count)).map { $0 }, primitiveType: .line)
    return SCNGeometry(sources: [vs], elements: [el])
  }

  /// The shade's plastic. `glow` 0...1: how much a lit bulb shines through it (light colours
  /// let more light through than dark ones).
  static func shadeMaterial(_ color: ShadeColor, dark: Bool, glow: Double) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .lambert
    m.diffuse.contents = UIColor(hex: color.hex(dark: dark))
    m.isDoubleSided = true
    if glow > 0 {
      m.emission.contents = bulbGlow
      m.emission.intensity = CGFloat(glow * (0.25 + 0.75 * luminance(color.hex(dark: dark))))
    }
    return m
  }

  static func luminance(_ c: UInt32) -> Double {
    (0.2126 * Double((c >> 16) & 0xFF) + 0.7152 * Double((c >> 8) & 0xFF) + 0.0722 * Double(c & 0xFF)) / 255
  }

  /// The bulb's glass and neck as it sits in the socket. A bulb that doesn't fit is tinted red.
  static func bulb(_ b: BulbSpec, socket: SocketSpec, lit: Bool, warn: Bool) -> SCNNode {
    let node = SCNNode()
    let mat = SCNMaterial()
    mat.lightingModel = .lambert
    mat.diffuse.contents = UIColor(hex: warn ? 0xF2A08F : 0xF6D79A)
    mat.emission.contents = UIColor(hex: warn ? 0xE0533D : 0xE8A33D)
    mat.emission.intensity = lit ? 0.55 : (warn ? 0.35 : 0.12)
    mat.transparency = 0.55
    mat.transparencyMode = .dualLayer

    let plate = LampSpec.plate
    if socket.top > 30 {
      // M10 hole: the whole socket hangs inside the shade.
      node.addChildNode(rod(radius: 20, from: plate, to: plate + socket.top, color: 0xEDEAE3))
    }
    let r = b.diameter / 2, rz = r * b.stretch, cz = plate + b.top - rz
    let sphere = SCNSphere(radius: CGFloat(r))
    sphere.segmentCount = 36
    sphere.materials = [mat]
    let glass = SCNNode(geometry: sphere)
    glass.position = SCNVector3(0, 0, Float(cz))
    glass.scale = SCNVector3(1, 1, Float(b.stretch))
    node.addChildNode(glass)

    let neckFrom = plate + socket.top
    let neckH = max(4, cz - neckFrom)
    let cone = SCNCone(topRadius: CGFloat(b.neck), bottomRadius: CGFloat(socket.base), height: CGFloat(neckH))
    cone.radialSegmentCount = 32
    cone.materials = [mat]
    let neck = SCNNode(geometry: cone)
    neck.eulerAngles.x = .pi / 2   // the cone's Y (top = neck) becomes printer Z
    neck.position = SCNVector3(0, 0, Float(neckFrom + neckH / 2))
    node.addChildNode(neck)
    return node
  }

  /// Height of the bulb's centre above the bed.
  static func bulbCentre(_ b: BulbSpec) -> Double {
    LampSpec.plate + b.top - b.diameter / 2 * b.stretch
  }

  /// A cylinder along printer Z from `z0` to `z1`.
  static func rod(radius: Double, from z0: Double, to z1: Double, color: UInt32, segments: Int = 24) -> SCNNode {
    let c = SCNCylinder(radius: CGFloat(radius), height: CGFloat(abs(z1 - z0)))
    c.radialSegmentCount = segments
    c.materials = [plain(color)]
    let n = SCNNode(geometry: c)
    n.eulerAngles.x = .pi / 2
    n.position = SCNVector3(0, 0, Float((z0 + z1) / 2))
    return n
  }

  static func plain(_ hex: UInt32) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .lambert
    m.diffuse.contents = UIColor(hex: hex)
    return m
  }
}
