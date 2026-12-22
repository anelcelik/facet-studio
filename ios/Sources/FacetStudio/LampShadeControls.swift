import FacetCore
import SwiftUI

/// The lamp shade's settings and figures, as sections of the side panel's list.
struct LampShadeSections: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    let d = app.lamp
    let r = app.lampReport

    Section {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
        ForEach(ShadeShape.allCases) { s in
          ShapeChip(shape: s, selected: d.shape == s) { app.updateLamp { $0.shape = s } }
        }
      }
      .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    } header: {
      HStack {
        Text("Shape")
        Spacer()
        Button { app.surprise() } label: {
          Label("Surprise me", systemImage: "dice")
            .font(.subheadline.weight(.semibold))
            .textCase(nil)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: app.surprises)
        .accessibilityHint("Picks a random shape, style, height and colour")
      }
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
      SliderRow(title: "Height", value: "\(r.heightText) · \(d.steppedStretch) %", number: Double(d.steppedStretch),
                range: Double(ShadeStyle.heightRange.lowerBound)...Double(ShadeStyle.heightRange.upperBound),
                step: Double(ShadeStyle.heightStep)) { v in
        app.updateLamp { $0.stretch = Int(v.rounded()) }
      }
      SliderRow(title: "Wall", value: r.wallText, number: d.steppedWall, range: LampSpec.wallRange, step: LampSpec.wallStep) { v in
        app.updateLamp { $0.wall = v }
      }
    } header: {
      Text("Size")
    } footer: {
      if tooSmall {
        Text("Your printer plate is too small for a lamp shade with the \(d.socket.shortName) socket. Try the E14 socket or a custom hole.")
          .foregroundStyle(Theme.warn)
      } else {
        Text("On your printer plate this shade can be \(sizes.lowerBound)–\(sizes.upperBound) mm across. Height 100 % is the shape as designed.")
      }
    }

    Section {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
        ForEach(Finish.allCases) { f in
          FinishChip(finish: f, selected: d.finish == f) { app.updateLamp { $0.finish = f } }
        }
      }
      .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
      StyleSliders()
    } header: {
      Text("Style")
    } footer: {
      Text(styleNote(d.finish))
    }

    if d.isLowPoly {
      Section {
        SliderRow(title: "Ribs", value: r.ribsText, number: Double(d.steppedRibs),
                  range: Double(ShadeStyle.ribsRange.lowerBound)...Double(ShadeStyle.ribsRange.upperBound),
                  step: Double(ShadeStyle.ribsStep)) { v in
          app.updateLamp { $0.ribs = Int(v.rounded()) }
        }
        SliderRow(title: "Waves", value: r.wavesText, number: Double(d.steppedWaves),
                  range: Double(ShadeStyle.wavesRange.lowerBound)...Double(ShadeStyle.wavesRange.upperBound),
                  step: Double(ShadeStyle.wavesStep)) { v in
          app.updateLamp { $0.waves = Int(v.rounded()) }
        }
        HStack(alignment: .bottom, spacing: 4) {
          SliderRow(title: "Crystal", value: r.crystalText, number: Double(d.steppedCrystal),
                    range: Double(ShadeStyle.crystalRange.lowerBound)...Double(ShadeStyle.crystalRange.upperBound),
                    step: Double(ShadeStyle.crystalStep)) { v in
            app.updateLamp { $0.crystal = Int(v.rounded()) }
          }
          Button { app.updateLamp { $0.seed = Int.random(in: 1...999_999) } } label: {
            Image(systemName: "dice")
              .font(.title3)
              .frame(width: 44, height: 44)
          }
          .buttonStyle(.borderless)
          .disabled(d.steppedCrystal == 0)
          .accessibilityLabel("New crystal pattern")
        }
      } header: {
        Text("Facet surface")
      } footer: {
        Text("Ribs puts a pointed rib at every corner. Waves folds every other row in, like an accordion. Crystal dents the facets at random: the dice gives a new pattern. All three can make steeper faces, so check the overhang under Details.")
      }
    }

    Section {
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
    } header: {
      Text("Socket and bulb")
    } footer: {
      VStack(alignment: .leading, spacing: 8) {
        if d.socket == .m10 {
          Text("For pendant sets and lamp bases with an M10 threaded tube: the tube goes through the small hole, a nut holds the shade, and the socket sits inside it.")
        }
        if let warning = r.bulbWarning {
          BulbWarning(text: warning)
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
        LabeledContent {
          HStack(spacing: 0) {
            Text(line.value)
              .monospacedDigit()
              .foregroundStyle(Theme.tone(line.tone))
              .multilineTextAlignment(.trailing)
            if let note = line.note {
              InfoButton(title: line.label, note: note)
                .padding(.trailing, -12)
            }
          }
        } label: {
          Text(line.label)
        }
      }
    }
    .id("details")

    Section("Printing and mounting") {
      if d.socket == .m10 {
        Text("Mount: slide the shade over the M10 threaded tube of your pendant set or lamp base and tighten the nut on the plate. Screw the socket on inside the shade, then pop the bulb in through the open end.")
      } else {
        Text("Mount: push the socket's threaded sleeve up through the hole in the bottom plate, then screw the shade ring on from inside. Pop the bulb in through the top.")
      }
      Text("Print it plate-down. Up to about 45° prints clean; past that, add tree supports. Use an LED bulb.")
    }
    .font(.subheadline)
    .foregroundStyle(.secondary)
  }

  private func socketText(_ k: SocketKind, _ d: LampShade) -> String {
    switch k {
    case .e27: "E27 big (Ø 41 mm hole)"
    case .e14: "E14 small (Ø 29 mm hole)"
    case .m10: "Pendant cord, M10 (Ø 10.5 mm hole)"
    case .custom: "Custom hole"
    }
  }

  private func holeText(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
  }
}

