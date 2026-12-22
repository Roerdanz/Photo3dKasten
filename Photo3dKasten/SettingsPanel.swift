import LithoCore
import SwiftUI

/// Linke Spalte: einfache Grundeinstellungen, darunter ausklappbar „Erweitert“.
struct SettingsPanel: View {
    @Bindable var model: AppModel
    @State private var showAdvanced = false
    @State private var showLightDimensions = false
    @State private var newTemplateName = ""

    var body: some View {
        Form {
            shapeSection
            photosSection
            seriesSection
            photoToneSection
            templateSection
            sizeSection
            lampSection
            thicknessSection
            cropSection
            printSection
            advancedSection
            issuesSection
        }
        .formStyle(.grouped)
    }

    // MARK: Form

    private var shapeSection: some View {
        Section {
            Picker("Form", selection: $model.settings.shape) {
                ForEach(LithophaneShape.allCases) { shape in
                    Text(shape.displayName).tag(shape)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Picker("Modus", selection: $model.seriesMode) {
                Text("Einzelstück").tag(false)
                Text("Serie").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    // MARK: Serie

    @ViewBuilder
    private var seriesSection: some View {
        if model.seriesMode {
            Section {
                Picker("Aufteilung", selection: $model.seriesOptions.layout) {
                    ForEach(SeriesLayout.allCases) { layout in
                        Text(layout.displayName).tag(layout)
                    }
                }
                if model.settings.shape == .flat {
                    Picker("Format", selection: $model.seriesOptions.sizeMode) {
                        ForEach(SeriesSizeMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                }
                Stepper("Exemplare je Foto: \(model.seriesOptions.copies)", value: $model.seriesOptions.copies,
                        in: 1...20)
                if !model.photos.isEmpty {
                    let files = model.seriesFileCount
                    let pieces = model.photos.count * model.seriesOptions.copies
                    LabeledContent("Ergebnis") {
                        Text("\(pieces) Stück\(pieces == 1 ? "" : "e") in \(files) Datei\(files == 1 ? "" : "en")")
                    }
                }
                Button("Serie exportieren …") { model.exportSeries() }
                    .disabled(!model.canExport)
            } header: {
                Text("Serie")
            } footer: {
                Text(seriesFooter)
            }
        }
    }

    private var seriesFooter: String {
        var text = model.settings.shape == .flat
            ? "Jedes Foto wird ein eigenes Bild mit den Einstellungen unten."
            : "Jedes Foto wird eine eigene Lampe (eckig: dasselbe Foto auf allen Seiten)."
        switch model.seriesOptions.layout {
        case .fillPlates:
            text += " Die Teile werden auf möglichst wenige Druckplatten verteilt, je Platte eine 3MF."
        case .onePerFile:
            text += " Jedes Stück kommt in eine eigene 3MF."
        }
        if model.settings.shape == .flat {
            switch model.seriesOptions.sizeMode {
            case .fixed: text += " Alle Bilder bekommen genau das eingestellte Format, Fotos werden passend beschnitten."
            case .rotate: text += " Hochformat-Fotos bekommen das gedrehte Format."
            case .fromPhoto: text += " Die Breite ist fest, die Höhe richtet sich nach dem Foto (kein Beschnitt)."
            }
        }
        text += " Den Ausschnitt und die Helligkeit kannst du je Foto anpassen: Foto in der Liste auswählen. Gespeichert wird in einen neuen Ordner."
        return text
    }

    // MARK: Fotos

    private var photosSection: some View {
        Section {
            if model.photos.isEmpty {
                Text("Noch kein Foto. Ins Fenster ziehen oder oben rechts öffnen.")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(model.photos.enumerated()), id: \.element.id) { index, photo in
                PhotoRow(photo: photo, index: index, count: model.photos.count,
                         isSelected: photo.id == model.selectedPhotoID,
                         isUsed: model.isUsed(index: index, id: photo.id),
                         onSelect: { model.select(photo.id) },
                         onMove: { model.movePhoto(photo.id, by: $0) },
                         onRemove: { model.removePhoto(photo.id) })
            }
        } header: {
            Text("Fotos")
        } footer: {
            if model.seriesMode {
                Text("Serie: Jedes Foto wird ein eigenes Stück. Die Vorschau zeigt das ausgewählte.")
            } else {
            switch model.settings.shape {
            case .flat:
                Text("Für das flache Bild wird das ausgewählte Foto verwendet.")
            case .cylinder:
                Text("Alle Fotos werden in dieser Reihenfolge nebeneinander rundum gelegt, das erste beginnt hinten an der Naht.")
            case .box:
                Text("Foto 1 vorne, 2 rechts, 3 hinten, 4 links. Bei weniger Fotos werden sie reihum wiederholt.")
            }
            }
        }
    }

    // MARK: Foto anpassen

    @ViewBuilder
    private var photoToneSection: some View {
        if let photo = model.selectedPhoto {
            Section {
                Toggle("Eigene Helligkeit für dieses Foto", isOn: $model.selectedHasOwnTone)
                if model.selectedHasOwnTone {
                    SliderRow(title: "Helligkeit", value: $model.selectedTone.brightness, range: -0.5...0.5,
                              step: 0.01, unit: "", fractionDigits: 2)
                    SliderRow(title: "Kontrast", value: $model.selectedTone.contrast, range: 0.3...2.5,
                              step: 0.05, unit: "", fractionDigits: 2)
                    SliderRow(title: "Gamma (Mitteltöne)", value: $model.selectedTone.gamma, range: 0.4...2.5,
                              step: 0.05, unit: "", fractionDigits: 2)
                    Toggle("Negativ", isOn: $model.selectedTone.invert)
                    Button("Wie alle anderen Fotos") { model.selectedHasOwnTone = false }
                }
            } header: {
                Text("Foto anpassen: \(photo.name)")
            } footer: {
                Text("Ohne eigene Werte gilt die gemeinsame Einstellung unter „Erweitert“.")
            }
        }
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

    @ViewBuilder
    private var sizeSection: some View {
        switch model.settings.shape {
        case .flat:
            Section("Größe") {
                NumberRow(title: "Breite", value: $model.settings.widthMM, range: 20...250, step: 5, unit: "mm")
                if !model.seriesMode {
                    Toggle("Höhe aus dem Foto übernehmen", isOn: $model.keepPhotoAspect)
                }
                NumberRow(title: "Höhe", value: $model.settings.heightMM, range: 20...250, step: 5, unit: "mm")
                    .disabled(model.keepPhotoAspect && !model.seriesMode
                              || model.seriesMode && model.seriesOptions.sizeMode == .fromPhoto)
                NumberRow(title: "Rand", value: $model.settings.borderWidthMM, range: 0...20, step: 0.5, unit: "mm",
                          fractionDigits: 1)
            }
        case .cylinder:
            Section {
                NumberRow(title: "Sockel-Durchmesser", value: $model.settings.cylinder.baseDiameterMM,
                          range: 30...200, step: 1, unit: "mm", fractionDigits: 1)
                NumberRow(title: "Höhe", value: $model.settings.cylinder.heightMM, range: 30...220, step: 5,
                          unit: "mm")
                NumberRow(title: "Rand oben", value: $model.settings.cylinder.rimTopMM, range: 0...20, step: 0.5,
                          unit: "mm", fractionDigits: 1)
                NumberRow(title: "Rand unten (Steckrand)", value: $model.settings.cylinder.rimBottomMM,
                          range: 0...30, step: 0.5, unit: "mm", fractionDigits: 1)
                NumberRow(title: "Steg zwischen Fotos", value: $model.settings.cylinder.ribWidthMM,
                          range: 0...10, step: 0.5, unit: "mm", fractionDigits: 1)
                LabeledContent("Außendurchmesser") {
                    Text("\(model.settings.printSizeMM.x, format: .number.precision(.fractionLength(1))) mm")
                }
            } header: {
                Text("Lampenschirm")
            } footer: {
                Text("Sockel-Durchmesser: Außenmaß des Sockels oder Steckrings, auf den der Schirm gesteckt wird. Am besten mit dem Messschieber messen.")
            }
        case .box:
            Section {
                Picker("Bauart", selection: $model.settings.box.construction) {
                    ForEach(BoxConstruction.allCases) { construction in
                        Text(construction.displayName).tag(construction)
                    }
                }
                .pickerStyle(.segmented)
                NumberRow(title: model.settings.box.construction == .onePiece ? "Sockel Breite" : "Innen Breite",
                          value: $model.settings.box.baseWidthMM, range: 30...240, step: 1, unit: "mm",
                          fractionDigits: 1)
                NumberRow(title: model.settings.box.construction == .onePiece ? "Sockel Tiefe" : "Innen Tiefe",
                          value: $model.settings.box.baseDepthMM, range: 30...200, step: 1, unit: "mm",
                          fractionDigits: 1)
                NumberRow(title: "Höhe", value: $model.settings.box.heightMM, range: 30...220, step: 5, unit: "mm")
                NumberRow(title: "Rand oben", value: $model.settings.box.rimTopMM, range: 0...20, step: 0.5,
                          unit: "mm", fractionDigits: 1)
                NumberRow(title: model.settings.box.construction == .onePiece ? "Rand unten (Steckrand)" : "Rand unten",
                          value: $model.settings.box.rimBottomMM, range: 0...30, step: 0.5, unit: "mm",
                          fractionDigits: 1)
                switch model.settings.box.construction {
                case .onePiece:
                    NumberRow(title: "Ecken", value: $model.settings.box.cornerMM, range: 0...20, step: 0.5,
                              unit: "mm", fractionDigits: 1)
                case .panels:
                    NumberRow(title: "Eckpfosten", value: $model.settings.box.postSizeMM, range: 6...30, step: 0.5,
                              unit: "mm", fractionDigits: 1)
                    NumberRow(title: "Nuttiefe", value: $model.settings.box.slotDepthMM, range: 1...8, step: 0.5,
                              unit: "mm", fractionDigits: 1)
                    NumberRow(title: "Spiel in der Nut", value: $model.settings.box.slotClearanceMM, range: 0...1,
                              step: 0.05, unit: "mm", fractionDigits: 2)
                }
                LabeledContent("Außenmaß") {
                    let size = model.settings.printSizeMM
                    Text("\(size.x, format: .number.precision(.fractionLength(0))) × \(size.y, format: .number.precision(.fractionLength(0))) × \(size.z, format: .number.precision(.fractionLength(0))) mm")
                }
            } header: {
                Text("Lampenschirm eckig")
            } footer: {
                switch model.settings.box.construction {
                case .onePiece:
                    Text("Ein Stück mit massiven Ecken, wird auf einen Sockel gesteckt. Sockelmaß außen messen, die App rechnet 0,4 mm Spiel dazu.")
                case .panels:
                    Text("Vier flache Platten und vier Eckpfosten mit Nuten. Die Platten werden von oben in die Pfosten geschoben. Alles passt meist auf eine Druckplatte.")
                }
            }
        }
    }

    // MARK: Sockel & Licht

    @ViewBuilder
    private var lampSection: some View {
        if model.settings.shape != .flat {
            Section {
                Picker("Lichtquelle", selection: Binding(
                    get: { model.settings.lamp.lightSource },
                    set: { light in
                        guard light != model.settings.lamp.lightSource else { return }
                        model.settings.lamp.lightSource = light
                        model.settings.lamp.resetDimensions() // eigene Maße gelten nur für die alte Lichtquelle
                    })) {
                    ForEach(LightSource.allCases) { light in
                        Text(light.displayName).tag(light)
                    }
                }
                Toggle("Sockel erzeugen", isOn: $model.settings.lamp.generateBase)
                Toggle("Deckel erzeugen", isOn: $model.settings.lamp.generateLid)
                if model.settings.lamp.generateLid {
                    NumberRow(title: "Lüftungsloch im Deckel", value: $model.settings.lamp.ventDiameterMM,
                              range: 0...60, step: 5, unit: "mm")
                }
                DisclosureGroup("Erweitert: Maße der Lichtquelle", isExpanded: $showLightDimensions) {
                    lightDimensionRows
                }
            } header: {
                Text("Sockel & Licht")
            } footer: {
                Text(lampFooter)
            }
        }
    }

    @ViewBuilder
    private var lightDimensionRows: some View {
        let light = model.settings.lamp.lightSource
        NumberRow(title: "Leuchtmittel Ø", value: $model.settings.lamp.bulbDiameterMM, range: 10...120, step: 1,
                  unit: "mm", fractionDigits: 1)
        NumberRow(title: "Leuchtmittel Höhe", value: $model.settings.lamp.bulbHeightMM, range: 5...250, step: 1,
                  unit: "mm")
        switch light {
        case .ledTealight:
            NumberRow(title: "Mulde innen Ø", value: $model.settings.lamp.holderDiameterMM, range: 10...120,
                      step: 0.5, unit: "mm", fractionDigits: 1)
        case .usbLED:
            NumberRow(title: "Säule Ø", value: $model.settings.lamp.holderDiameterMM, range: 12...80, step: 1,
                      unit: "mm", fractionDigits: 1)
            NumberRow(title: "Kabelloch Ø", value: $model.settings.lamp.holeDiameterMM, range: 4...30, step: 0.5,
                      unit: "mm", fractionDigits: 1)
        case .e14, .e27:
            if model.settings.shape == .box {
                // Eckiger Sockel: Fassung wird in den Ständer geklebt (+0,4 mm Spiel für den Kleber)
                NumberRow(title: "Fassung außen Ø", value: $model.settings.lamp.holderDiameterMM, range: 14...60,
                          step: 0.5, unit: "mm", fractionDigits: 1)
            } else {
                NumberRow(title: "Loch für Gewinderohr Ø", value: $model.settings.lamp.holeDiameterMM, range: 4...30,
                          step: 0.5, unit: "mm", fractionDigits: 1)
            }
        }
        Button("Standardmaße") { model.settings.lamp.resetDimensions() }
            .disabled(!model.settings.lamp.hasCustomDimensions)
        Text("Mit dem Messschieber an der gekauften Lichtquelle messen. Für die Mulde 1 bis 2 mm mehr als das Teelicht nehmen.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var lampFooter: String {
        let lamp = model.settings.lamp
        var text: String
        switch lamp.lightSource {
        case .ledTealight:
            text = "Der Sockel hat eine Mulde für ein LED-Teelicht."
        case .usbLED:
            text = "Der Sockel hat eine Säule für LED-Streifen oder einen LED-Puck. Das Kabel läuft durch die Säule und einen Kanal unten im Sockel nach hinten."
        case .e14, .e27:
            text = "Die Fassung wird mit Gewinderohr (M10) und Mutter durch den Sockel geschraubt, das Kabel läuft durch einen Kanal nach hinten."
        }
        if lamp.generateBase || lamp.generateLid {
            text += " Sockel und Deckel kommen mit in die Exportdatei, mit 25 % Füllung und 0,2 mm Schichten."
        } else {
            text += " Ohne eigenen Sockel wird der Schirm auf einen vorhandenen Sockel gesteckt."
        }
        return text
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
            SliderRow(title: "Zoom", value: $model.selectedZoom, range: 1...4, step: 0.05, unit: "×",
                      fractionDigits: 2)
                .disabled(model.selectedPhoto == nil)
            Button("Ausschnitt zurücksetzen") { model.resetSelectedCrop() }
                .disabled((model.selectedPhoto?.crop ?? CropSettings()) == CropSettings())
        } header: {
            Text("Ausschnitt")
        } footer: {
            Text("Gilt für das ausgewählte Foto. In der Ansicht „Foto & Ausschnitt“ den hellen Rahmen mit der Maus verschieben.")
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
            if model.settings.shape == .flat
                || (model.settings.shape == .box && model.settings.box.construction == .panels) {
                Picker(model.settings.shape == .flat ? "Ausrichtung" : "Platten drucken", selection: $model.settings.orientation) {
                    ForEach(PrintOrientation.allCases) { orientation in
                        Text(orientation.displayName).tag(orientation)
                    }
                }
            } else {
                LabeledContent("Ausrichtung", value: "Stehend, Öffnung unten")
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
                    Text("Helligkeit & Kontrast (alle Fotos)").font(.headline).padding(.top, 4)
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
                    Toggle("Rahmen/Ränder so dick wie Max. Dicke", isOn: Binding(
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

/// Eine Zeile in der Fotoliste mit Vorschaubild und Knöpfen.
struct PhotoRow: View {
    let photo: LoadedPhoto
    let index: Int
    let count: Int
    let isSelected: Bool
    let isUsed: Bool
    let onSelect: () -> Void
    let onMove: (Int) -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(decorative: photo.image, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 3))
                .opacity(isUsed ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                Text(photo.name).lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(photo.image.width) × \(photo.image.height) px")
                    if photo.tone != nil {
                        Image(systemName: "slider.horizontal.3")
                            .help("Eigene Helligkeit/Kontrast")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button { onMove(-1) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.borderless)
                .disabled(index == 0)
                .help("Nach vorne")
            Button { onMove(1) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.borderless)
                .disabled(index == count - 1)
                .help("Nach hinten")
            Button(role: .destructive) { onRemove() } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .help("Foto entfernen")
        }
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
    }
}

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
