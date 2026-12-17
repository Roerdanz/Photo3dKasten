import AppKit
import LithoCore
import SwiftUI
import UniformTypeIdentifiers

enum PreviewMode: String, CaseIterable, Identifiable {
    case photo = "Foto & Ausschnitt"
    case backlit = "Im Licht"
    case model3D = "3D-Modell"

    var id: String { rawValue }
}

enum ExportFormat {
    case threeMF
    case stl

    var fileExtension: String {
        switch self {
        case .threeMF: return "3mf"
        case .stl: return "stl"
        }
    }

    var contentType: UTType {
        UTType(filenameExtension: fileExtension) ?? .data
    }
}

/// Ergebnis der Vorschauberechnung (läuft im Hintergrund).
private struct PreviewResult: Sendable {
    var backlit: GrayImage
    var mesh: Mesh
}

/// Ein geladenes Foto mit eigenem Ausschnitt.
struct LoadedPhoto: Identifiable {
    let id = UUID()
    var name: String
    var image: CGImage
    var gray: GrayImage
    var crop = CropSettings()
    /// Eigene Helligkeit/Kontrast/Gamma; `nil` = gemeinsame Einstellung
    var tone: ToneCurve?

    var input: PhotoInput { PhotoInput(image: gray, crop: crop, tone: tone) }
}

/// Thread-sicheres Abbruch-Signal für den Serien-Export.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }
}

/// Zentraler Zustand der App: Fotos, Einstellungen, Vorschau und Export.
@MainActor
@Observable
final class AppModel {
    // Fotos
    var photos: [LoadedPhoto] = []
    var selectedPhotoID: UUID?

    // Einstellungen
    var settings = LithophaneSettings()
    var keepPhotoAspect = true
    var printer: PrinterProfile = .mk4
    var openInPrusaSlicerAfterExport = true

    // Serienmodus: jedes Foto wird ein eigenes Stück
    var seriesMode = false
    var seriesOptions = SeriesOptions()
    /// Fortschritt des Serien-Exports (0…1), `nil` = läuft nicht
    var seriesProgress: Double?
    @ObservationIgnored private var seriesCancel: CancelFlag?

    // Vorschau
    var previewMode: PreviewMode = .backlit
    var backlitImage: CGImage?
    var previewMesh: Mesh?
    var meshRevision = 0
    var isUpdating = false

    // Export und Meldungen
    var isExporting = false
    var statusMessage: String?
    var errorMessage: String?
    var showImporter = false

    let templates = TemplateStore()

    @ObservationIgnored private var updateTask: Task<Void, Never>?

    var selectedIndex: Int? { photos.firstIndex { $0.id == selectedPhotoID } }
    var selectedPhoto: LoadedPhoto? { selectedIndex.map { photos[$0] } }

    /// Einstellungen für die Vorschau: im Serienmodus für das ausgewählte Foto (Format ggf. gedreht).
    var effectiveSettings: LithophaneSettings {
        guard seriesMode, let photo = selectedPhoto else { return settings }
        return SeriesBuilder.settings(for: photo.input, base: settings, options: seriesOptions)
    }

    /// Alle Fotos als Stücke der Serie.
    var seriesItems: [SeriesItem] {
        photos.map { SeriesItem(name: $0.name, photo: $0.input) }
    }

    /// Fotos, die in das Modell eingehen: flach nur das ausgewählte, rund alle, eckig die ersten vier.
    /// Im Serienmodus zeigt die Vorschau das ausgewählte Foto.
    var activePhotos: [LoadedPhoto] {
        if seriesMode { return selectedPhoto.map { [$0] } ?? [] }
        switch settings.shape {
        case .flat: return selectedPhoto.map { [$0] } ?? []
        case .cylinder: return photos
        case .box: return Array(photos.prefix(4))
        }
    }

    /// Ob ein Foto der Liste ins Modell eingeht (für die Anzeige).
    func isUsed(index: Int, id: UUID) -> Bool {
        if seriesMode { return true }
        switch settings.shape {
        case .flat: return id == selectedPhotoID
        case .cylinder: return true
        case .box: return index < 4
        }
    }

    var issues: [ValidationIssue] {
        if seriesMode {
            return SeriesBuilder.issues(items: seriesItems, base: settings, options: seriesOptions, printer: printer)
        }
        return LithophaneValidator.check(settings, printer: printer)
    }
    var hasBlockingIssue: Bool { issues.contains { $0.severity == .error } }
    var canExport: Bool { !activePhotos.isEmpty && !hasBlockingIssue && !isExporting }

