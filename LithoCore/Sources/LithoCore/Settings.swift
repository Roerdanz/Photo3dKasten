import Foundation

// MARK: - Tonwertkurve

/// Helligkeit, Kontrast und Gamma. Wirkt auf das Graustufenbild, bevor es in Dicken umgerechnet wird.
public struct ToneCurve: Codable, Sendable, Equatable {
    /// -1 … +1, 0 = unverändert
    public var brightness: Double = 0
    /// 0,2 … 3, 1 = unverändert
    public var contrast: Double = 1
    /// 0,3 … 3, 1 = unverändert. Werte > 1 hellen die Mitteltöne auf.
    public var gamma: Double = 1
    /// Kehrt hell und dunkel um (Negativ).
    public var invert: Bool = false

    public init(brightness: Double = 0, contrast: Double = 1, gamma: Double = 1, invert: Bool = false) {
        self.brightness = brightness
        self.contrast = contrast
        self.gamma = gamma
        self.invert = invert
    }

    public var isIdentity: Bool {
        brightness == 0 && contrast == 1 && gamma == 1 && !invert
    }

    public func apply(_ value: Float) -> Float {
        var v = Double(value)
        if invert { v = 1 - v }
        v = (v - 0.5) * contrast + 0.5 + brightness
        v = max(0, min(1, v))
        if gamma != 1 { v = pow(v, 1 / max(0.05, gamma)) }
        return Float(max(0, min(1, v)))
    }
}

// MARK: - Ausschnitt

/// Bildausschnitt: Das Foto wird auf das Seitenverhältnis der Lithophanie zugeschnitten.
/// `zoom` 1 = größtmöglicher Ausschnitt, `centerX/centerY` verschieben ihn (0…1).
public struct CropSettings: Codable, Sendable, Equatable {
    public var zoom: Double = 1
    public var centerX: Double = 0.5
    public var centerY: Double = 0.5

    public init(zoom: Double = 1, centerX: Double = 0.5, centerY: Double = 0.5) {
        self.zoom = zoom
        self.centerX = centerX
        self.centerY = centerY
    }

    /// Normiertes Ausschnittsrechteck für ein Bild mit `imageAspect` (Breite/Höhe),
    /// das auf `targetAspect` zugeschnitten werden soll.
    public func rect(imageAspect: Double, targetAspect: Double) -> NormalizedRect {
        var w = 1.0, h = 1.0
        if imageAspect > targetAspect {
            w = targetAspect / imageAspect
        } else {
            h = imageAspect / targetAspect
        }
        let z = max(1, zoom)
        w /= z
        h /= z
        let x = max(0, min(1 - w, centerX - w / 2))
        let y = max(0, min(1 - h, centerY - h / 2))
        return NormalizedRect(x: x, y: y, width: w, height: h)
    }
}

// MARK: - Druckausrichtung

public enum PrintOrientation: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Hochkant stehend – beste Detailauflösung, braucht einen Brim.
    case upright
    /// Flach liegend – einfacher und stabiler, etwas gröbere Details.
    case flat

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .upright: return "Stehend (beste Qualität)"
        case .flat: return "Liegend (einfacher)"
        }
    }
}

// MARK: - Filament-Vorlagen

/// Startwerte für ein Filament. Die richtigen Werte hängen vom konkreten Filament ab:
/// am besten einmal einen Testdruck machen und dann anpassen.
public struct FilamentPreset: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var minThicknessMM: Double
    public var maxThicknessMM: Double
    /// Wie stark Licht pro Millimeter gedämpft wird (für die Durchlicht-Vorschau).
    public var attenuationPerMM: Double

    public init(id: String, name: String, minThicknessMM: Double, maxThicknessMM: Double, attenuationPerMM: Double) {
        self.id = id
        self.name = name
        self.minThicknessMM = minThicknessMM
        self.maxThicknessMM = maxThicknessMM
        self.attenuationPerMM = attenuationPerMM
    }

    public static let whitePLA = FilamentPreset(id: "pla-white", name: "Weißes PLA",
                                                minThicknessMM: 0.8, maxThicknessMM: 3.0, attenuationPerMM: 1.4)
    public static let whitePETG = FilamentPreset(id: "petg-white", name: "Weißes PETG",
                                                 minThicknessMM: 0.8, maxThicknessMM: 3.4, attenuationPerMM: 1.1)
    public static let naturalPLA = FilamentPreset(id: "pla-natural", name: "Naturfarbenes PLA (durchscheinend)",
                                                  minThicknessMM: 1.0, maxThicknessMM: 4.0, attenuationPerMM: 0.8)

    public static let all: [FilamentPreset] = [.whitePLA, .whitePETG, .naturalPLA]

    public static func preset(id: String) -> FilamentPreset {
        all.first { $0.id == id } ?? .whitePLA
    }
}