/// Title and value on one line, slider below (as on the web page). The thumb follows the
/// finger smoothly and the design gets the value snapped to `step`. (iOS's own stepped slider
/// taps the phone on every step, 150 times across the Size slider, so the steps are done
/// here.) Only sliders with a few clear stops (`detents`) give a light tick at each one.
private func styleNote(_ f: Finish) -> String {
  switch f {
  case .lowPoly: "Flat facets. Poly is how many: 1 is chunky, 6 is the roundest. Diamonds turns every other row; Panels lines them up. Twist turns each row a little further, like a spiral."
  case .smooth: "Round and smooth, like a classic lamp shade."
  case .fluted: "Grooves run straight up the shade. Depth is how far they go in."
  case .spiral: "Grooves wind around the shade. Turn is how far they wind from bottom to top: more turn and depth lean the grooves, so check the overhang under Details."
  case .ripple: "Soft waves around the shade. More ripples or depth make them steeper, so check the overhang under Details."
  case .knurled: "Little diamonds pressed in all over. Diamonds is how many go around."
  }
}

/// The settings of the chosen style.
private struct StyleSliders: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    let d = app.lamp
    let r = app.lampReport
    switch d.finish {
    case .lowPoly:
      SliderRow(title: "Poly", value: r.polyText, number: Double(d.poly), range: 1...Double(Level.all.count), step: 1,
                detents: true) { v in
        app.updateLamp { $0.poly = Int(v.rounded()) }
      }
      LabeledContent("Pattern") {
        Picker("Pattern", selection: Binding(get: { d.pattern }, set: { p in app.updateLamp { $0.pattern = p } })) {
          ForEach(FacetPattern.allCases) { p in Text(p.label).tag(p) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: 230)
      }
      SliderRow(title: "Twist", value: r.twistText, number: Double(d.steppedTwist),
                range: Double(ShadeStyle.twistRange.lowerBound)...Double(ShadeStyle.twistRange.upperBound),
                step: Double(ShadeStyle.twistStep)) { v in
        app.updateLamp { $0.twist = Int(v.rounded()) }
      }
    case .smooth:
      EmptyView()
    case .fluted, .spiral, .knurled:
      SliderRow(title: d.finish == .knurled ? "Diamonds" : "Grooves", value: r.groovesText, number: Double(d.steppedGrooves),
                range: Double(ShadeStyle.groovesRange.lowerBound)...Double(ShadeStyle.groovesRange.upperBound), step: 1) { v in
        app.updateLamp { $0.grooves = Int(v.rounded()) }
      }
      depth
      if d.finish == .spiral {
        SliderRow(title: "Turn", value: r.spinText, number: Double(d.steppedSpin),
                  range: Double(ShadeStyle.spinRange.lowerBound)...Double(ShadeStyle.spinRange.upperBound),
                  step: Double(ShadeStyle.spinStep)) { v in
          app.updateLamp { $0.spin = Int(v.rounded()) }
        }
      }
    case .ripple:
      SliderRow(title: "Ripples", value: r.ripplesText, number: Double(d.steppedRipples),
                range: Double(ShadeStyle.ripplesRange.lowerBound)...Double(ShadeStyle.ripplesRange.upperBound), step: 1) { v in
        app.updateLamp { $0.ripples = Int(v.rounded()) }
      }
      depth
    }
  }

  private var depth: some View {
    let d = app.lamp
    return SliderRow(title: "Depth", value: app.lampReport.depthText, number: Double(d.steppedDepth),
                     range: Double(ShadeStyle.depthRange.lowerBound)...Double(ShadeStyle.depthRange.upperBound), step: 1) { v in
      app.updateLamp { $0.depth = Int(v.rounded()) }
    }
  }
}

