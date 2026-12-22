import Foundation

// MARK: - Serienmodus

/// Ein Foto der Serie. Jedes Foto wird ein eigenes Stück (flaches Bild oder ganze Lampe).
public struct SeriesItem: Sendable {
    public var name: String
    public var photo: PhotoInput

    public init(name: String, photo: PhotoInput) {
        self.name = name
        self.photo = photo
    }
}

/// Wie die Serie auf Dateien verteilt wird.
public enum SeriesLayout: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Druckplatten so voll wie möglich, eine 3MF pro Platte
    case fillPlates
    /// Eine 3MF pro Foto
    case onePerFile

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fillPlates: return "Druckplatten füllen"
        case .onePerFile: return "Eine Datei pro Foto"
        }
    }
}

/// Größe flacher Bilder in der Serie.
public enum SeriesSizeMode: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Alle genau im Vorlagenformat (Fotos werden beschnitten)
    case fixed
    /// Hochformat-Fotos bekommen das gedrehte Format (z. B. 100 × 150 statt 150 × 100)
    case rotate
    /// Breite fest, Höhe aus dem Seitenverhältnis des Fotos (kein Beschnitt)
    case fromPhoto

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fixed: return "Format fest"
        case .rotate: return "Hoch/quer drehen"
        case .fromPhoto: return "Höhe aus dem Foto"
        }
    }
}

public struct SeriesOptions: Codable, Sendable, Equatable {
    public var layout: SeriesLayout = .fillPlates
    public var sizeMode: SeriesSizeMode = .rotate
    /// Exemplare je Foto
    public var copies = 1

    public init() {}
}

/// Eine fertig gerechnete Datei der Serie.
public struct SeriesFile: Sendable {
    public var name: String
    public var objects: [PrintObject]
}

public enum SeriesBuilder {
    /// Einstellungen für ein einzelnes Foto der Serie (Format ggf. gedreht oder aus dem Foto).
    public static func settings(for photo: PhotoInput, base: LithophaneSettings,
                                options: SeriesOptions) -> LithophaneSettings {
        settings(aspectRatio: photo.image.aspectRatio, base: base, options: options)
    }

    /// Wie oben, braucht vom Foto aber nur das Seitenverhältnis (Breite/Höhe).
    public static func settings(aspectRatio aspect: Double, base: LithophaneSettings,
                                options: SeriesOptions) -> LithophaneSettings {
        var s = base
        guard s.shape == .flat else { return s }
        switch options.sizeMode {
        case .fixed:
            break
        case .rotate:
            let templateLandscape = s.widthMM >= s.heightMM
            let photoLandscape = aspect >= 1
            if templateLandscape != photoLandscape && abs(s.widthMM - s.heightMM) > 0.01 {
                swap(&s.widthMM, &s.heightMM)
            }
        case .fromPhoto:
            let border = s.borderWidthMM
            let innerWidth = max(1, s.widthMM - 2 * border)
            s.heightMM = ((innerWidth / aspect + 2 * border) * 10).rounded() / 10
        }
        return s
    }

    /// Hinweise für die ganze Serie (je Hinweis nur einmal).
    public static func issues(items: [SeriesItem], base: LithophaneSettings, options: SeriesOptions,
                              printer: PrinterProfile = .mk4) -> [ValidationIssue] {
        issues(aspectRatios: items.map(\.photo.image.aspectRatio), base: base, options: options, printer: printer)
    }

    /// Wie oben, braucht von den Fotos aber nur die Seitenverhältnisse.
    public static func issues(aspectRatios: [Double], base: LithophaneSettings, options: SeriesOptions,
                              printer: PrinterProfile = .mk4) -> [ValidationIssue] {
        var seen = Set<String>()
        var result = [ValidationIssue]()
        let variants = aspectRatios.isEmpty
            ? [base] : aspectRatios.map { settings(aspectRatio: $0, base: base, options: options) }
        for s in variants {
            for issue in LithophaneValidator.check(s, printer: printer) where seen.insert(issue.message).inserted {
                result.append(issue)
            }
        }
        if options.copies < 1 {
            result.append(.init(.error, "Mindestens ein Exemplar je Foto."))
        }
        return result
    }

    /// Grundflächen aller Druckteile eines Stücks (ohne das Netz zu bauen, für die Schätzung).
    static func footprints(_ s: LithophaneSettings) -> [(Double, Double)] {
        var result: [(Double, Double)]
        if s.shape == .box && s.box.construction == .panels {
            result = BoxLithophaneBuilder.panelFootprints(s)
        } else {
            let size = s.printSizeMM
            result = [(size.x, size.y)]
        }
        for part in LampPartsBuilder.printObjects(s, name: "") {
            result.append((Double(part.mesh.size.x), Double(part.mesh.size.y)))
        }
        return result
    }

    /// Abstand zwischen Teilen: stehende Platten haben einen Brim und brauchen mehr Platz.
    static func gap(_ s: LithophaneSettings) -> Double {
        let upright = (s.shape == .flat || (s.shape == .box && s.box.construction == .panels)) && s.orientation == .upright
        return upright ? 12 : 8
    }

