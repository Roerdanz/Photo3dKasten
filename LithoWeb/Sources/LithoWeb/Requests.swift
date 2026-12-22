import Foundation
import LithoCore

/// Ein Foto in einer Anfrage. Die Pixel liegen schon im `PhotoStore`.
struct PhotoRequest: Decodable {
    var id: Int32
    var name: String
    var width: Int
    var height: Int
    var crop: CropSettings
    var tone: ToneCurve?

    var aspectRatio: Double { Double(width) / Double(max(1, height)) }
}

/// Eine Anfrage der Oberfläche: der komplette Zustand plus die gewünschte Aktion.
struct Request: Decodable {
    enum Operation: String, Decodable { case meta, info, preview, threeMF, stl, series }

    var op: Operation
    var settings = LithophaneSettings()
    var photos = [PhotoRequest]()
    /// Index des ausgewählten Fotos
    var selected: Int?
    var printerID = PrinterProfile.mk4.id
    var seriesMode = false
    var seriesOptions = SeriesOptions()

    private enum CodingKeys: String, CodingKey {
        case op, settings, photos, selected, printerID, seriesMode, seriesOptions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        op = try c.decode(Operation.self, forKey: .op)
        settings = try c.decodeIfPresent(LithophaneSettings.self, forKey: .settings) ?? settings
        photos = try c.decodeIfPresent([PhotoRequest].self, forKey: .photos) ?? photos
        selected = try c.decodeIfPresent(Int.self, forKey: .selected)
        printerID = try c.decodeIfPresent(String.self, forKey: .printerID) ?? printerID
        seriesMode = try c.decodeIfPresent(Bool.self, forKey: .seriesMode) ?? seriesMode
        seriesOptions = try c.decodeIfPresent(SeriesOptions.self, forKey: .seriesOptions) ?? seriesOptions
    }

    var printer: PrinterProfile { PrinterProfile.all.first { $0.id == printerID } ?? .mk4 }

    var selectedPhoto: PhotoRequest? {
        guard let selected, photos.indices.contains(selected) else { return nil }
        return photos[selected]
    }

    /// Einstellungen für die Vorschau: in der Serie für das ausgewählte Foto (Format ggf. gedreht).
    var effectiveSettings: LithophaneSettings {
        guard seriesMode, let photo = selectedPhoto else { return settings }
        return SeriesBuilder.settings(aspectRatio: photo.aspectRatio, base: settings, options: seriesOptions)
    }

    /// Fotos, die in das Modell eingehen: flach nur das ausgewählte, rund alle, eckig die ersten vier.
    var activePhotos: [PhotoRequest] {
        if seriesMode || settings.shape == .flat { return selectedPhoto.map { [$0] } ?? [] }
        return LithophaneLayout.maxPhotos(for: settings.shape).map { Array(photos.prefix($0)) } ?? photos
    }

    /// Seitenverhältnis der Bildfläche des ausgewählten Fotos.
    var selectedRegionAspect: Double {
        let regions = LithophaneLayout.regions(for: effectiveSettings, photoCount: max(1, activePhotos.count))
        let index = seriesMode || settings.shape == .flat ? 0 : min(selected ?? 0, regions.count - 1)
        return regions[max(0, index)].aspectRatio
    }

    var issues: [ValidationIssue] {
        seriesMode
            ? SeriesBuilder.issues(aspectRatios: photos.map(\.aspectRatio), base: settings, options: seriesOptions,
                                   printer: printer)
            : LithophaneValidator.check(settings, printer: printer)
    }

    private static func mm(_ value: Double) -> Int { Int(value.rounded()) }

    /// Dateiname ohne Endung, wie in der Mac-App.
    var fileName: String {
        let name: String
        switch settings.shape {
        case .flat:
            name = "\(selectedPhoto?.name ?? "Lithophanie") \(Self.mm(settings.widthMM))x\(Self.mm(settings.heightMM))mm"
        case .cylinder:
            let base = photos.count == 1 ? photos[0].name : "Lampe"
            name = "\(base) rund D\(Self.mm(settings.printSizeMM.x))x\(Self.mm(settings.cylinder.heightMM))mm"
        case .box:
            let b = settings.box
            let kind = b.construction == .panels ? "Steckplatten" : "eckig"
            name = "Lampe \(kind) \(Self.mm(b.baseWidthMM))x\(Self.mm(b.baseDepthMM))x\(Self.mm(b.heightMM))mm"
        }
        return SeriesBuilder.safeFileName(name)
    }

    var seriesTitle: String {
        switch settings.shape {
        case .flat: return "Serie \(Self.mm(settings.widthMM))x\(Self.mm(settings.heightMM))mm"
        case .cylinder: return "Serie Lampen rund"
        case .box: return "Serie Lampen eckig"
        }
    }
}
