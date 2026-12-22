import FacetCore
import SwiftUI
import UIKit

/// Colours and type, taken from the web page: amber accent, graph-paper background,
/// hand-written title (Caveat Bold, SIL Open Font License, bundled).
enum Theme {
  static let amber = Color(hex: 0xE8A33D)
  static let amberInk = Color(hex: 0x1E2228)
  /// Amber dark enough for text and controls on white (contrast ≥ 4.5:1); the app's tint.
  static let accentText = Color(light: 0x9A5B00, dark: 0xF0B24E)
  static let ok = Color(light: 0x2F6B3A, dark: 0x7CC489)
  static let warn = Color(light: 0x9A4A00, dark: 0xF2B46A)
  static let paper = Color(light: 0xF3F4F2, dark: 0x16181B)
  static let grid = Color(light: 0xE3E6E4, dark: 0x202328)
  static let muted = Color(light: 0x4A525C, dark: 0xA8AFB7)

  /// The app name and titles. Falls back to the rounded system font if the file is missing.
  static func title(_ size: CGFloat) -> Font {
    UIFont(name: "CaveatRoman-Bold", size: size) != nil
      ? .custom("CaveatRoman-Bold", size: size)
      : .system(size: size * 0.8, weight: .bold, design: .rounded)
  }

  static func tone(_ t: Tone) -> Color {
    switch t {
    case .ok: ok
    case .warn: warn
    case .plain: .secondary
    }
  }
}

extension Color {
  init(hex: UInt32, opacity: Double = 1) {
    self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255, opacity: opacity)
  }

  /// Different value in dark mode.
  init(light: UInt32, dark: UInt32) {
    self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
  }
}

extension UIColor {
  convenience init(hex: UInt32, alpha: CGFloat = 1) {
    self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
              blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
  }
}

/// 24-point graph paper behind the 3D preview, as on the web page.
struct GraphPaper: View {
  var body: some View {
    Canvas { ctx, size in
      var p = Path()
      let step: CGFloat = 24
      var x: CGFloat = 0
      while x <= size.width { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height)); x += step }
      var y: CGFloat = 0
      while y <= size.height { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)); y += step }
      ctx.stroke(p, with: .color(Theme.grid), lineWidth: 1)
    }
    .background(Theme.paper)
  }
}

/// A shape's outline as a low-poly silhouette, drawn from the same rings as the model, so
/// every shape gets its icon. Centred, keeping its proportions.
struct ShapeIcon: Shape {
  let shape: ShadeShape
  func path(in rect: CGRect) -> Path {
    let ring = shape.rings(4)
    let top = ring.map(\.z).max() ?? 1
    let k = min(rect.width / 2, rect.height / CGFloat(top))
    let base = rect.midY + CGFloat(top) * k / 2
    var p = Path()
    for (i, q) in ring.enumerated() {
      let pt = CGPoint(x: rect.midX + CGFloat(q.r) * k, y: base - CGFloat(q.z) * k)
      if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    for q in ring.reversed() {
      p.addLine(to: CGPoint(x: rect.midX - CGFloat(q.r) * k, y: base - CGFloat(q.z) * k))
    }
    p.closeSubpath()
    return p
  }
}

/// A little shade outline with the finish drawn on it, for the Style chips.
struct FinishIcon: Shape {
  let finish: Finish
  func path(in rect: CGRect) -> Path {
    let w = rect.width * 0.8, h = rect.height * 0.92
    let x0 = rect.midX - w / 2, x1 = rect.midX + w / 2, y0 = rect.midY - h / 2, y1 = rect.midY + h / 2
    var p = Path()
    switch finish {
    case .ripple:
      // Wavy sides.
      p.move(to: CGPoint(x: x0, y: y1))
      for i in 0...24 {
        let t = CGFloat(i) / 24
        p.addLine(to: CGPoint(x: x0 + w * 0.08 * (1 - cos(t * .pi * 6)) / 2, y: y1 - h * t))
      }
      for i in (0...24).reversed() {
        let t = CGFloat(i) / 24
        p.addLine(to: CGPoint(x: x1 - w * 0.08 * (1 - cos(t * .pi * 6)) / 2, y: y1 - h * t))
      }
      p.closeSubpath()
      return p
    case .lowPoly:
      let pts = [CGPoint(x: x0 + w * 0.2, y: y1), CGPoint(x: x0, y: y0 + h * 0.45), CGPoint(x: x0 + w * 0.25, y: y0),
                 CGPoint(x: x1 - w * 0.25, y: y0), CGPoint(x: x1, y: y0 + h * 0.45), CGPoint(x: x1 - w * 0.2, y: y1)]
      p.addLines(pts); p.closeSubpath()
      p.move(to: pts[1]); p.addLine(to: CGPoint(x: rect.midX, y: y0)); p.addLine(to: pts[4])
      p.addLine(to: CGPoint(x: rect.midX, y: y1)); p.addLine(to: pts[1])
      return p
    default:
      p.addRoundedRect(in: CGRect(x: x0, y: y0, width: w, height: h), cornerSize: CGSize(width: w * 0.22, height: w * 0.22))
    }
    switch finish {
    case .fluted:
      for k in 1...3 { let x = x0 + w * CGFloat(k) / 4; p.move(to: CGPoint(x: x, y: y0 + 2)); p.addLine(to: CGPoint(x: x, y: y1 - 2)) }
    case .spiral:
      for k in 0...2 {
        let x = x0 + w * (0.1 + 0.27 * CGFloat(k))
        p.move(to: CGPoint(x: x, y: y1 - 2)); p.addLine(to: CGPoint(x: x + w * 0.25, y: y0 + 2))
      }
    case .knurled:
      for k in 0...1 {
        let xa = x0 + w * (0.1 + 0.4 * CGFloat(k)), xb = xa + w * 0.4
        p.move(to: CGPoint(x: xa, y: y1 - 2)); p.addLine(to: CGPoint(x: xb, y: y0 + 2))
        p.move(to: CGPoint(x: xa, y: y0 + 2)); p.addLine(to: CGPoint(x: xb, y: y1 - 2))
      }
    default: break
    }
    return p
  }
}

/// ⓘ that opens a short note in a popover (also on iPhone).
struct InfoButton: View {
  let title: String
  let note: String
  @State private var open = false

  var body: some View {
    Button { open = true } label: {
      Image(systemName: "info.circle")
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.borderless)
    .foregroundStyle(Theme.accentText)
    .accessibilityLabel("About \(title.lowercased())")
    .popover(isPresented: $open) {
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.headline)
        Text(note).font(.subheadline).fixedSize(horizontal: false, vertical: true)
      }
      .padding(16)
      .frame(idealWidth: 320, maxWidth: 340, alignment: .leading)
      .presentationCompactAdaptation(.popover)
    }
  }
}