    /// Verteilt Teile der Reihe nach auf Druckplatten. Ergebnis: Plattennummer je Teil.
    static func assign(_ parts: [(Double, Double)], printer: PrinterProfile, gap: Double) -> [Int] {
        var plate = 0
        var current = [(Double, Double)]()
        var result = [Int]()
        for part in parts {
            if !current.isEmpty && !BedPacking.pack(current + [part], printer: printer, gap: gap).fits {
                plate += 1
                current = []
            }
            current.append(part)
            result.append(plate)
        }
        return result
    }

    /// Geschätzte Zahl der Dateien.
    public static func estimatedFileCount(items: [SeriesItem], base: LithophaneSettings, options: SeriesOptions,
                                          printer: PrinterProfile = .mk4) -> Int {
        estimatedFileCount(aspectRatios: items.map(\.photo.image.aspectRatio), base: base, options: options,
                           printer: printer)
    }

    /// Wie oben, braucht von den Fotos aber nur die Seitenverhältnisse.
    public static func estimatedFileCount(aspectRatios: [Double], base: LithophaneSettings, options: SeriesOptions,
                                          printer: PrinterProfile = .mk4) -> Int {
        let copies = max(1, options.copies)
        switch options.layout {
        case .onePerFile:
            return aspectRatios.count * copies
        case .fillPlates:
            var parts = [(Double, Double)]()
            for aspect in aspectRatios {
                let s = settings(aspectRatio: aspect, base: base, options: options)
                let f = footprints(s)
                for _ in 0..<copies { parts += f }
            }
            guard !parts.isEmpty else { return 0 }
            return (assign(parts, printer: printer, gap: gap(base)).last ?? 0) + 1
        }
    }

    /// Rechnet die Serie und gibt jede Datei sofort weiter, damit nicht alle Netze gleichzeitig im Speicher liegen.
    /// - Parameters:
    ///   - title: Name der Serie (für Plattendateien)
    ///   - progress: (fertige Stücke, alle Stücke)
    ///   - isCancelled: bricht nach dem aktuellen Stück ab
    ///   - emit: bekommt jede fertige Datei
    /// - Returns: Zahl der Dateien
    @discardableResult
    public static func run(items: [SeriesItem], base: LithophaneSettings, options: SeriesOptions,
                           printer: PrinterProfile = .mk4, title: String,
                           resolutionMM: Double? = nil,
                           progress: (Int, Int) -> Void = { _, _ in },
                           isCancelled: () -> Bool = { false },
                           emit: (SeriesFile) throws -> Void) throws -> Int {
        let copies = max(1, options.copies)
        let total = items.count * copies
        var usedNames = Set<String>()
        func unique(_ name: String) -> String {
            var candidate = name
            var n = 2
            while !usedNames.insert(candidate.lowercased()).inserted {
                candidate = "\(name) (\(n))"
                n += 1
            }
            return candidate
        }

        var fileCount = 0
        var plate = [PrintObject]()
        let plateGap = gap(base)
        func flushPlate() throws {
            guard !plate.isEmpty else { return }
            fileCount += 1
            let placements = BedPacking.pack(plate.map { (Double($0.mesh.size.x), Double($0.mesh.size.y)) },
                                             printer: printer, gap: plateGap)
            for (i, p) in placements.positions.enumerated() { plate[i].position = p }
            try emit(SeriesFile(name: unique("\(title) Platte \(fileCount)"), objects: plate))
            plate = []
        }

        var done = 0
        progress(0, total)
        outer: for item in items {
            if isCancelled() { break outer }
            let s = settings(for: item.photo, base: base, options: options)
            // einmal rechnen, Kopien bekommen nur einen anderen Namen
            let computed = LithophaneBuilder.printObjects(photos: [item.photo], settings: s, name: item.name,
                                                          printer: printer, resolutionMM: resolutionMM)
            for copy in 0..<copies {
                if isCancelled() { break outer }
                let name = copies > 1 ? "\(item.name) \(copy + 1)" : item.name
                var objects = computed
                if copies > 1 {
                    for i in objects.indices {
                        objects[i].name = name + objects[i].name.dropFirst(item.name.count)
                    }
                }
                switch options.layout {
                case .onePerFile:
                    fileCount += 1
                    try emit(SeriesFile(name: unique(name), objects: objects))
                case .fillPlates:
                    for index in objects.indices {
                        objects[index].position = nil
                        let candidate = plate + [objects[index]]
                        if !plate.isEmpty && !BedPacking.pack(candidate.map { (Double($0.mesh.size.x), Double($0.mesh.size.y)) },
                                                              printer: printer, gap: plateGap).fits {
                            try flushPlate()
                        }
                        plate.append(objects[index])
                    }
                }
                done += 1
                progress(done, total)
            }
        }
        try flushPlate()
        return fileCount
    }

    /// Dateiname ohne Zeichen, die macOS oder Windows nicht mögen.
    public static func safeFileName(_ name: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let cleaned = name.components(separatedBy: forbidden).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Lithophanie" : cleaned
    }
}
