import Foundation

/// Dickenkarte einer Lithophanie: für jeden Rasterpunkt die Materialdicke in Millimetern.
/// Zeile 0 ist die obere Bildkante. Bei `wraps` (Zylinder) schließt die letzte Spalte
/// wieder an die erste an, es gibt also keine doppelte Randspalte.
public struct HeightMap: Sendable {
    public let columns: Int
    public let rows: Int
    public let widthMM: Double
    public let heightMM: Double
    public let wraps: Bool
    public var thickness: [Float]

    public init(columns: Int, rows: Int, widthMM: Double, heightMM: Double, wraps: Bool = false,
                thickness: [Float]) {
        precondition(columns >= 2 && rows >= 2 && thickness.count == columns * rows)
        self.columns = columns
        self.rows = rows
        self.widthMM = widthMM
        self.heightMM = heightMM
        self.wraps = wraps
        self.thickness = thickness
    }

    public subscript(column: Int, row: Int) -> Float { thickness[row * columns + column] }

    public var spacingX: Double { wraps ? widthMM / Double(columns) : widthMM / Double(columns - 1) }
    public var spacingY: Double { heightMM / Double(rows - 1) }

    /// Simuliert, wie die Lithophanie im Gegenlicht aussieht (1 = hell, 0 = dunkel).
    /// Lichtdurchlässigkeit sinkt exponentiell mit der Dicke.
    public func backlitPreview(attenuationPerMM: Double, minThicknessMM: Double) -> GrayImage {
        let k = Float(attenuationPerMM)
        let reference = exp(-k * Float(minThicknessMM))
        let pixels = thickness.map { t -> Float in min(1, exp(-k * t) / reference) }
        return GrayImage(width: columns, height: rows, pixels: pixels)
    }
}

/// Ein Foto mit seinem Ausschnitt und optional eigener Tonwertkurve.
public struct PhotoInput: Sendable {
    public var image: GrayImage
    public var crop: CropSettings
    /// Eigene Helligkeit/Kontrast/Gamma für dieses Foto; `nil` = die gemeinsame aus den Einstellungen.
    public var tone: ToneCurve?

    public init(image: GrayImage, crop: CropSettings = CropSettings(), tone: ToneCurve? = nil) {
        self.image = image
        self.crop = crop
        self.tone = tone
    }
}

/// Ein Rechteck in Millimetern auf der (abgewickelten) Fläche, Ursprung oben links.
public struct MMRect: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var aspectRatio: Double { width / max(0.001, height) }
}

/// Wo auf der (abgewickelten) Fläche welche Fotos liegen.
public enum LithophaneLayout {
    /// Größe der Fläche in mm und ob sie rundum geschlossen ist (Zylinder).
    public static func canvas(for s: LithophaneSettings) -> (width: Double, height: Double, wraps: Bool) {
        switch s.shape {
        case .flat:
            return (max(2, s.widthMM), max(2, s.heightMM), false)
        case .cylinder:
            // Bezugsumfang: Außenseite bei maximaler Dicke
            let radius = s.cylinder.innerRadiusMM + s.maxThicknessMM
            return (2 * Double.pi * radius, max(2, s.cylinder.heightMM), true)
        case .box:
            let sides = BoxLithophaneBuilder.sides(for: s)
            return (sides.reduce(0) { $0 + $1.length }, max(2, s.box.heightMM), true)
        }
    }

    /// Wie viele Fotos die Form aufnehmen kann (`nil` = beliebig viele).
    public static func maxPhotos(for shape: LithophaneShape) -> Int? {
        switch shape {
        case .flat: return 1
        case .cylinder: return nil
        case .box: return 4
        }
    }

    /// Bildflächen für `photoCount` Fotos.
    public static func regions(for s: LithophaneSettings, photoCount: Int) -> [MMRect] {
        let c = canvas(for: s)
        switch s.shape {
        case .flat:
            let border = max(0, min(s.borderWidthMM, min(c.width, c.height) / 2 - 0.5))
            return [MMRect(x: border, y: border, width: c.width - 2 * border, height: c.height - 2 * border)]
        case .cylinder:
            let n = max(1, photoCount)
            let rib = max(0, s.cylinder.ribWidthMM)
            let top = max(0, s.cylinder.rimTopMM)
            let bottom = max(0, s.cylinder.rimBottomMM)
            let height = max(1, c.height - top - bottom)
            let segment = max(1, c.width / Double(n) - rib)
            // Jeder Abschnitt hat links und rechts einen halben Steg; die Naht liegt bei x = 0.
            return (0..<n).map { k in
                MMRect(x: Double(k) * (c.width / Double(n)) + rib / 2, y: top, width: segment, height: height)
            }
        case .box:
            // Je Seite eine Bildfläche, in Koordinaten der abgewickelten Fläche
            var offset = 0.0
            return BoxLithophaneBuilder.sides(for: s).map { side in
                defer { offset += side.length }
                var r = side.imageRegion
                r.x += offset
                return r
            }
        }
    }
}