    /// Wie viele Dateien die Serie ergibt.
    var seriesFileCount: Int {
        SeriesBuilder.estimatedFileCount(items: seriesItems, base: settings, options: seriesOptions, printer: printer)
    }

    /// Seitenverhältnis der Bildfläche, auf die das ausgewählte Foto zugeschnitten wird.
    var selectedRegionAspect: Double {
        let regions = LithophaneLayout.regions(for: effectiveSettings, photoCount: max(1, activePhotos.count))
        let index: Int
        switch seriesMode ? LithophaneShape.flat : settings.shape {
        case .flat: index = 0
        case .cylinder: index = min(selectedIndex ?? 0, regions.count - 1)
        case .box: index = min(selectedIndex ?? 0, 3)
        }
        return regions[max(0, index)].aspectRatio
    }

    /// Ausschnitt des ausgewählten Fotos in normierten Koordinaten.
    var cropRect: NormalizedRect {
        guard let photo = selectedPhoto else { return .full }
        return photo.crop.rect(imageAspect: photo.gray.aspectRatio, targetAspect: selectedRegionAspect)
    }

    static var prusaSlicerURL: URL? {
        let candidates = ["/Applications/PrusaSlicer.app",
                          "/Applications/Original Prusa Drivers/PrusaSlicer.app",
                          NSHomeDirectory() + "/Applications/PrusaSlicer.app"]
        return candidates.map { URL(fileURLWithPath: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    // MARK: - Fotos

    func load(urls: [URL]) {
        for url in urls { load(url: url) }
    }

    func load(url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            load(data: data, name: url.deletingPathExtension().lastPathComponent)
        } catch {
            errorMessage = "Die Datei konnte nicht geöffnet werden: \(error.localizedDescription)"
        }
    }

    /// Fügt ein Foto hinzu und wählt es aus.
    func load(data: Data, name: String) {
        guard let image = ImageImport.cgImage(from: data), let gray = ImageImport.grayImage(from: image) else {
            errorMessage = "Das Bild konnte nicht gelesen werden. Unterstützt werden z. B. JPEG, HEIC, PNG und TIFF."
            return
        }
        let photo = LoadedPhoto(name: name, image: image, gray: gray)
        photos.append(photo)
        selectedPhotoID = photo.id
        statusMessage = nil
        if settings.shape == .flat && keepPhotoAspect { adjustHeightToPhoto() }
        scheduleUpdate(immediately: true)
    }

    func removePhoto(_ id: UUID) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        photos.remove(at: index)
        if selectedPhotoID == id {
            selectedPhotoID = photos.isEmpty ? nil : photos[min(index, photos.count - 1)].id
        }
        if settings.shape == .flat && keepPhotoAspect { adjustHeightToPhoto() }
        scheduleUpdate(immediately: true)
    }

    func movePhoto(_ id: UUID, by offset: Int) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard photos.indices.contains(target) else { return }
        photos.swapAt(index, target)
        scheduleUpdate(immediately: true)
    }

    func select(_ id: UUID) {
        guard selectedPhotoID != id else { return }
        selectedPhotoID = id
        if settings.shape == .flat || seriesMode {
            if keepPhotoAspect { adjustHeightToPhoto() }
            scheduleUpdate(immediately: true)
        }
    }