// MARK: - Form

public enum LithophaneShape: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Flaches Bild
    case flat
    /// Runder Lampenschirm (Zylindermantel), Relief außen, glatte Innenwand
    case cylinder
    /// Eckiger Lampenschirm (Quadermantel), ein Foto pro Seite
    case box

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .flat: return "Flaches Bild"
        case .cylinder: return "Lampe rund"
        case .box: return "Lampe eckig"
        }
    }
}

/// Bauart eines eckigen Schirms.
public enum BoxConstruction: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Ein Stück mit massiven Ecken, wird auf einen Sockel gesteckt
    case onePiece
    /// Vier flache Platten, die in Eckpfosten mit Nuten gesteckt werden
    case panels

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .onePiece: return "Ein Stück"
        case .panels: return "Steckplatten"
        }
    }
}

/// Maße eines eckigen Lampenschirms.
public struct BoxSettings: Codable, Sendable, Equatable {
    /// Innenmaß Breite (links–rechts) bzw. Außenmaß des Sockels, auf den der Schirm gesteckt wird
    public var baseWidthMM: Double = 80
    /// Innenmaß Tiefe (vorne–hinten)
    public var baseDepthMM: Double = 80
    /// Spiel zum Sockel (nur bei „Ein Stück“)
    public var clearanceMM: Double = 0.4
    public var heightMM: Double = 120
    public var rimTopMM: Double = 3
    public var rimBottomMM: Double = 6
    /// Breite des massiven Eckbereichs (Ein Stück), gemessen innen
    public var cornerMM: Double = 6
    public var construction: BoxConstruction = .onePiece
    /// Kantenlänge der Eckpfosten (Steckplatten)
    public var postSizeMM: Double = 12
    /// Wie tief die Platten in die Nut greifen
    public var slotDepthMM: Double = 3
    /// Spiel in der Nut
    public var slotClearanceMM: Double = 0.3

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case baseWidthMM, baseDepthMM, clearanceMM, heightMM, rimTopMM, rimBottomMM, cornerMM
        case construction, postSizeMM, slotDepthMM, slotClearanceMM
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = BoxSettings()
        baseWidthMM = try c.decodeIfPresent(Double.self, forKey: .baseWidthMM) ?? d.baseWidthMM
        baseDepthMM = try c.decodeIfPresent(Double.self, forKey: .baseDepthMM) ?? d.baseDepthMM
        clearanceMM = try c.decodeIfPresent(Double.self, forKey: .clearanceMM) ?? d.clearanceMM
        heightMM = try c.decodeIfPresent(Double.self, forKey: .heightMM) ?? d.heightMM
        rimTopMM = try c.decodeIfPresent(Double.self, forKey: .rimTopMM) ?? d.rimTopMM
        rimBottomMM = try c.decodeIfPresent(Double.self, forKey: .rimBottomMM) ?? d.rimBottomMM
        cornerMM = try c.decodeIfPresent(Double.self, forKey: .cornerMM) ?? d.cornerMM
        construction = try c.decodeIfPresent(BoxConstruction.self, forKey: .construction) ?? d.construction
        postSizeMM = try c.decodeIfPresent(Double.self, forKey: .postSizeMM) ?? d.postSizeMM
        slotDepthMM = try c.decodeIfPresent(Double.self, forKey: .slotDepthMM) ?? d.slotDepthMM
        slotClearanceMM = try c.decodeIfPresent(Double.self, forKey: .slotClearanceMM) ?? d.slotClearanceMM
    }

    /// Lichter Innenraum (Breite, Tiefe)
    public var innerWidthMM: Double { baseWidthMM + clearanceMM }
    public var innerDepthMM: Double { baseDepthMM + clearanceMM }
}