/// Erzeugt Lithophanien aller Formen: Fotos → Dickenkarte → geschlossenes, druckfertig ausgerichtetes Netz.
public enum LithophaneBuilder {
    /// Dickenkarte der ganzen (bei runden und eckigen Schirmen abgewickelten) Fläche.
    public static func heightMap(photos: [PhotoInput], settings s: LithophaneSettings,
                                 resolutionMM: Double? = nil) -> HeightMap {
        let res = max(0.05, resolutionMM ?? s.resolutionMM)
        if s.shape == .box {
            return BoxLithophaneBuilder.unrolledMap(photos: photos, settings: s, resolutionMM: res)
        }
        let canvas = LithophaneLayout.canvas(for: s)
        let usedPhotos = LithophaneLayout.maxPhotos(for: s.shape).map { Array(photos.prefix($0)) } ?? photos
        let regions = LithophaneLayout.regions(for: s, photoCount: usedPhotos.count)
        return compose(photos: usedPhotos, regions: regions, width: canvas.width, height: canvas.height,
                       wraps: canvas.wraps, settings: s, resolutionMM: res)
    }

    /// Setzt Fotos in Bildflächen einer Dickenkarte; außerhalb gilt die Randdicke.
    public static func compose(photos: [PhotoInput], regions: [MMRect], width: Double, height: Double,
                               wraps: Bool, settings s: LithophaneSettings, resolutionMM res: Double) -> HeightMap {
        let columns = wraps ? max(3, Int((width / res).rounded())) : max(2, Int((width / res).rounded()) + 1)
        let rows = max(2, Int((height / res).rounded()) + 1)
        var map = HeightMap(columns: columns, rows: rows, widthMM: width, heightMM: height, wraps: wraps,
                            thickness: Array(repeating: Float(s.effectiveBorderThicknessMM), count: columns * rows))
        let sx = map.spacingX, sy = map.spacingY
        let tMin = Float(min(s.minThicknessMM, s.maxThicknessMM))
        let tMax = Float(max(s.minThicknessMM, s.maxThicknessMM))
        let eps = 1e-6

        for (photo, rect) in zip(photos, regions) where rect.width > 0 && rect.height > 0 {
            // 1. Ausschnitt passend zum Seitenverhältnis der Bildfläche
            let cropRect = photo.crop.rect(imageAspect: photo.image.aspectRatio, targetAspect: rect.aspectRatio)
            var picture = photo.image.cropped(to: cropRect)
            // 2. Auf das Raster der Bildfläche skalieren und aufbereiten
            let innerCols = max(2, Int((rect.width / res).rounded()) + 1)
            let innerRows = max(2, Int((rect.height / res).rounded()) + 1)
            picture = picture.resampled(width: innerCols, height: innerRows)
            if s.mirror { picture = picture.mirroredHorizontally() }
            picture = picture.applying(photo.tone ?? s.tone)
            picture = picture.blurred(sigma: s.smoothingMM / res)

            // 3. Helligkeit → Dicke (dunkel = dick)
            let i0 = max(0, Int(((rect.x - eps) / sx).rounded(.up)))
            let i1 = min(columns - 1, Int(((rect.x + rect.width + eps) / sx).rounded(.down)))
            let j0 = max(0, Int(((rect.y - eps) / sy).rounded(.up)))
            let j1 = min(rows - 1, Int(((rect.y + rect.height + eps) / sy).rounded(.down)))
            guard i0 <= i1, j0 <= j1 else { continue }
            for j in j0...j1 {
                let v = Float((Double(j) * sy - rect.y) / rect.height)
                for i in i0...i1 {
                    let u = Float((Double(i) * sx - rect.x) / rect.width)
                    let lum = picture.sample(u: u, v: v)
                    map.thickness[j * columns + i] = tMin + (1 - lum) * (tMax - tMin)
                }
            }
        }
        return map
    }