    /// Nimmt per Drag & Drop abgelegte Fotos an (Finder, Fotos-App, Browser).
    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in self.load(url: url) }
                }
                accepted = true
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data else { return }
                    Task { @MainActor in self.load(data: data, name: "Foto") }
                }
                accepted = true
            }
        }
        return accepted
    }

    // MARK: - Einstellungen

    /// Setzt bei flachen Bildern die Höhe so, dass das ganze Foto ohne Beschnitt hineinpasst.
    func adjustHeightToPhoto() {
        guard settings.shape == .flat, !seriesMode, let photo = selectedPhoto else { return }
        let border = settings.borderWidthMM
        let innerWidth = max(1, settings.widthMM - 2 * border)
        let height = innerWidth / photo.gray.aspectRatio + 2 * border
        let rounded = (height * 10).rounded() / 10
        if abs(rounded - settings.heightMM) > 0.05 { settings.heightMM = rounded }
    }

    func apply(template: LithoTemplate) {
        settings = template.settings
        keepPhotoAspect = false
    }

    func apply(filamentID: String) {
        settings.apply(filament: FilamentPreset.preset(id: filamentID))
    }

    /// Verschiebt den Ausschnitt des ausgewählten Fotos ausgehend von `start`.
    func moveCrop(from start: CropSettings, dx: Double, dy: Double) {
        guard let index = selectedIndex else { return }
        var crop = start
        crop.centerX = start.centerX + dx
        crop.centerY = start.centerY + dy
        // Mittelpunkt auf den tatsächlich möglichen Bereich begrenzen
        let r = crop.rect(imageAspect: photos[index].gray.aspectRatio, targetAspect: selectedRegionAspect)
        crop.centerX = r.x + r.width / 2
        crop.centerY = r.y + r.height / 2
        photos[index].crop = crop
        scheduleUpdate()
    }

    /// Zoom des ausgewählten Fotos.
    var selectedZoom: Double {
        get { selectedPhoto?.crop.zoom ?? 1 }
        set {
            guard let index = selectedIndex else { return }
            photos[index].crop.zoom = newValue
            scheduleUpdate()
        }
    }

    /// Ob das ausgewählte Foto eine eigene Tonwertkurve hat. Beim Einschalten startet sie mit der gemeinsamen.
    var selectedHasOwnTone: Bool {
        get { selectedPhoto?.tone != nil }
        set {
            guard let index = selectedIndex else { return }
            photos[index].tone = newValue ? (photos[index].tone ?? settings.tone) : nil
            scheduleUpdate(immediately: true)
        }
    }

    /// Tonwertkurve des ausgewählten Fotos (eigene oder gemeinsame).
    var selectedTone: ToneCurve {
        get { selectedPhoto?.tone ?? settings.tone }
        set {
            guard let index = selectedIndex else { return }
            photos[index].tone = newValue
            scheduleUpdate()
        }
    }

    func resetSelectedCrop() {
        guard let index = selectedIndex else { return }
        photos[index].crop = CropSettings()
        scheduleUpdate()
    }

    // MARK: - Vorschau

    /// Berechnet Durchlicht-Bild und 3D-Vorschau neu (verzögert, damit Schieberegler flüssig bleiben).
    func scheduleUpdate(immediately: Bool = false) {
        updateTask?.cancel()
        let photos = activePhotos.map(\.input)
        guard !photos.isEmpty else {
            backlitImage = nil
            previewMesh = nil
            isUpdating = false
            return
        }
        let settings = self.effectiveSettings
        isUpdating = true
        updateTask = Task {
            if !immediately {
                try? await Task.sleep(for: .milliseconds(250))
            }
            if Task.isCancelled { return }
            let result = await Task.detached(priority: .userInitiated) {
                Self.buildPreview(photos: photos, settings: settings)
            }.value
            if Task.isCancelled { return }
            self.backlitImage = ImageImport.cgImage(from: result.backlit)
            self.previewMesh = result.mesh
            self.meshRevision += 1
            self.isUpdating = false
        }
    }

    nonisolated private static func buildPreview(photos: [PhotoInput], settings: LithophaneSettings) -> PreviewResult {
        let canvas = LithophaneLayout.canvas(for: settings)
        let area = canvas.width * canvas.height
        // Durchlicht-Bild (bei runden Schirmen abgewickelt): fein, bis ca. 600 000 Punkte
        let backlitResolution = max(settings.resolutionMM, (area / 600_000).squareRoot())
        let fine = LithophaneBuilder.heightMap(photos: photos, settings: settings, resolutionMM: backlitResolution)
        let backlit = fine.backlitPreview(attenuationPerMM: settings.filament.attenuationPerMM,
                                          minThicknessMM: settings.minThicknessMM)
        // 3D-Modell zusammengebaut: gröber (bis ca. 150 000 Punkte), damit die Ansicht flüssig bleibt
        let meshResolution = max(settings.resolutionMM, (area / 150_000).squareRoot())
        let mesh = LithophaneBuilder.previewMesh(photos: photos, settings: settings, resolutionMM: meshResolution)
        return PreviewResult(backlit: backlit, mesh: mesh)
    }

    // MARK: - Export

    var defaultFileName: String {
        switch settings.shape {
        case .flat:
            let base = selectedPhoto?.name ?? "Lithophanie"
            return "\(base) \(Int(settings.widthMM.rounded()))x\(Int(settings.heightMM.rounded()))mm"
        case .cylinder:
            let base = photos.count == 1 ? photos[0].name : "Lampe"
            let diameter = Int(settings.printSizeMM.x.rounded())
            return "\(base) rund D\(diameter)x\(Int(settings.cylinder.heightMM.rounded()))mm"
        case .box:
            let b = settings.box
            let kind = b.construction == .panels ? "Steckplatten" : "eckig"
            return "Lampe \(kind) \(Int(b.baseWidthMM.rounded()))x\(Int(b.baseDepthMM.rounded()))x\(Int(b.heightMM.rounded()))mm"
        }
    }

    func export(_ format: ExportFormat) {
        if seriesMode {
            exportSeries()
            return
        }
        let photos = activePhotos.map(\.input)
        guard !photos.isEmpty, canExport else { return }
        let panel = NSSavePanel()
        panel.title = format == .threeMF ? "Als 3MF exportieren" : "Als STL exportieren"
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue = "\(defaultFileName).\(format.fileExtension)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let settings = self.settings
        let printer = self.printer
        let name = defaultFileName
        let openInSlicer = openInPrusaSlicerAfterExport && format == .threeMF
        isExporting = true
        statusMessage = "Exportiere \(url.lastPathComponent) …"

        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Void, Error> in
                do {
                    let data: Data
                    switch format {
                    case .threeMF:
                        data = LithophaneExport.threeMF(photos: photos, settings: settings, name: name, printer: printer)
                    case .stl:
                        data = LithophaneExport.stl(photos: photos, settings: settings, name: name, printer: printer)
                    }
                    try data.write(to: url, options: .atomic)
                    return .success(())
                } catch {
                    return .failure(error)
                }
            }.value

            self.isExporting = false
            switch result {
            case .success:
                self.statusMessage = "Gespeichert: \(url.lastPathComponent)"
                if openInSlicer, let slicer = Self.prusaSlicerURL {
                    NSWorkspace.shared.open([url], withApplicationAt: slicer,
                                            configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
                } else {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            case .failure(let error):
                self.statusMessage = nil
                self.errorMessage = "Export fehlgeschlagen: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Serie

    var seriesTitle: String {
        let s = settings
        switch s.shape {
        case .flat: return "Serie \(Int(s.widthMM.rounded()))x\(Int(s.heightMM.rounded()))mm"
        case .cylinder: return "Serie Lampen rund"
        case .box: return "Serie Lampen eckig"
        }
    }

    /// Exportiert alle Fotos als Serie in einen neuen Unterordner.
    func exportSeries() {
        let items = seriesItems
        guard !items.isEmpty, canExport else { return }
        let panel = NSOpenPanel()
        panel.title = "Ordner für die Serie wählen"
        panel.prompt = "Hier speichern"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let parent = panel.url else { return }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm"
        let title = seriesTitle
        var folder = parent.appendingPathComponent(SeriesBuilder.safeFileName("\(title) \(formatter.string(from: Date()))"))
        var n = 2
        while FileManager.default.fileExists(atPath: folder.path) {
            folder = parent.appendingPathComponent(SeriesBuilder.safeFileName("\(title) \(formatter.string(from: Date())) (\(n))"))
            n += 1
        }

        let settings = self.settings
        let options = seriesOptions
        let printer = self.printer
        let cancel = CancelFlag()
        seriesCancel = cancel
        isExporting = true
        seriesProgress = 0
        statusMessage = "Serie wird gerechnet …"

        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<Int, Error> in
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let count = try SeriesBuilder.run(
                        items: items, base: settings, options: options, printer: printer, title: title,
                        progress: { done, total in
                            Task { @MainActor in
                                self.seriesProgress = total > 0 ? Double(done) / Double(total) : 0
                                self.statusMessage = "Serie: \(done) von \(total) Stücken"
                            }
                        },
                        isCancelled: { cancel.isCancelled }
                    ) { file in
                        let data = ThreeMFWriter.data(objects: file.objects, printer: printer, title: file.name)
                        let url = folder.appendingPathComponent(SeriesBuilder.safeFileName(file.name) + ".3mf")
                        try data.write(to: url, options: .atomic)
                    }
                    return .success(count)
                } catch {
                    return .failure(error)
                }
            }.value

            self.isExporting = false
            self.seriesProgress = nil
            self.seriesCancel = nil
            switch result {
            case .success(let count):
                let note = cancel.isCancelled ? " (abgebrochen)" : ""
                self.statusMessage = "Serie gespeichert: \(count) Datei\(count == 1 ? "" : "en")\(note) in „\(folder.lastPathComponent)“"
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            case .failure(let error):
                self.statusMessage = nil
                self.errorMessage = "Serien-Export fehlgeschlagen: \(error.localizedDescription)"
            }
        }
    }

    func cancelSeries() {
        seriesCancel?.cancel()
        statusMessage = "Serie wird nach dem aktuellen Stück abgebrochen …"
    }
}
