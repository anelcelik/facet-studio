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

/// The little shape outlines on the shape chips (the web page's SVG icons, 18 × 22).
struct ShapeIcon: Shape {
  let shape: ShadeShape
  func path(in rect: CGRect) -> Path {
    let pts: [(CGFloat, CGFloat)]
    switch shape {
    case .globe: pts = [(5, 20), (2, 13), (4, 5), (9, 2), (14, 5), (16, 13), (13, 20)]
    case .egg: pts = [(5, 21), (2, 14), (3, 7), (7, 2), (11, 2), (15, 7), (16, 14), (13, 21)]
    case .barrel: pts = [(5, 21), (2, 15), (2, 8), (5, 2), (13, 2), (16, 8), (16, 15), (13, 21)]
    }
    let sx = rect.width / 18, sy = rect.height / 22
    var p = Path()
    for (i, q) in pts.enumerated() {
      let pt = CGPoint(x: rect.minX + q.0 * sx, y: rect.minY + q.1 * sy)
      if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return p
  }
}
