import Foundation
import LithoCore

struct Choice: Encodable {
    var id: String
    var name: String

    static func list<T: RawRepresentable>(_ values: [T], _ name: (T) -> String) -> [Choice] where T.RawValue == String {
        values.map { Choice(id: $0.rawValue, name: name($0)) }
    }
}

struct IssueReply: Encodable {
    var severity: String
    var message: String

    init(_ issue: ValidationIssue) {
        switch issue.severity {
        case .error: severity = "error"
        case .warning: severity = "warning"
        case .info: severity = "info"
        }
        message = issue.message
    }
}

/// Alles, was die Oberfläche einmal beim Start braucht: Standardwerte und Auswahllisten aus dem Kern.
struct MetaReply: Encodable {
    struct Light: Encodable {
        var id: String
        var name: String
        var bulbDiameterMM: Double
        var bulbHeightMM: Double
        var holderDiameterMM: Double
        var holeDiameterMM: Double

        init(_ light: LightSource) {
            var lamp = LampSettings()
            lamp.lightSource = light
            id = light.rawValue
            name = light.displayName
            bulbDiameterMM = lamp.bulbDiameterMM
            bulbHeightMM = lamp.bulbHeightMM
            holderDiameterMM = lamp.holderDiameterMM
            holeDiameterMM = lamp.holeDiameterMM
        }
    }

    var settings = LithophaneSettings()
    var seriesOptions = SeriesOptions()
    var templates = LithoTemplate.builtIn
    var filaments = FilamentPreset.all
    var printers = PrinterProfile.all
    var lights = LightSource.allCases.map(Light.init)
    var shapes = Choice.list(LithophaneShape.allCases) { $0.displayName }
    var constructions = Choice.list(BoxConstruction.allCases) { $0.displayName }
    var orientations = Choice.list(PrintOrientation.allCases) { $0.displayName }
    var seriesLayouts = Choice.list(SeriesLayout.allCases) { $0.displayName }
    var seriesSizeModes = Choice.list(SeriesSizeMode.allCases) { $0.displayName }
}

/// Abgeleitete Werte zum aktuellen Zustand (schnell, ohne Netz).
struct InfoReply: Encodable {
    var issues: [IssueReply]
    var widthMM: Double
    var heightMM: Double
    var sizeX: Double
    var sizeY: Double
    var sizeZ: Double
    var totalThicknessMM: Double
    var regionAspect: Double
    var fileCount: Int
    var fileName: String
    var seriesTitle: String

    init(_ r: Request) {
        let s = r.effectiveSettings
        let size = s.printSizeMM
        issues = r.issues.map(IssueReply.init)
        widthMM = s.widthMM
        heightMM = s.heightMM
        (sizeX, sizeY, sizeZ) = (size.x, size.y, size.z)
        totalThicknessMM = s.totalThicknessMM
        regionAspect = r.selectedRegionAspect
        fileCount = r.seriesMode
            ? SeriesBuilder.estimatedFileCount(aspectRatios: r.photos.map(\.aspectRatio), base: r.settings,
                                               options: r.seriesOptions, printer: r.printer)
            : 1
        fileName = r.fileName
        seriesTitle = r.seriesTitle
    }
}

struct PreviewReply: Encodable {
    var backlitWidth: Int
    var backlitHeight: Int
}

struct FilesReply: Encodable {
    var files: Int
}

struct ErrorReply: Encodable {
    var error: String
}