    /// Baut das Netz zur Dickenkarte und richtet es für den Druck aus (mittig, auf Z = 0).
    /// Für flache Bilder und runde Schirme; eckige Schirme brauchen die Fotos (`build`).
    public static func mesh(from map: HeightMap, settings s: LithophaneSettings) -> Mesh {
        switch s.shape {
        case .flat:
            return FlatLithophaneBuilder.oriented(FlatLithophaneBuilder.mesh(from: map), s.orientation)
        case .cylinder:
            return CylinderLithophaneBuilder.mesh(from: map, innerRadiusMM: s.cylinder.innerRadiusMM).centeredOnBed()
        case .box:
            preconditionFailure("Eckige Schirme mit LithophaneBuilder.build bzw. printObjects bauen")
        }
    }

    /// Alle Teile als Druckobjekte, auf dem Druckbett angeordnet.
    public static func printObjects(photos: [PhotoInput], settings s: LithophaneSettings, name: String,
                                    printer: PrinterProfile = .mk4, resolutionMM: Double? = nil) -> [PrintObject] {
        var objects: [PrintObject]
        if s.shape == .box {
            objects = BoxLithophaneBuilder.printObjects(photos: photos, settings: s, name: name, printer: printer,
                                                        resolutionMM: resolutionMM ?? s.resolutionMM)
        } else {
            var mesh = self.mesh(from: heightMap(photos: photos, settings: s, resolutionMM: resolutionMM), settings: s)
            if s.shape == .cylinder { mesh = mesh.centeredOnBed() }
            objects = [PrintObject(name: name, mesh: mesh, slicerSettings: PrusaSlicerSettings.lithophane(for: s))]
        }
        let parts = LampPartsBuilder.printObjects(s, name: name)
        if !parts.isEmpty {
            objects += parts
            let placements = BedPacking.pack(objects.map { (Double($0.mesh.size.x), Double($0.mesh.size.y)) },
                                             printer: printer)
            for (i, p) in placements.positions.enumerated() { objects[i].position = p }
        }
        return objects
    }

    /// Alle Teile als ein Netz in Druckanordnung (für STL).
    public static func build(photos: [PhotoInput], settings: LithophaneSettings,
                             resolutionMM: Double? = nil, printer: PrinterProfile = .mk4) -> Mesh {
        let objects = printObjects(photos: photos, settings: settings, name: "", printer: printer,
                                   resolutionMM: resolutionMM)
        if objects.count == 1 { return objects[0].mesh }
        var merged = Mesh()
        for object in objects {
            let p = object.position ?? (printer.bedX / 2, printer.bedY / 2)
            merged.append(object.mesh.translated(by: Vec3(Float(p.x - printer.bedX / 2), Float(p.y - printer.bedY / 2), 0)))
        }
        return merged
    }

    /// Zusammengebautes Modell zum Anschauen: Y nach oben, Bildseite bzw. Vorderseite zur Kamera (+Z).
    public static func previewMesh(photos: [PhotoInput], settings s: LithophaneSettings,
                                   resolutionMM: Double) -> Mesh {
        switch s.shape {
        case .flat:
            var flat = s
            flat.shape = .flat
            let map = heightMap(photos: photos, settings: flat, resolutionMM: resolutionMM)
            return FlatLithophaneBuilder.mesh(from: map).centeredOnBed()
        case .cylinder:
            let map = heightMap(photos: photos, settings: s, resolutionMM: resolutionMM)
            let height = Float(LampPartsBuilder.assembledHeight(s))
            let shade = CylinderLithophaneBuilder.mesh(from: map, innerRadiusMM: s.cylinder.innerRadiusMM)
            return LampPartsBuilder.assembled(shade: shade, settings: s)
                .mapped { Vec3($0.x, $0.z - height / 2, -$0.y) }
        case .box:
            let height = Float(LampPartsBuilder.assembledHeight(s))
            let shade = BoxLithophaneBuilder.assembledMesh(photos: photos, settings: s, resolutionMM: resolutionMM)
            return LampPartsBuilder.assembled(shade: shade, settings: s)
                .mapped { Vec3($0.x, $0.z - height / 2, -$0.y) }
        }
    }
}

/// Flache Lithophanien.
public enum FlatLithophaneBuilder {
    /// Rechnet ein Foto in eine Dickenkarte um (Ausschnitt aus `settings.crop`).
    /// - Parameter resolutionMM: überschreibt die Auflösung aus den Einstellungen (z. B. gröber für die Vorschau).
    public static func heightMap(from image: GrayImage, settings: LithophaneSettings,
                                 resolutionMM: Double? = nil) -> HeightMap {
        var s = settings
        s.shape = .flat
        return LithophaneBuilder.heightMap(photos: [PhotoInput(image: image, crop: s.crop)], settings: s,
                                           resolutionMM: resolutionMM)
    }

