import Foundation

/// Dickenkarte einer Lithophanie: für jeden Rasterpunkt die Materialdicke in Millimetern.
/// Zeile 0 ist die obere Bildkante.
public struct HeightMap: Sendable {
    public let columns: Int
    public let rows: Int
    public let widthMM: Double
    public let heightMM: Double
    public var thickness: [Float]

    public init(columns: Int, rows: Int, widthMM: Double, heightMM: Double, thickness: [Float]) {
        precondition(columns >= 2 && rows >= 2 && thickness.count == columns * rows)
        self.columns = columns
        self.rows = rows
        self.widthMM = widthMM
        self.heightMM = heightMM
        self.thickness = thickness
    }

    public subscript(column: Int, row: Int) -> Float { thickness[row * columns + column] }

    public var spacingX: Double { widthMM / Double(columns - 1) }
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

/// Erzeugt flache Lithophanien: Foto → Dickenkarte → geschlossenes 3D-Netz.
public enum FlatLithophaneBuilder {
    /// Rechnet ein Foto in eine Dickenkarte um.
    /// - Parameter resolutionMM: überschreibt die Auflösung aus den Einstellungen (z. B. gröber für die Vorschau).
    public static func heightMap(from image: GrayImage, settings s: LithophaneSettings,
                                 resolutionMM: Double? = nil) -> HeightMap {
        let res = max(0.05, resolutionMM ?? s.resolutionMM)
        let width = max(2, s.widthMM)
        let height = max(2, s.heightMM)
        let border = max(0, min(s.borderWidthMM, min(width, height) / 2 - 0.5))
        let innerW = width - 2 * border
        let innerH = height - 2 * border

        // 1. Ausschnitt passend zum Seitenverhältnis der Bildfläche
        let rect = s.crop.rect(imageAspect: image.aspectRatio, targetAspect: innerW / innerH)
        var picture = image.cropped(to: rect)

        // 2. Auf das Raster der Bildfläche skalieren und aufbereiten
        let innerCols = max(2, Int((innerW / res).rounded()) + 1)
        let innerRows = max(2, Int((innerH / res).rounded()) + 1)
        picture = picture.resampled(width: innerCols, height: innerRows)
        if s.mirror { picture = picture.mirroredHorizontally() }
        picture = picture.applying(s.tone)
        picture = picture.blurred(sigma: s.smoothingMM / res)

        // 3. Helligkeit → Dicke (dunkel = dick)
        let columns = max(2, Int((width / res).rounded()) + 1)
        let rows = max(2, Int((height / res).rounded()) + 1)
        let sx = width / Double(columns - 1)
        let sy = height / Double(rows - 1)
        let tMin = Float(min(s.minThicknessMM, s.maxThicknessMM))
        let tMax = Float(max(s.minThicknessMM, s.maxThicknessMM))
        let tBorder = Float(s.effectiveBorderThicknessMM)
        let eps = 1e-6

        var thickness = [Float](repeating: 0, count: columns * rows)
        for j in 0..<rows {
            let yTop = Double(j) * sy
            let rowInBorder = border > 0 && (yTop < border - eps || yTop > height - border + eps)
            let v = Float((yTop - border) / innerH)
            for i in 0..<columns {
                let x = Double(i) * sx
                let index = j * columns + i
                if rowInBorder || (border > 0 && (x < border - eps || x > width - border + eps)) {
                    thickness[index] = tBorder
                } else {
                    let u = Float((x - border) / innerW)
                    let lum = picture.sample(u: u, v: v)
                    thickness[index] = tMin + (1 - lum) * (tMax - tMin)
                }
            }
        }
        return HeightMap(columns: columns, rows: rows, widthMM: width, heightMM: height, thickness: thickness)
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
