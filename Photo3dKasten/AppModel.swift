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

/// Zentraler Zustand der App: geladenes Foto, Einstellungen, Vorschau und Export.
@MainActor
@Observable
final class AppModel {
    // Foto
    var sourceName = ""
    var sourceImage: CGImage?
    var grayImage: GrayImage?

    // Einstellungen
    var settings = LithophaneSettings()
    var keepPhotoAspect = true
    var printer: PrinterProfile = .mk4
    var openInPrusaSlicerAfterExport = true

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

    var issues: [ValidationIssue] { LithophaneValidator.check(settings, printer: printer) }
    var hasBlockingIssue: Bool { issues.contains { $0.severity == .error } }
    var canExport: Bool { grayImage != nil && !hasBlockingIssue && !isExporting }

    /// Aktueller Bildausschnitt in normierten Koordinaten des Fotos.
    var cropRect: NormalizedRect {
        guard let image = grayImage else { return .full }
        let area = settings.imageAreaMM
        return settings.crop.rect(imageAspect: image.aspectRatio, targetAspect: area.width / area.height)
    }

    static var prusaSlicerURL: URL? {
        let candidates = ["/Applications/PrusaSlicer.app",
                          "/Applications/Original Prusa Drivers/PrusaSlicer.app",
                          NSHomeDirectory() + "/Applications/PrusaSlicer.app"]
        return candidates.map { URL(fileURLWithPath: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    // MARK: - Foto laden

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

    func load(data: Data, name: String) {
        guard let image = ImageImport.cgImage(from: data), let gray = ImageImport.grayImage(from: image) else {
            errorMessage = "Das Bild konnte nicht gelesen werden. Unterstützt werden z. B. JPEG, HEIC, PNG und TIFF."
            return
        }
        sourceImage = image
        grayImage = gray
        sourceName = name
        settings.crop = CropSettings()
        statusMessage = nil
        if keepPhotoAspect { adjustHeightToPhoto() }
        scheduleUpdate(immediately: true)
    }

    /// Nimmt ein per Drag & Drop abgelegtes Foto an (Finder, Fotos-App, Browser).
    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in self.load(url: url) }
            }
            return true
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data else { return }
                Task { @MainActor in self.load(data: data, name: "Foto") }
            }
            return true
        }
        return false
    }

    // MARK: - Einstellungen

    /// Setzt die Höhe so, dass das ganze Foto ohne Beschnitt hineinpasst.
    func adjustHeightToPhoto() {
        guard let image = grayImage else { return }
        let border = settings.borderWidthMM
        let innerWidth = max(1, settings.widthMM - 2 * border)
        let height = innerWidth / image.aspectRatio + 2 * border
        let rounded = (height * 10).rounded() / 10
        if abs(rounded - settings.heightMM) > 0.05 { settings.heightMM = rounded }
    }

    func apply(template: LithoTemplate) {
        let crop = settings.crop
        settings = template.settings
        settings.crop = crop
        keepPhotoAspect = false
    }

    func apply(filamentID: String) {
        settings.apply(filament: FilamentPreset.preset(id: filamentID))
    }

    /// Verschiebt den Ausschnitt ausgehend von `start` um einen Bruchteil der Fotogröße.
    func moveCrop(from start: CropSettings, dx: Double, dy: Double) {
        guard let image = grayImage else { return }
        var crop = start
        crop.centerX = start.centerX + dx
        crop.centerY = start.centerY + dy
        // Mittelpunkt auf den tatsächlich möglichen Bereich begrenzen
        let area = settings.imageAreaMM
        let r = crop.rect(imageAspect: image.aspectRatio, targetAspect: area.width / area.height)
        crop.centerX = r.x + r.width / 2
        crop.centerY = r.y + r.height / 2
        settings.crop = crop
    }

    // MARK: - Vorschau

    /// Berechnet Durchlicht-Bild und 3D-Vorschau neu (verzögert, damit Schieberegler flüssig bleiben).
    func scheduleUpdate(immediately: Bool = false) {
        updateTask?.cancel()
        guard let image = grayImage else {
            backlitImage = nil
            previewMesh = nil
            return
        }
        let settings = self.settings
        isUpdating = true
        updateTask = Task {
            if !immediately {
                try? await Task.sleep(for: .milliseconds(250))
            }
            if Task.isCancelled { return }
            let result = await Task.detached(priority: .userInitiated) {
                Self.buildPreview(image: image, settings: settings)
            }.value
            if Task.isCancelled { return }
            self.backlitImage = ImageImport.cgImage(from: result.backlit)
            self.previewMesh = result.mesh
            self.meshRevision += 1
            self.isUpdating = false
        }
    }

    nonisolated private static func buildPreview(image: GrayImage, settings: LithophaneSettings) -> PreviewResult {
        let area = settings.widthMM * settings.heightMM
        // Durchlicht-Bild: fein (bis ca. 600 000 Punkte)
        let backlitResolution = max(settings.resolutionMM, (area / 600_000).squareRoot())
        let fine = FlatLithophaneBuilder.heightMap(from: image, settings: settings, resolutionMM: backlitResolution)
        let backlit = fine.backlitPreview(attenuationPerMM: settings.filament.attenuationPerMM,
                                          minThicknessMM: settings.minThicknessMM)
        // 3D-Modell: gröber (bis ca. 120 000 Punkte), damit die Ansicht flüssig bleibt
        let meshResolution = max(settings.resolutionMM, (area / 120_000).squareRoot())
        let coarse = FlatLithophaneBuilder.heightMap(from: image, settings: settings, resolutionMM: meshResolution)
        let mesh = FlatLithophaneBuilder.mesh(from: coarse).centeredOnBed()
        return PreviewResult(backlit: backlit, mesh: mesh)
    }

    // MARK: - Export

    var defaultFileName: String {
        let base = sourceName.isEmpty ? "Lithophanie" : sourceName
        return "\(base) \(Int(settings.widthMM.rounded()))x\(Int(settings.heightMM.rounded()))mm"
    }

    func export(_ format: ExportFormat) {
        guard let image = grayImage, canExport else { return }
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
                        data = LithophaneExport.threeMF(image: image, settings: settings, name: name, printer: printer)
                    case .stl:
                        data = LithophaneExport.stl(image: image, settings: settings, name: name)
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
}
