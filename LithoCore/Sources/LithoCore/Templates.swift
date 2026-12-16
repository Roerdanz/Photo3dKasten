import Foundation

/// Eine gespeicherte Vorlage, z. B. „Bild 10×15 hochkant“.
/// Später auch für Lampenschirme und den Serienmodus gedacht.
public struct LithoTemplate: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var settings: LithophaneSettings

    public init(id: UUID = UUID(), name: String, settings: LithophaneSettings) {
        self.id = id
        self.name = name
        self.settings = settings
    }

    /// Mitgelieferte Größen für flache Bilder (Breite × Höhe in mm, inklusive Rahmen).
    public static let builtIn: [LithoTemplate] = ([
        ("Klein 80 × 60", 80, 60),
        ("Postkarte 150 × 100", 150, 100),
        ("Foto 10 × 15 hochkant", 100, 150),
        ("Foto 13 × 18 quer", 180, 130),
        ("Quadrat 100 × 100", 100, 100),
        ("Groß 200 × 150", 200, 150),
    ] as [(String, Double, Double)]).map { name, w, h in
        var s = LithophaneSettings()
        s.widthMM = w
        s.heightMM = h
        return LithoTemplate(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", Int(w * 1000 + h)))!,
                             name: name, settings: s)
    }
}

/// Bequeme Exportfunktionen für eine einzelne Lithophanie.
public enum LithophaneExport {
    public static func stl(image: GrayImage, settings: LithophaneSettings, name: String) -> Data {
        STLWriter.data(for: FlatLithophaneBuilder.build(from: image, settings: settings), name: name)
    }

    public static func threeMF(image: GrayImage, settings: LithophaneSettings, name: String,
                               printer: PrinterProfile = .mk4) -> Data {
        let mesh = FlatLithophaneBuilder.build(from: image, settings: settings)
        let object = PrintObject(name: name, mesh: mesh,
                                 slicerSettings: PrusaSlicerSettings.lithophane(orientation: settings.orientation))
        return ThreeMFWriter.data(objects: [object], printer: printer, title: name)
    }
}
