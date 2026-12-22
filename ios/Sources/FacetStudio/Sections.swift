import FacetCore
import SwiftUI

/// Sections every model shares: style, printer plate, colour, details, lid and stacking.

/// The style chips with the chosen style's sliders, and for low-poly the facet surface.
/// `update` changes the design (the model's own update function).
struct StyleSections<S: StyleSettings>: View {
  let d: S
  let diameter: Int
  /// "shade", "bowl", ... for the notes.
  let noun: String
  let polyText: String
  let update: ((inout S) -> Void) -> Void

  var body: some View {
    Section {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
        ForEach(Finish.allCases) { f in
          FinishChip(finish: f, selected: d.finish == f) { update { $0.finish = f } }
        }
      }
      .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
      sliders
    } header: {
      Text("Style")
    } footer: {
      Text(note)
    }

    if d.isLowPoly {
      Section {
        SliderRow(title: "Ribs", value: d.ribsText, number: Double(d.steppedRibs),
                  range: Double(ShadeStyle.ribsRange.lowerBound)...Double(ShadeStyle.ribsRange.upperBound),
                  step: Double(ShadeStyle.ribsStep)) { v in
          update { $0.ribs = Int(v.rounded()) }
        }
        SliderRow(title: "Waves", value: d.wavesText, number: Double(d.steppedWaves),
                  range: Double(ShadeStyle.wavesRange.lowerBound)...Double(ShadeStyle.wavesRange.upperBound),
                  step: Double(ShadeStyle.wavesStep)) { v in
          update { $0.waves = Int(v.rounded()) }
        }
        HStack(alignment: .bottom, spacing: 4) {
          SliderRow(title: "Crystal", value: d.crystalText, number: Double(d.steppedCrystal),
                    range: Double(ShadeStyle.crystalRange.lowerBound)...Double(ShadeStyle.crystalRange.upperBound),
                    step: Double(ShadeStyle.crystalStep)) { v in
            update { $0.crystal = Int(v.rounded()) }
          }
          Button { update { $0.seed = Int.random(in: 1...999_999) } } label: {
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
  }

  private var note: String {
    switch d.finish {
    case .lowPoly: "Flat facets. Poly is how many: 1 is chunky, 6 is the roundest. Diamonds turns every other row; Panels lines them up. Twist turns each row a little further, like a spiral."
    case .smooth: "Round and smooth."
    case .fluted: "Grooves run straight up the \(noun). Depth is how far they go in."
    case .spiral: "Grooves wind around the \(noun). Turn is how far they wind from bottom to top: more turn and depth lean the grooves, so check the overhang under Details."
    case .ripple: "Soft waves around the \(noun). More ripples or depth make them steeper, so check the overhang under Details."
    case .knurled: "Little diamonds pressed in all over. Diamonds is how many go around."
    }
  }

  @ViewBuilder private var sliders: some View {
    switch d.finish {
    case .lowPoly:
      SliderRow(title: "Poly", value: polyText, number: Double(d.poly), range: 1...Double(Level.all.count), step: 1,
                detents: true) { v in
        update { $0.poly = Int(v.rounded()) }
      }
      LabeledContent("Pattern") {
        Picker("Pattern", selection: Binding(get: { d.pattern }, set: { p in update { $0.pattern = p } })) {
          ForEach(FacetPattern.allCases) { p in Text(p.label).tag(p) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: 230)
      }
      SliderRow(title: "Twist", value: d.twistText, number: Double(d.steppedTwist),
                range: Double(ShadeStyle.twistRange.lowerBound)...Double(ShadeStyle.twistRange.upperBound),
                step: Double(ShadeStyle.twistStep)) { v in
        update { $0.twist = Int(v.rounded()) }
      }
    case .smooth:
      EmptyView()
    case .fluted, .spiral, .knurled:
      SliderRow(title: d.finish == .knurled ? "Diamonds" : "Grooves", value: d.groovesText, number: Double(d.steppedGrooves),
                range: Double(ShadeStyle.groovesRange.lowerBound)...Double(ShadeStyle.groovesRange.upperBound), step: 1) { v in
        update { $0.grooves = Int(v.rounded()) }
      }
      depth
      if d.finish == .spiral {
        SliderRow(title: "Turn", value: d.spinText, number: Double(d.steppedSpin),
                  range: Double(ShadeStyle.spinRange.lowerBound)...Double(ShadeStyle.spinRange.upperBound),
                  step: Double(ShadeStyle.spinStep)) { v in
          update { $0.spin = Int(v.rounded()) }
        }
      }
    case .ripple:
      SliderRow(title: "Ripples", value: d.ripplesText, number: Double(d.steppedRipples),
                range: Double(ShadeStyle.ripplesRange.lowerBound)...Double(ShadeStyle.ripplesRange.upperBound), step: 1) { v in
        update { $0.ripples = Int(v.rounded()) }
      }
      depth
    }
  }

  private var depth: some View {
    SliderRow(title: "Depth", value: d.depthText(diameter: diameter), number: Double(d.steppedDepth),
              range: Double(ShadeStyle.depthRange.lowerBound)...Double(ShadeStyle.depthRange.upperBound), step: 1) { v in
      update { $0.depth = Int(v.rounded()) }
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
      .chipStyle(selected: selected)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(finish.label)
    .accessibilityHint(finish.blurb)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

extension View {
  /// The look of the shape and style chips.
  func chipStyle(selected: Bool) -> some View {
    frame(maxWidth: .infinity, minHeight: 58)
      .foregroundStyle(selected ? Color(uiColor: .systemBackground) : .primary)
      .background(selected ? Color.primary : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(selected ? Color.primary : Color(uiColor: .separator)))
      .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
  }
}

/// "Printer plate  220 × 220 × 250 >" — opens the plate sheet.
struct PlateRow: View {
  @Environment(AppModel.self) private var app

  var body: some View {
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
  }
}

struct ColorSection: View {
  let color: ShadeColor
  let choose: (ShadeColor) -> Void

  var body: some View {
    Section {
      ColorSwatches(selected: color, choose: choose)
        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    } header: {
      HStack {
        Text("Preview colour")
        Spacer()
        Text(color.label).textCase(nil)
      }
    } footer: {
      Text("Only for the preview: an STL file has no colour.")
    }
  }
}

struct DetailsSection: View {
  let lines: [DetailLine]

  var body: some View {
    Section("Details") {
      ForEach(lines) { line in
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
  }
}

/// Lid and stacking switches. `nests`: the shape already stacks inside another, so the
/// Stackable switch would do nothing and isn't shown.
struct LidStackSection: View {
  let noun: String
  let lid: Bool
  let stackable: Bool
  var nests = false
  /// Containers: the lid pushes on (false) or screws on (true). Nil: no choice (bowls, boxes).
  var screw: Bool? = nil
  var setScrew: (Bool) -> Void = { _ in }
  let setLid: (Bool) -> Void
  let setStackable: (Bool) -> Void

  private var screws: Bool { lid && screw == true }

  var body: some View {
    Section {
      Toggle(isOn: Binding(get: { lid }, set: setLid)) { Label("Lid", systemImage: "square.3.layers.3d.top.filled") }
      if lid, let screw {
        LabeledContent("Lid type") {
          Picker("Lid type", selection: Binding(get: { screw }, set: setScrew)) {
            Text("Push-on").tag(false)
            Text("Screw").tag(true)
          }
          .pickerStyle(.segmented)
          .labelsHidden()
          .frame(maxWidth: 230)
        }
      }
      if !nests {
        Toggle(isOn: Binding(get: { stackable }, set: setStackable)) { Label("Stackable", systemImage: "square.stack.3d.up") }
      }
    } header: {
      Text("Lid and stacking")
    } footer: {
      VStack(alignment: .leading, spacing: 6) {
        if screws {
          Text("A round cap screws onto a thread at the top, like a jar. It prints upside down next to the \(noun), no supports.")
        } else if lid {
          Text("The lid prints upside down next to the \(noun), no supports. Its plug fits inside the rim.")
        }
        if nests {
          Text("This \(noun) already stacks inside another: its base is narrower than its \(screws ? "neck" : "rim").")
        } else if stackable {
          Text(screws ? "A stepped foot fits into the neck of the one below. With the cap on, they stand on the cap."
                      : "A stepped foot fits into the rim of the one below. With a lid on, they stand on the lid.")
        }
      }
    }
  }
}