    /// Baut aus einer Dickenkarte einen geschlossenen Körper:
    /// Relief oben (+Z), flache Rückseite auf Z = 0. X nach rechts, Y nach oben.
    /// Von oben (+Z) betrachtet erscheint das Bild seitenrichtig.
    public static func mesh(from map: HeightMap) -> Mesh {
        let nx = map.columns, ny = map.rows
        let sx = Float(map.spacingX), sy = Float(map.spacingY)
        let h = Float(map.heightMM)

        var vertices = [Vec3]()
        vertices.reserveCapacity(nx * ny + 2 * (nx + ny) + 1)
        for j in 0..<ny {
            let y = h - Float(j) * sy
            for i in 0..<nx {
                vertices.append(Vec3(Float(i) * sx, y, map[i, j]))
            }
        }
        func top(_ i: Int, _ j: Int) -> UInt32 { UInt32(j * nx + i) }

        var triangles = [Triangle]()
        triangles.reserveCapacity(2 * (nx - 1) * (ny - 1) + 6 * (nx + ny))

        // Oberseite (Relief)
        for j in 0..<(ny - 1) {
            for i in 0..<(nx - 1) {
                let a = top(i, j), b = top(i + 1, j)         // oben links, oben rechts
                let c = top(i + 1, j + 1), d = top(i, j + 1) // unten rechts, unten links
                triangles.append(Triangle(d, c, b))
                triangles.append(Triangle(d, b, a))
            }
        }

        // Umlaufende Kante, gegen den Uhrzeigersinn (von oben gesehen), beginnend unten links
        var perimeter = [UInt32]()
        perimeter.reserveCapacity(2 * (nx + ny))
        for i in 0..<nx { perimeter.append(top(i, ny - 1)) }               // untere Kante →
        for j in stride(from: ny - 2, through: 0, by: -1) { perimeter.append(top(nx - 1, j)) } // rechte Kante ↑
        for i in stride(from: nx - 2, through: 0, by: -1) { perimeter.append(top(i, 0)) }      // obere Kante ←
        for j in 1..<(ny - 1) { perimeter.append(top(0, j)) }              // linke Kante ↓

        // Rückseite: Kantenpunkte auf Z = 0 plus Mittelpunkt als Fächer
        let bottomStart = UInt32(vertices.count)
        for p in perimeter {
            let v = vertices[Int(p)]
            vertices.append(Vec3(v.x, v.y, 0))
        }
        let center = UInt32(vertices.count)
        vertices.append(Vec3(Float(map.widthMM) / 2, h / 2, 0))

        let n = perimeter.count
        for k in 0..<n {
            let k1 = (k + 1) % n
            let bk = bottomStart + UInt32(k), bk1 = bottomStart + UInt32(k1)
            // Boden (Normale −Z)
            triangles.append(Triangle(center, bk1, bk))
            // Seitenwand (Normale nach außen)
            let tk = perimeter[k], tk1 = perimeter[k1]
            triangles.append(Triangle(bk, bk1, tk1))
            triangles.append(Triangle(bk, tk1, tk))
        }
        return Mesh(vertices: vertices, triangles: triangles)
    }

    /// Dreht das Netz in die Druckausrichtung und stellt es mittig auf das Druckbett.
    /// - `upright`: Bild steht senkrecht (Bildhöhe = Z), Relief zeigt nach −Y (zur Vorderseite des Druckers).
    /// - `flat`: flache Rückseite liegt auf dem Bett, Relief oben.
    public static func oriented(_ mesh: Mesh, _ orientation: PrintOrientation) -> Mesh {
        switch orientation {
        case .flat:
            return mesh.centeredOnBed()
        case .upright:
            // Drehung um +90° um die X-Achse: (x, y, z) → (x, −z, y)
            return mesh.mapped { Vec3($0.x, -$0.z, $0.y) }.centeredOnBed()
        }
    }

    /// Kompletter Ablauf: Foto + Einstellungen → druckfertiges, ausgerichtetes Netz.
    public static func build(from image: GrayImage, settings: LithophaneSettings,
                             resolutionMM: Double? = nil) -> Mesh {
        let map = heightMap(from: image, settings: settings, resolutionMM: resolutionMM)
        return oriented(mesh(from: map), settings.orientation)
    }
}