struct FinishChip: View {
  let finish: Finish
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(spacing: 4) {
        FinishIcon(finish: finish)
          .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
          .frame(width: 22, height: 26)
        Text(finish.label)
          .font(.caption.weight(.medium))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .frame(maxWidth: .infinity, minHeight: 58)
      .foregroundStyle(selected ? Color(uiColor: .systemBackground) : .primary)
      .background(selected ? Color.primary : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(selected ? Color.primary : Color(uiColor: .separator)))
      .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(finish.label)
    .accessibilityHint(finish.blurb)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct SliderRow: View {
  let title: String
  let value: String
  let number: Double
  let range: ClosedRange<Double>
  let step: Double
  var detents = false
  let set: (Double) -> Void

  @State private var drag: Double?

  private func clamp(_ v: Double) -> Double { min(range.upperBound, max(range.lowerBound, v)) }
  private func snap(_ v: Double) -> Double {
    range.lowerBound + ((clamp(v) - range.lowerBound) / step).rounded() * step
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .firstTextBaseline) {
        Text(title).fontWeight(.semibold)
        Spacer()
        Text(value).monospacedDigit().foregroundStyle(.secondary)
      }
      Slider(value: Binding(get: { drag ?? clamp(number) },
                            set: { v in
                              drag = v
                              let s = snap(v)
                              if abs(s - number) > step / 1000 { set(s) }
                            }),
             in: range,
             onEditingChanged: { editing in if !editing { drag = nil } })
        .sensoryFeedback(.selection, trigger: snap(drag ?? number)) { _, _ in detents && drag != nil }
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
    .padding(.vertical, 2)
  }
}

/// The bulb warning under the bulb picker, with the ways to fix it.
private struct BulbWarning: View {
  @Environment(AppModel.self) private var app
  let text: String

  var body: some View {
    let fixes = app.bulbFixes
    VStack(alignment: .leading, spacing: 8) {
      Label(text, systemImage: "exclamationmark.triangle.fill")
        .foregroundStyle(Theme.warn)
      HStack(spacing: 8) {
        if let size = fixes.size {
          Button("Make it Ø \(size) mm") { app.updateLamp { $0.diameter = size } }
        }
        if let bulb = fixes.bulb {
          Button("Use \(bulb.code)") { app.updateLamp { $0.bulb = bulb } }
        }
      }
      .buttonStyle(.bordered)
      .controlSize(.small)
      .textCase(nil)
      if fixes.size == nil && fixes.bulb == nil {
        Text("No size fits this bulb on your printer plate. Pick a smaller bulb.")
      }
    }
    .padding(.top, 4)
  }
}

struct ShapeChip: View {
  let shape: ShadeShape
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(spacing: 4) {
        ShapeIcon(shape: shape)
          .stroke(style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
          .frame(width: 24, height: 26)
        Text(shape.label)
          .font(.caption.weight(.medium))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .frame(maxWidth: .infinity, minHeight: 62)
      .foregroundStyle(selected ? Color(uiColor: .systemBackground) : .primary)
      .background(selected ? Color.primary : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(selected ? Color.primary : Color(uiColor: .separator)))
      .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(shape.label)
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
