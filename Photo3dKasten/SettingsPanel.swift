import LithoCore
import SwiftUI

/// Linke Spalte: einfache Grundeinstellungen, darunter ausklappbar „Erweitert“.
struct SettingsPanel: View {
    @Bindable var model: AppModel
    @State private var showAdvanced = false
    @State private var newTemplateName = ""

    var body: some View {
        Form {
            templateSection
            sizeSection
            thicknessSection
            cropSection
            printSection
            advancedSection
            issuesSection
        }
        .formStyle(.grouped)
    }

    // MARK: Vorlage

    private var templateSection: some View {
        Section("Vorlage") {
            Menu("Vorlage anwenden …") {
                Section("Mitgeliefert") {
                    ForEach(LithoTemplate.builtIn) { template in
                        Button(template.name) { model.apply(template: template) }
                    }
                }
                if !model.templates.userTemplates.isEmpty {
                    Section("Eigene") {
                        ForEach(model.templates.userTemplates) { template in
                            Button(template.name) { model.apply(template: template) }
                        }
                    }
                    Menu("Eigene Vorlage löschen") {
                        ForEach(model.templates.userTemplates) { template in
                            Button(template.name, role: .destructive) { model.templates.delete(template) }
                        }
                    }
                }
            }
            HStack {
                TextField("Name, z. B. „Bild 10×15 Oma“", text: $newTemplateName)
                    .textFieldStyle(.roundedBorder)
                Button("Speichern") {
                    model.templates.save(name: newTemplateName, settings: model.settings)
                    newTemplateName = ""
                }
                .disabled(newTemplateName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: Größe

    private var sizeSection: some View {
        Section("Größe") {
            NumberRow(title: "Breite", value: $model.settings.widthMM, range: 20...250, step: 5, unit: "mm")
            Toggle("Höhe aus dem Foto übernehmen", isOn: $model.keepPhotoAspect)
            NumberRow(title: "Höhe", value: $model.settings.heightMM, range: 20...250, step: 5, unit: "mm")
                .disabled(model.keepPhotoAspect)
            NumberRow(title: "Rand", value: $model.settings.borderWidthMM, range: 0...20, step: 0.5, unit: "mm",
                      fractionDigits: 1)
        }
    }

    // MARK: Dicke

    private var thicknessSection: some View {
        Section {
            Picker("Filament", selection: Binding(
                get: { model.settings.filamentID },
                set: { model.apply(filamentID: $0) }
            )) {
                ForEach(FilamentPreset.all) { preset in
                    Text(preset.name).tag(preset.id)
                }
            }
            SliderRow(title: "Min. Dicke (hell)", value: $model.settings.minThicknessMM, range: 0.4...2.5,
                      step: 0.1, unit: "mm", fractionDigits: 1)
            SliderRow(title: "Max. Dicke (dunkel)", value: $model.settings.maxThicknessMM, range: 1.5...6,
                      step: 0.1, unit: "mm", fractionDigits: 1)
        } header: {
            Text("Dicke")
        } footer: {
            Text("Dunkle Bildstellen werden dick, helle dünn. Die Filament-Werte sind Startwerte – nach einem Testdruck gern anpassen.")
        }
    }

    // MARK: Ausschnitt

    private var cropSection: some View {
        Section {
            SliderRow(title: "Zoom", value: $model.settings.crop.zoom, range: 1...4, step: 0.05, unit: "×",
                      fractionDigits: 2)
            Button("Ausschnitt zurücksetzen") { model.settings.crop = CropSettings() }
                .disabled(model.settings.crop == CropSettings())
        } header: {
            Text("Ausschnitt")
        } footer: {
            Text("In der Ansicht „Foto & Ausschnitt“ den hellen Rahmen mit der Maus verschieben.")
        }
    }

    // MARK: Druck

    private var printSection: some View {
        Section("Druck") {
            Picker("Drucker", selection: $model.printer) {
                ForEach(PrinterProfile.all) { printer in
                    Text(printer.name).tag(printer)
                }
            }
            Picker("Ausrichtung", selection: $model.settings.orientation) {
                ForEach(PrintOrientation.allCases) { orientation in
                    Text(orientation.displayName).tag(orientation)
                }
            }
            if AppModel.prusaSlicerURL != nil {
                Toggle("3MF danach in PrusaSlicer öffnen", isOn: $model.openInPrusaSlicerAfterExport)
            }
        }
    }

    // MARK: Erweitert

    private var advancedSection: some View {
        Section {
            DisclosureGroup("Erweitert", isExpanded: $showAdvanced) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Helligkeit & Kontrast").font(.headline).padding(.top, 4)
                    SliderRow(title: "Helligkeit", value: $model.settings.tone.brightness, range: -0.5...0.5,
                              step: 0.01, unit: "", fractionDigits: 2)
                    SliderRow(title: "Kontrast", value: $model.settings.tone.contrast, range: 0.3...2.5,
                              step: 0.05, unit: "", fractionDigits: 2)
                    SliderRow(title: "Gamma (Mitteltöne)", value: $model.settings.tone.gamma, range: 0.4...2.5,
                              step: 0.05, unit: "", fractionDigits: 2)
                    Toggle("Negativ (hell und dunkel tauschen)", isOn: $model.settings.tone.invert)
                    Button("Kurve zurücksetzen") { model.settings.tone = ToneCurve() }
                        .disabled(model.settings.tone.isIdentity)

                    Divider()
                    Text("Feinheit").font(.headline)
                    SliderRow(title: "Glättung", value: $model.settings.smoothingMM, range: 0...1, step: 0.05,
                              unit: "mm", fractionDigits: 2)
                    Picker("Auflösung", selection: $model.settings.resolutionMM) {
                        Text("0,10 mm (sehr fein, große Datei)").tag(0.1)
                        Text("0,15 mm (fein)").tag(0.15)
                        Text("0,20 mm (empfohlen)").tag(0.2)
                        Text("0,30 mm").tag(0.3)
                        Text("0,50 mm (schnell)").tag(0.5)
                    }
                    Toggle("Bild spiegeln", isOn: $model.settings.mirror)

                    Divider()
                    Text("Rahmen").font(.headline)
                    Toggle("Rahmen so dick wie Max. Dicke", isOn: Binding(
                        get: { model.settings.borderThicknessMM == nil },
                        set: { model.settings.borderThicknessMM = $0 ? nil : model.settings.maxThicknessMM }
                    ))
                    if model.settings.borderThicknessMM != nil {
                        SliderRow(title: "Rahmendicke", value: Binding(
                            get: { model.settings.borderThicknessMM ?? model.settings.maxThicknessMM },
                            set: { model.settings.borderThicknessMM = $0 }
                        ), range: 1...8, step: 0.1, unit: "mm", fractionDigits: 1)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: Hinweise

    @ViewBuilder
    private var issuesSection: some View {
        let issues = model.issues
        if !issues.isEmpty {
            Section("Hinweise") {
                ForEach(issues) { issue in
                    Label {
                        Text(issue.message).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        switch issue.severity {
                        case .error:
                            Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                        case .warning:
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        case .info:
                            Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Bausteine

/// Zahlenfeld mit Stepper, z. B. für Breite und Höhe.
struct NumberRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String
    var fractionDigits = 0

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: Binding(
                    get: { value },
                    set: { value = min(range.upperBound, max(range.lowerBound, $0)) }
                ), format: .number.precision(.fractionLength(0...max(fractionDigits, 1))))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 70)
                Text(unit).foregroundStyle(.secondary)
                Stepper(title, value: $value, in: range, step: step)
                    .labelsHidden()
            }
        }
    }
}

/// Schieberegler mit Wertanzeige.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String
    var fractionDigits = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(value, format: .number.precision(.fractionLength(fractionDigits)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if !unit.isEmpty {
                    Text(unit).foregroundStyle(.secondary)
                }
            }
            Slider(value: $value, in: range, step: step)
        }
    }
}
