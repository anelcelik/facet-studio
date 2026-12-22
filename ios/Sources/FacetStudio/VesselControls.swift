import FacetCore
import SwiftUI

/// A bowl's or a container's settings and figures.
struct VesselSections: View {
  @Environment(AppModel.self) private var app
  let kind: VesselKind

  var body: some View {
    let d = app.vessel(kind)
    let noun = kind.label.lowercased()
    let report = app.containerReport

    Section {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
        ForEach(VesselShape.shapes(for: kind)) { s in
          Button { app.updateVessel(kind) { $0.shape = s } } label: {
            VStack(spacing: 4) {
              VesselShapeIcon(shape: s)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                .frame(width: 26, height: 24)
              Text(s.label)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
            .chipStyle(selected: d.shape == s)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(s.label)
          .accessibilityAddTraits(d.shape == s ? .isSelected : [])
        }
      }
      .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    } header: {
      SurpriseHeader(title: "Shape")
    }

    let sizes = app.sizeRange(d)
    let heights = d.heightRange(for: app.bed)
    Section {
      PlateRow()
      SliderRow(title: "Size", value: "Ø \(d.diameter) mm", number: Double(d.diameter),
                range: Double(sizes.lowerBound)...Double(max(sizes.upperBound, sizes.lowerBound + 1)), step: 1) { v in
        app.updateVessel(kind) { $0.diameter = Int(v.rounded()) }
      }
      .disabled(sizes.lowerBound == sizes.upperBound)
      SliderRow(title: "Height", value: "\(d.height) mm", number: Double(d.height),
                range: Double(heights.lowerBound)...Double(max(heights.upperBound, heights.lowerBound + 1)), step: 1) { v in
        app.updateVessel(kind) { $0.height = Int(v.rounded()) }
      }
      SliderRow(title: "Wall", value: wallText(d.steppedWall), number: d.steppedWall,
                range: LampSpec.wallRange, step: LampSpec.wallStep) { v in
        app.updateVessel(kind) { $0.wall = v }
      }
    } header: {
      Text("Size")
    } footer: {
      Text("Size is the widest point outside. On your printer plate this \(noun) can be up to \(sizes.upperBound) mm across and \(heights.upperBound) mm high.")
    }

    StyleSections(d: d, diameter: d.diameter, noun: noun, polyText: d.polyText) { change in
      app.updateVessel(kind, change)
    }

    LidStackSection(noun: noun, lid: d.lid, stackable: d.stackable, nests: report?.stacking == .nests,
                    screw: kind == .container ? d.screw : nil,
                    setScrew: { v in app.updateVessel(kind) { $0.screw = v } },
                    setLid: { v in app.updateVessel(kind) { $0.lid = v } },
                    setStackable: { v in app.updateVessel(kind) { $0.stackable = v } })

    ColorSection(color: d.color) { c in app.updateVessel(kind) { $0.color = c } }
    if let r = report {
      DetailsSection(lines: r.lines(costText: app.costText(r.estimate)))
    }
    PrintingSection(noun: noun)
  }
}

/// A box's settings and figures.
struct BoxSections: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    let d = app.box
    let sides = d.sideLimit(app.bed)
    let top = d.heightLimit(app.bed)
    Section {
      PlateRow()
      SliderRow(title: "Width", value: "\(d.width) mm", number: Double(d.width),
                range: Double(BoxDesign.sideRange.lowerBound)...Double(max(sides.width, BoxDesign.sideRange.lowerBound + 1)), step: 1) { v in
        app.updateBox { $0.width = Int(v.rounded()) }
      }
      SliderRow(title: "Depth", value: "\(d.depth) mm", number: Double(d.depth),
                range: Double(BoxDesign.sideRange.lowerBound)...Double(max(sides.depth, BoxDesign.sideRange.lowerBound + 1)), step: 1) { v in
        app.updateBox { $0.depth = Int(v.rounded()) }
      }
      SliderRow(title: "Height", value: "\(d.height) mm", number: Double(d.height),
                range: Double(BoxDesign.heightRange.lowerBound)...Double(max(top, BoxDesign.heightRange.lowerBound + 1)), step: 1) { v in
        app.updateBox { $0.height = Int(v.rounded()) }
      }
      SliderRow(title: "Corners", value: "\(d.corner) mm round", number: Double(d.corner),
                range: Double(BoxDesign.cornerRange.lowerBound)...Double(BoxDesign.cornerRange.upperBound), step: 1) { v in
        app.updateBox { $0.corner = Int(v.rounded()) }
      }
      SliderRow(title: "Wall", value: wallText(d.steppedWall), number: d.steppedWall,
                range: LampSpec.wallRange, step: LampSpec.wallStep) { v in
        app.updateBox { $0.wall = v }
      }
    } header: {
      SurpriseHeader(title: "Size")
    } footer: {
      Text("Outside sizes. On your printer plate the box can be up to \(sides.width) × \(sides.depth) mm and \(top) mm high. Corners stay at least a little round so the walls print cleanly.")
    }

    LidStackSection(noun: "box", lid: d.lid, stackable: d.stackable,
                    setLid: { v in app.updateBox { $0.lid = v } },
                    setStackable: { v in app.updateBox { $0.stackable = v } })

    ColorSection(color: d.color) { c in app.updateBox { $0.color = c } }
    if let r = app.containerReport {
      DetailsSection(lines: r.lines(costText: app.costText(r.estimate)))
    }
    PrintingSection(noun: "box")
  }
}

/// Section header with the "Surprise me" dice.
struct SurpriseHeader: View {
  @Environment(AppModel.self) private var app
  let title: String

  var body: some View {
    HStack {
      Text(title)
      Spacer()
      Button { app.surprise() } label: {
        Label("Surprise me", systemImage: "dice")
          .font(.subheadline.weight(.semibold))
          .textCase(nil)
      }
      .sensoryFeedback(.impact(weight: .light), trigger: app.surprises)
      .accessibilityHint("Picks a random shape, style and colour")
    }
  }
}

private struct PrintingSection: View {
  let noun: String

  var body: some View {
    Section("Printing") {
      Text("Print it standing on its base, no supports. Up to about 45° prints clean; past that, add tree supports.")
      Text("For food: printed parts have tiny gaps where food can stick. Use a food-safe filament, or keep it for dry things like fruit, keys or sweets in wrappers.")
    }
    .font(.subheadline)
    .foregroundStyle(.secondary)
  }
}

private func wallText(_ w: Double) -> String {
  String(format: "%.1f mm", w) + " (~\(Int((w / 0.45).rounded())) perimeters)"
}

/// A bowl's or container's outline for its chip.
struct VesselShapeIcon: Shape {
  let shape: VesselShape
  func path(in rect: CGRect) -> Path {
    let h = shape.kind == .bowl ? rect.height * 0.62 : rect.height * 0.95
    let base = rect.midY + h / 2
    let half = rect.width / 2
    var p = Path()
    let n = 16
    for i in 0...n {
      let u = Double(i) / Double(n)
      let pt = CGPoint(x: rect.midX + half * shape.radius(u), y: base - h * u)
      if i == 0 { p.move(to: CGPoint(x: rect.midX - half * shape.radius(0), y: base)); p.addLine(to: pt) } else { p.addLine(to: pt) }
    }
    p.move(to: CGPoint(x: rect.midX - half * shape.radius(0), y: base))
    for i in 0...n {
      let u = Double(i) / Double(n)
      p.addLine(to: CGPoint(x: rect.midX - half * shape.radius(u), y: base - h * u))
    }
    return p
  }
}