/// Maße eines runden Lampenschirms, der auf einen vorhandenen Sockel gesteckt wird.
public struct CylinderSettings: Codable, Sendable, Equatable {
    /// Außendurchmesser des Sockels bzw. Steckrings, auf den der Schirm gesteckt wird.
    public var baseDiameterMM: Double = 80
    /// Spiel, damit der Schirm leicht aufgesteckt werden kann.
    public var clearanceMM: Double = 0.4
    /// Gesamthöhe des Schirms
    public var heightMM: Double = 120
    /// Massiver Rand oben (Stabilität)
    public var rimTopMM: Double = 3
    /// Massiver Rand unten (Steckrand, sitzt auf dem Sockel)
    public var rimBottomMM: Double = 6
    /// Senkrechter Steg zwischen den Fotos bzw. an der Naht
    public var ribWidthMM: Double = 2

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CylinderSettings()
        baseDiameterMM = try c.decodeIfPresent(Double.self, forKey: .baseDiameterMM) ?? d.baseDiameterMM
        clearanceMM = try c.decodeIfPresent(Double.self, forKey: .clearanceMM) ?? d.clearanceMM
        heightMM = try c.decodeIfPresent(Double.self, forKey: .heightMM) ?? d.heightMM
        rimTopMM = try c.decodeIfPresent(Double.self, forKey: .rimTopMM) ?? d.rimTopMM
        rimBottomMM = try c.decodeIfPresent(Double.self, forKey: .rimBottomMM) ?? d.rimBottomMM
        ribWidthMM = try c.decodeIfPresent(Double.self, forKey: .ribWidthMM) ?? d.ribWidthMM
    }

    private enum CodingKeys: String, CodingKey {
        case baseDiameterMM, clearanceMM, heightMM, rimTopMM, rimBottomMM, ribWidthMM
    }

    public var innerDiameterMM: Double { baseDiameterMM + clearanceMM }
    public var innerRadiusMM: Double { innerDiameterMM / 2 }
}

// MARK: - Einstellungen einer Lithophanie

/// Alle Einstellungen für eine flache Lithophanie. `Codable`, damit sie als Vorlage gespeichert werden können.
public struct LithophaneSettings: Codable, Sendable, Equatable {
    // Grundeinstellungen
    public var widthMM: Double = 100
    public var heightMM: Double = 75
    public var minThicknessMM: Double = 0.8
    public var maxThicknessMM: Double = 3.0
    /// Breite des umlaufenden Rahmens (0 = kein Rahmen)
    public var borderWidthMM: Double = 3
    public var crop = CropSettings()

    // Erweitert
    public var tone = ToneCurve()
    /// Glättung als Radius in Millimetern (0 = aus)
    public var smoothingMM: Double = 0
    /// Abstand der Messpunkte in Millimetern. Kleiner = feiner, aber größere Dateien.
    public var resolutionMM: Double = 0.2
    public var mirror: Bool = false
    /// Dicke des Rahmens; `nil` = so dick wie die maximale Bilddicke.
    public var borderThicknessMM: Double? = nil
    public var orientation: PrintOrientation = .upright
    public var filamentID: String = FilamentPreset.whitePLA.id

