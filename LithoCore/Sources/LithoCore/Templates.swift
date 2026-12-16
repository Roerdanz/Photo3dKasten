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

    /// Mitgelieferte Vorlagen: flache Bilder (Breite × Höhe inkl. Rahmen) und runde Lampen (Sockel-Ø, Höhe).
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
    } + ([
        ("Lampe rund 12 cm (Sockel Ø 80)", 80, 120),
        ("Lampe rund 15 cm (Sockel Ø 100)", 100, 150),
        ("Windlicht rund 9 cm (Sockel Ø 70)", 70, 90),
    ] as [(String, Double, Double)]).map { name, base, height in
        var s = LithophaneSettings()
        s.shape = .cylinder
        s.cylinder.baseDiameterMM = base
        s.cylinder.heightMM = height
        return LithoTemplate(id: UUID(uuidString: String(format: "00000000-0000-0000-0001-%012d", Int(base * 1000 + height)))!,
                             name: name, settings: s)
    } + ([
        ("Lampe eckig 12 cm (Sockel 80 × 80)", BoxConstruction.onePiece, 80, 120),
        ("Lampe eckig Steckplatten 10 × 10 × 15 cm", BoxConstruction.panels, 100, 150),
    ] as [(String, BoxConstruction, Double, Double)]).map { name, construction, base, height in
        var s = LithophaneSettings()
        s.shape = .box
        s.box.construction = construction
        s.box.baseWidthMM = base
        s.box.baseDepthMM = base
        s.box.heightMM = height
        return LithoTemplate(id: UUID(uuidString: String(format: "00000000-0000-0000-0002-%012d", Int(base * 1000 + height)))!,
                             name: name, settings: s)
    }
}

/// Bequeme Exportfunktionen.
public enum LithophaneExport {
    public static func stl(photos: [PhotoInput], settings: LithophaneSettings, name: String,
                           printer: PrinterProfile = .mk4) -> Data {
        STLWriter.data(for: LithophaneBuilder.build(photos: photos, settings: settings, printer: printer), name: name)
    }

    public static func threeMF(photos: [PhotoInput], settings: LithophaneSettings, name: String,
                               printer: PrinterProfile = .mk4) -> Data {
        let objects = LithophaneBuilder.printObjects(photos: photos, settings: settings, name: name, printer: printer)
        return ThreeMFWriter.data(objects: objects, printer: printer, title: name)
    }

    /// Flache Lithophanie aus einem Foto (Ausschnitt aus `settings.crop`).
    public static func stl(image: GrayImage, settings: LithophaneSettings, name: String) -> Data {
        stl(photos: [PhotoInput(image: image, crop: settings.crop)], settings: settings, name: name)
    }

    /// Flache Lithophanie aus einem Foto (Ausschnitt aus `settings.crop`).
    public static func threeMF(image: GrayImage, settings: LithophaneSettings, name: String,
                               printer: PrinterProfile = .mk4) -> Data {
        threeMF(photos: [PhotoInput(image: image, crop: settings.crop)], settings: settings, name: name,
                printer: printer)
    }
}
