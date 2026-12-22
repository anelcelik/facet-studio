import FacetCore
import SwiftUI
import UIKit

/// The user's build plate: a common size or their own width × depth × height. Every model is
/// sized from it (the Size slider goes as big as fits). Shown at first launch, from the
/// "Printer plate" row above Size, and in Settings.
struct PrinterBedSections: View {
  @Environment(AppModel.self) private var app
  @State private var ownSize = false

  var body: some View {
    let bed = app.bed
    let isPreset = PrinterBed.presets.contains(bed)
    let showFields = ownSize || !isPreset
    Section {
      Picker("Plate size", selection: Binding<Int>(
        get: { showFields ? -1 : PrinterBed.presets.firstIndex(of: bed) ?? -1 },
        set: { i in
          if i >= 0 { ownSize = false; app.setBed(PrinterBed.presets[i]) } else { ownSize = true }
        })) {
        ForEach(PrinterBed.presets.indices, id: \.self) { i in
          Text(PrinterBed.presets[i].label).tag(i)
        }
        Text("My own size").tag(-1)
      }
      .pickerStyle(.inline)
      .labelsHidden()
    } header: {
      Text("Build plate (width × depth × height)")
    }

    if showFields {
      Section {
        SideField(title: "Width (X)", value: bed.x) { var b = app.bed; b.x = $0; app.setBed(b) }
        SideField(title: "Depth (Y)", value: bed.y) { var b = app.bed; b.y = $0; app.setBed(b) }
        SideField(title: "Height (Z)", value: bed.z) { var b = app.bed; b.z = $0; app.setBed(b) }
      } header: {
        Text("My printer")
      } footer: {
        Text("In millimetres, from \(Int(PrinterBed.sideRange.lowerBound)) to \(Int(PrinterBed.sideRange.upperBound)).")
      }
    }

    Section {
      EmptyView()
    } footer: {
      VStack(alignment: .leading, spacing: 6) {
        Text("Every model is sized to fit this plate, with 2.5 mm left on each side for a skirt or brim.")
        SizeHint()
      }
    }
  }
}

/// What the plate means for the current lamp shade, in plain numbers.
struct SizeHint: View {
  @Environment(AppModel.self) private var app
  var body: some View {
    switch app.kind {
    case .lampShade:
      let d = app.lamp
      if d.printerTooSmall(app.bed) {
        Text("This plate is too small for a lamp shade with the \(d.socket.shortName) socket. The E14 socket or a custom hole makes smaller shades possible.")
          .foregroundStyle(Theme.warn)
      } else {
        let r = d.sizeRange(for: app.bed)
        Text("Your \(d.shape.label.lowercased()) lamp shade can be \(r.lowerBound)–\(r.upperBound) mm across on it.")
      }
    case .bowl, .container:
      let d = app.vessel(app.kind == .bowl ? .bowl : .container)
      Text("Your \(d.kind.label.lowercased()) can be up to \(app.sizeRange(d).upperBound) mm across and \(d.heightRange(for: app.bed).upperBound) mm high on it.")
    case .box:
      let lim = app.box.sideLimit(app.bed)
      Text("Your box can be up to \(lim.width) × \(lim.depth) mm and \(app.box.heightLimit(app.bed)) mm high on it.")
    }
  }
}

/// The sheet: at first launch with a short welcome, later from the "Printer plate" row.
struct PrinterSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  let firstLaunch: Bool

  var body: some View {
    NavigationStack {
      Form {
        if firstLaunch {
          Section {
            VStack(alignment: .leading, spacing: 8) {
              Text("Welcome to Facet Studio").font(.title3.bold())
              Text("What size is your 3D printer's build plate? Every model is made to fit it. You can change it any time.")
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
          }
        }
        PrinterBedSections()
      }
      .navigationTitle("Your 3D printer")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button(firstLaunch ? "Continue" : "Done") { dismiss() }
        }
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("Done") { hideKeyboard() }
        }
      }
    }
    .tint(Theme.accentText)
  }
}

/// One side of the plate, typed in mm; applied when the field is left.
struct SideField: View {
  let title: String
  let value: Double
  let set: (Double) -> Void
  @State private var text = ""
  @FocusState private var focused: Bool

  var body: some View {
    HStack {
      Text(title)
      Spacer()
      TextField("mm", text: $text)
        .keyboardType(.numberPad)
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: 90)
        .focused($focused)
        .onSubmit(commit)
        .onChange(of: focused) { _, f in if !f { commit() } }
        .accessibilityLabel("\(title) in millimetres")
      Text("mm").foregroundStyle(.secondary)
    }
    .onAppear { text = String(Int(value)) }
    .onChange(of: value) { _, v in if !focused { text = String(Int(v)) } }
  }

  private func commit() {
    if let v = Double(text.trimmingCharacters(in: .whitespaces)) { set(v) }
    text = String(Int(value))
  }
}

@MainActor func hideKeyboard() {
  UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