    // Form
    public var shape: LithophaneShape = .flat
    public var cylinder = CylinderSettings()
    public var box = BoxSettings()
    public var lamp = LampSettings()

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case widthMM, heightMM, minThicknessMM, maxThicknessMM, borderWidthMM, crop
        case tone, smoothingMM, resolutionMM, mirror, borderThicknessMM, orientation, filamentID
        case shape, cylinder, box, lamp
    }

    /// Fehlende Felder (z. B. aus Vorlagen älterer Versionen) bekommen Standardwerte.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LithophaneSettings()
        widthMM = try c.decodeIfPresent(Double.self, forKey: .widthMM) ?? d.widthMM
        heightMM = try c.decodeIfPresent(Double.self, forKey: .heightMM) ?? d.heightMM
        minThicknessMM = try c.decodeIfPresent(Double.self, forKey: .minThicknessMM) ?? d.minThicknessMM
        maxThicknessMM = try c.decodeIfPresent(Double.self, forKey: .maxThicknessMM) ?? d.maxThicknessMM
        borderWidthMM = try c.decodeIfPresent(Double.self, forKey: .borderWidthMM) ?? d.borderWidthMM
        crop = try c.decodeIfPresent(CropSettings.self, forKey: .crop) ?? d.crop
        tone = try c.decodeIfPresent(ToneCurve.self, forKey: .tone) ?? d.tone
        smoothingMM = try c.decodeIfPresent(Double.self, forKey: .smoothingMM) ?? d.smoothingMM
        resolutionMM = try c.decodeIfPresent(Double.self, forKey: .resolutionMM) ?? d.resolutionMM
        mirror = try c.decodeIfPresent(Bool.self, forKey: .mirror) ?? d.mirror
        borderThicknessMM = try c.decodeIfPresent(Double.self, forKey: .borderThicknessMM)
        orientation = try c.decodeIfPresent(PrintOrientation.self, forKey: .orientation) ?? d.orientation
        filamentID = try c.decodeIfPresent(String.self, forKey: .filamentID) ?? d.filamentID
        shape = try c.decodeIfPresent(LithophaneShape.self, forKey: .shape) ?? d.shape
        cylinder = try c.decodeIfPresent(CylinderSettings.self, forKey: .cylinder) ?? d.cylinder
        box = try c.decodeIfPresent(BoxSettings.self, forKey: .box) ?? d.box
        lamp = try c.decodeIfPresent(LampSettings.self, forKey: .lamp) ?? d.lamp
    }

    /// Außenmaße des fertigen Teils in mm (Breite, Tiefe, Höhe), wie es gedruckt wird.
    public var printSizeMM: (x: Double, y: Double, z: Double) {
        switch shape {
        case .flat:
            switch orientation {
            case .upright: return (widthMM, totalThicknessMM, heightMM)
            case .flat: return (widthMM, heightMM, totalThicknessMM)
            }
        case .cylinder:
            let d = cylinder.innerDiameterMM + 2 * totalThicknessMM
            return (d, d, cylinder.heightMM)
        case .box:
            // Zusammengebaut; bei Steckplatten ragen die Pfosten etwas weiter heraus
            let extra: Double
            switch box.construction {
            case .onePiece: extra = 2 * totalThicknessMM
            case .panels: extra = max(2 * totalThicknessMM, effectiveBorderThicknessMM + box.postSizeMM)
            }
            return (box.innerWidthMM + extra, box.innerDepthMM + extra, box.heightMM)
        }
    }

    public var filament: FilamentPreset { FilamentPreset.preset(id: filamentID) }

    public var effectiveBorderThicknessMM: Double { borderThicknessMM ?? maxThicknessMM }

    /// Breite und Höhe der eigentlichen Bildfläche (ohne Rahmen).
    public var imageAreaMM: (width: Double, height: Double) {
        (max(1, widthMM - 2 * borderWidthMM), max(1, heightMM - 2 * borderWidthMM))
    }

    /// Größte Dicke des Teils.
    public var totalThicknessMM: Double {
        switch shape {
        case .flat:
            return max(maxThicknessMM, borderWidthMM > 0 ? effectiveBorderThicknessMM : 0)
        case .cylinder, .box:
            return max(maxThicknessMM, effectiveBorderThicknessMM)
        }
    }

    /// Übernimmt die Dicken eines Filaments.
    public mutating func apply(filament: FilamentPreset) {
        filamentID = filament.id
        minThicknessMM = filament.minThicknessMM
        maxThicknessMM = filament.maxThicknessMM
    }
}

// MARK: - Drucker

public struct PrinterProfile: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var bedX: Double
    public var bedY: Double
    public var maxZ: Double
    public var nozzleMM: Double
    public var hasMMU: Bool

    public init(id: String, name: String, bedX: Double, bedY: Double, maxZ: Double, nozzleMM: Double, hasMMU: Bool) {
        self.id = id
        self.name = name
        self.bedX = bedX
        self.bedY = bedY
        self.maxZ = maxZ
        self.nozzleMM = nozzleMM
        self.hasMMU = hasMMU
    }

    public static let mk4 = PrinterProfile(id: "mk4", name: "Prusa MK4", bedX: 250, bedY: 210, maxZ: 220,
                                           nozzleMM: 0.4, hasMMU: false)
    public static let mk4sMMU3 = PrinterProfile(id: "mk4s-mmu3", name: "Prusa MK4S + MMU3", bedX: 250, bedY: 210,
                                                maxZ: 220, nozzleMM: 0.4, hasMMU: true)
    public static let all: [PrinterProfile] = [.mk4, .mk4sMMU3]
}
