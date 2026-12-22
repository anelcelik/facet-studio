import FacetCore
import SwiftUI

/// The lamp shade's settings and figures, as sections of the side panel's list.
struct LampShadeSections: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    let d = app.lamp
    let r = app.lampReport

    Section {
      HStack(spacing: 8) {
        ForEach(ShadeShape.allCases) { s in
          ShapeChip(shape: s, selected: d.shape == s) { app.updateLamp { $0.shape = s } }
        }
      }
      .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    } header: {
      Text("Shape")
    }

    let sizes = d.sizeRange(for: app.bed)
    let tooSmall = d.printerTooSmall(app.bed)
    Section {
      Button { app.showPrinter = true } label: {
        LabeledContent {
          HStack(spacing: 6) {
            Text(app.bed.label).monospacedDigit()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
          }
        } label: {
          Label("Printer plate", systemImage: "printer")
        }
      }
      .foregroundStyle(.primary)
      .accessibilityHint("Change your printer's build plate size")

      SliderRow(title: "Size", value: r.sizeText, number: Double(d.diameter),
                range: Double(sizes.lowerBound)...Double(max(sizes.upperBound, sizes.lowerBound + 1)), step: 1) { v in
        app.updateLamp { $0.diameter = Int(v.rounded()) }
      }
      .disabled(sizes.lowerBound == sizes.upperBound)
      SliderRow(title: "Poly", value: r.polyText, number: Double(d.poly), range: 1...Double(Level.all.count), step: 1) { v in
        app.updateLamp { $0.poly = Int(v.rounded()) }
      }
      SliderRow(title: "Wall", value: r.wallText, number: d.steppedWall, range: LampSpec.wallRange, step: LampSpec.wallStep) { v in
        app.updateLamp { $0.wall = v }
      }
    } footer: {
      VStack(alignment: .leading, spacing: 6) {
        if tooSmall {
          Text("Your printer plate is too small for a lamp shade with the \(d.socket.shortName) socket. Try the E14 socket or a custom hole.")
            .foregroundStyle(Theme.warn)
        } else {
          Text("On your printer plate this shade can be \(sizes.lowerBound)–\(sizes.upperBound) mm across.")
        }
        Text("Poly is how many flat facets the shade has: 1 is chunky, 6 is the roundest.")
      }
    }

    Section("Socket and bulb") {
      Picker("Socket", selection: Binding(get: { d.socket }, set: { k in app.updateLamp { $0.socket = k } })) {
        ForEach(SocketKind.allCases) { k in
          Text(socketText(k, d)).tag(k)
        }
      }
      if d.socket == .custom {
        SliderRow(title: "Hole", value: "Ø " + holeText(d.steppedCustomHole) + " mm",
                  number: d.steppedCustomHole, range: LampSpec.customHoleRange.lowerBound...d.maxCustomHole, step: 0.5) { v in
          app.updateLamp { $0.customHole = v }
        }
      }
      Picker("Light bulb", selection: Binding(get: { d.bulb }, set: { b in app.updateLamp { $0.bulb = b } })) {
        ForEach(BulbKind.allCases) { b in
          Text("\(b.label), Ø \(Int(b.spec.diameter)) mm").tag(b)
        }
      }
    }

    Section {
      ColorSwatches(selected: d.color) { c in app.updateLamp { $0.color = c } }
        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    } header: {
      HStack {
        Text("Preview colour")
        Spacer()
        Text(d.color.label).textCase(nil)
      }
    } footer: {
      Text("Only for the preview: an STL file has no colour.")
    }

    Section("Details") {
      ForEach(r.lines(costText: app.costText(r.estimate))) { line in
        LabeledContent(line.label) {
          Text(line.value)
            .monospacedDigit()
            .foregroundStyle(Theme.tone(line.tone))
            .multilineTextAlignment(.trailing)
        }
      }
    }
    .id("details")

    Section("Printing and mounting") {
      Text("Mount: push the socket's threaded sleeve up through the hole in the bottom plate, then screw the shade ring on from inside. Pop the bulb in through the top.")
      Text("Print it plate-down. Up to about 45° prints clean; past that, add tree supports for the lowest row. Use an LED bulb.")
    }
    .font(.subheadline)
    .foregroundStyle(.secondary)
  }

  private func socketText(_ k: SocketKind, _ d: LampShade) -> String {
    switch k {
    case .e27: "E27 big (Ø 41 mm hole)"
    case .e14: "E14 small (Ø 29 mm hole)"
    case .custom: "Custom hole"
    }
  }

  private func holeText(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
  }
}

/// Title and value on one line, slider below (as on the web page).
struct SliderRow: View {
  let title: String
  let value: String
  let number: Double
  let range: ClosedRange<Double>
  let step: Double
  let set: (Double) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .firstTextBaseline) {
        Text(title).fontWeight(.semibold)
        Spacer()
        Text(value).monospacedDigit().foregroundStyle(.secondary)
      }
      Slider(value: Binding(get: { min(range.upperBound, max(range.lowerBound, number)) }, set: set),
             in: range, step: step)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
    .padding(.vertical, 2)
  }
}

struct ShapeChip: View {
  let shape: ShadeShape
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        ShapeIcon(shape: shape)
          .stroke(style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
          .frame(width: 15, height: 19)
        Text(shape.label).font(.subheadline.weight(.medium))
      }
      .frame(maxWidth: .infinity, minHeight: 44)
      .foregroundStyle(selected ? Color(uiColor: .systemBackground) : .primary)
      .background(selected ? Color.primary : Color.clear, in: Capsule())
      .overlay(Capsule().strokeBorder(selected ? Color.primary : Color(uiColor: .separator)))
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct ColorSwatches: View {
  let selected: ShadeColor
  let choose: (ShadeColor) -> Void
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 40, maximum: 48), spacing: 8)], spacing: 8) {
      ForEach(ShadeColor.allCases) { c in
        Button { choose(c) } label: {
          Circle()
            .fill(Color(hex: c.hex(dark: scheme == .dark)))
            .overlay(Circle().strokeBorder(Color(uiColor: .separator)))
            .padding(4)
            .overlay(Circle().strokeBorder(Color.primary, lineWidth: selected == c ? 2 : 0))
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(c.label)
        .accessibilityAddTraits(selected == c ? .isSelected : [])
      }
    }
  }
}
