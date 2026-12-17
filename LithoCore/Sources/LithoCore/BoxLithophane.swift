import Foundation

/// Eckige Lampenschirme (Quadermantel) mit einem Foto pro Seite.
/// Seiten in Reihenfolge vorne, rechts, hinten, links (gegen den Uhrzeigersinn von oben).
/// - Ein Stück: geschlossene Röhre mit massiven Ecken, Relief außen, glatte Innenwand.
/// - Steckplatten: vier flache Platten und vier Eckpfosten mit Nuten.
public enum BoxLithophaneBuilder {
    public static let sideNames = ["vorne", "rechts", "hinten", "links"]

    /// Eine Seite: Länge (Ein Stück: Innenlänge; Steckplatten: Plattenbreite) und Bildfläche darauf.
    public struct Side: Sendable, Equatable {
        public var index: Int
        public var length: Double
        public var height: Double
        /// Bildfläche in Koordinaten der Seite (von außen gesehen, Ursprung oben links)
        public var imageRegion: MMRect
    }

    /// Dicke der Platten an Rand und Steg (bestimmt die Nutbreite).
    static func borderThickness(_ s: LithophaneSettings) -> Double { s.effectiveBorderThicknessMM }

    /// Innenlänge der Seite `k` und halbe Tiefe senkrecht dazu.
    static func innerLength(_ s: LithophaneSettings, _ k: Int) -> (length: Double, halfDepth: Double) {
        let w = s.box.innerWidthMM, d = s.box.innerDepthMM
        return k % 2 == 0 ? (w, d / 2) : (d, w / 2)
    }

    public static func sides(for s: LithophaneSettings) -> [Side] {
        let b = s.box
        let height = max(2, b.heightMM)
        let top = max(0, b.rimTopMM), bottom = max(0, b.rimBottomMM)
        let imageHeight = max(1, height - top - bottom)
        return (0..<4).map { k in
            let inner = innerLength(s, k).length
            switch b.construction {
            case .onePiece:
                let corner = max(0, min(b.cornerMM, inner / 2 - 1))
                return Side(index: k, length: inner, height: height,
                            imageRegion: MMRect(x: corner / 2, y: top, width: max(1, inner - corner), height: imageHeight))
            case .panels:
                let width = panelWidth(s, k)
                let edge = min(b.slotDepthMM + 1.5, width / 2 - 1)
                return Side(index: k, length: width, height: height,
                            imageRegion: MMRect(x: edge, y: top, width: max(1, width - 2 * edge), height: imageHeight))
            }
        }
    }

    /// Breite einer Steckplatte: reicht bis kurz vor den Nutgrund beider Pfosten.
    static func panelWidth(_ s: LithophaneSettings, _ k: Int) -> Double {
        let b = s.box
        let inner = innerLength(s, k).length
        return max(10, inner + borderThickness(s) - b.postSizeMM + 2 * b.slotDepthMM - 2 * b.slotClearanceMM)
    }

    /// Dickenkarten der vier Seiten. Weniger als vier Fotos werden reihum wiederholt.
    public static func sideMaps(photos: [PhotoInput], settings s: LithophaneSettings,
                                resolutionMM res: Double) -> [HeightMap] {
        sides(for: s).map { side in
            let photo = photos.isEmpty ? [] : [photos[side.index % photos.count]]
            return LithophaneBuilder.compose(photos: photo, regions: [side.imageRegion], width: side.length,
                                             height: side.height, wraps: false, settings: s, resolutionMM: res)
        }
    }

    /// Alle Seiten nebeneinander (abgewickelt), rundum geschlossen; beginnt vorne links.
    public static func unrolledMap(photos: [PhotoInput], settings s: LithophaneSettings,
                                   resolutionMM res: Double) -> HeightMap {
        join(sideMaps(photos: photos, settings: s, resolutionMM: res))
    }

    /// Hängt Seitenkarten aneinander; die letzte Spalte jeder Seite entfällt (sie ist die erste der nächsten).
    static func join(_ maps: [HeightMap]) -> HeightMap {
        let rows = maps[0].rows
        let columns = maps.reduce(0) { $0 + $1.columns - 1 }
        var thickness = [Float](repeating: 0, count: columns * rows)
        var offset = 0
        for map in maps {
            precondition(map.rows == rows, "Alle Seiten brauchen gleich viele Zeilen")
            for j in 0..<rows {
                for i in 0..<(map.columns - 1) {
                    thickness[j * columns + offset + i] = map[i, j]
                }
            }
            offset += map.columns - 1
        }
        return HeightMap(columns: columns, rows: rows, widthMM: maps.reduce(0) { $0 + $1.widthMM },
                         heightMM: maps[0].heightMM, wraps: true, thickness: thickness)
    }

    // MARK: - Ein Stück

    /// Geschlossener Quadermantel, mittig um die Z-Achse, auf Z = 0.
    public static func onePieceMesh(sideMaps maps: [HeightMap], settings s: LithophaneSettings) -> Mesh {
        let a = Float(s.box.innerWidthMM / 2), b = Float(s.box.innerDepthMM / 2)
        // Startecke, Richtung entlang der Seite und Außennormale je Seite (vorne, rechts, hinten, links)
        let starts: [(Float, Float)] = [(-a, -b), (a, -b), (a, b), (-a, b)]
        let tangents: [(Float, Float)] = [(1, 0), (0, 1), (-1, 0), (0, -1)]
        let normals: [(Float, Float)] = [(0, -1), (1, 0), (0, 1), (-1, 0)]
        var columns = [TubeBuilder.Column]()
        for (k, map) in maps.enumerated() {
            let step = Float(map.widthMM) / Float(map.columns - 1)
            let previous = normals[(k + 3) % 4]
            for i in 0..<(map.columns - 1) {
                let x = starts[k].0 + tangents[k].0 * step * Float(i)
                let y = starts[k].1 + tangents[k].1 * step * Float(i)
                if i == 0 {
                    // Gehrungsecke: beide Normalen addiert → rechtwinklige Außenecke
                    columns.append(.init(x: x, y: y, dx: normals[k].0 + previous.0, dy: normals[k].1 + previous.1))
                } else {
                    columns.append(.init(x: x, y: y, dx: normals[k].0, dy: normals[k].1))
                }
            }
        }
        return TubeBuilder.mesh(columns: columns, map: join(maps))
    }

    // MARK: - Steckplatten

    /// Eine flache Platte (Relief +Z, Rückseite Z = 0, X nach rechts, Y nach oben).
    static func panelMesh(_ map: HeightMap) -> Mesh { FlatLithophaneBuilder.mesh(from: map) }

    /// Eckpfosten im lokalen System der Seite `k` (rechte Ecke dieser Seite), Mitte im Ursprung:
    /// Nut zur Platte dieser Seite auf der −X-Fläche, Nut zur nächsten Seite auf der +Y-Fläche.
    static func postOutline(_ s: LithophaneSettings) -> [Extrusion.Point2] {
        let p = s.box.postSizeMM / 2
        let depth = s.box.slotDepthMM
        let g = (borderThickness(s) + s.box.slotClearanceMM) / 2
        typealias P = Extrusion.Point2
        return [P(-p, -p), P(p, -p), P(p, p),
                P(g, p), P(g, p - depth), P(-g, p - depth), P(-g, p),
                P(-p, p), P(-p, g), P(-p + depth, g), P(-p + depth, -g), P(-p, -g)]
    }

    static func postMesh(_ s: LithophaneSettings) -> Mesh {
        Extrusion.prism(postOutline(s), top: s.box.heightMM)
    }

    /// Dreht um die Z-Achse um `quarterTurns` × 90° gegen den Uhrzeigersinn.
    static func rotated(_ mesh: Mesh, quarterTurns: Int) -> Mesh {
        switch ((quarterTurns % 4) + 4) % 4 {
        case 1: return mesh.mapped { Vec3(-$0.y, $0.x, $0.z) }
        case 2: return mesh.mapped { Vec3(-$0.x, -$0.y, $0.z) }
        case 3: return mesh.mapped { Vec3($0.y, -$0.x, $0.z) }
        default: return mesh
        }
    }

    /// Zusammengebauter Bausatz bzw. das Stück, Achse = Z, auf Z = 0.
    public static func assembledMesh(photos: [PhotoInput], settings s: LithophaneSettings,
                                     resolutionMM res: Double) -> Mesh {
        let maps = sideMaps(photos: photos, settings: s, resolutionMM: res)
        switch s.box.construction {
        case .onePiece:
            return onePieceMesh(sideMaps: maps, settings: s)
        case .panels:
            var result = Mesh()
            let tb = Float(borderThickness(s))
            for (k, map) in maps.enumerated() {
                let (inner, halfDepth) = innerLength(s, k)
                let w = Float(map.widthMM), hd = Float(halfDepth)
                // Platte: Rückseite an der Innenfläche, Relief nach außen (−Y im lokalen System)
                let panel = panelMesh(map).mapped { Vec3($0.x - w / 2, -hd - $0.z, $0.y) }
                result.append(rotated(panel, quarterTurns: k))
                let post = postMesh(s).translated(by: Vec3(Float(inner) / 2 + tb / 2, -hd - tb / 2, 0))
                result.append(rotated(post, quarterTurns: k))
            }
            return result
        }
    }

    // MARK: - Druck

    /// Druckteile mit Position auf dem Bett.
    public static func printObjects(photos: [PhotoInput], settings s: LithophaneSettings, name: String,
                                    printer: PrinterProfile, resolutionMM res: Double) -> [PrintObject] {
        let maps = sideMaps(photos: photos, settings: s, resolutionMM: res)
        switch s.box.construction {
        case .onePiece:
            return [PrintObject(name: name, mesh: onePieceMesh(sideMaps: maps, settings: s).centeredOnBed(),
                                slicerSettings: PrusaSlicerSettings.lithophane(for: s))]
        case .panels:
            var objects = [PrintObject]()
            for (k, map) in maps.enumerated() {
                let mesh = FlatLithophaneBuilder.oriented(panelMesh(map), s.orientation)
                objects.append(PrintObject(name: "\(name) Platte \(sideNames[k])", mesh: mesh,
                                           slicerSettings: PrusaSlicerSettings.lithophane(orientation: s.orientation)))
            }
            let post = postMesh(s).centeredOnBed()
            for k in 0..<4 {
                objects.append(PrintObject(name: "\(name) Eckpfosten \(k + 1)", mesh: post,
                                           slicerSettings: PrusaSlicerSettings.post))
            }
            let placements = BedPacking.pack(objects.map { (Double($0.mesh.size.x), Double($0.mesh.size.y)) }, printer: printer)
            for (i, p) in placements.positions.enumerated() { objects[i].position = p }
            return objects
        }
    }

    /// Grundflächen der Druckteile (für die Prüfung, ohne das Netz zu bauen).
    static func panelFootprints(_ s: LithophaneSettings) -> [(Double, Double)] {
        let t = s.totalThicknessMM
        let panels = (0..<4).map { k -> (Double, Double) in
            let w = panelWidth(s, k)
            switch s.orientation {
            case .upright: return (w, t)
            case .flat: return (w, s.box.heightMM)
            }
        }
        return panels + Array(repeating: (s.box.postSizeMM, s.box.postSizeMM), count: 4)
    }
}

/// Ordnet Teile zeilenweise auf dem Druckbett an.
public enum BedPacking {
    public static func pack(_ footprints: [(Double, Double)], printer: PrinterProfile,
                            gap: Double = 8) -> (positions: [(x: Double, y: Double)], fits: Bool) {
        let margin = 8.0
        var x = margin, y = margin, rowDepth = 0.0
        var positions = [(x: Double, y: Double)](repeating: (0, 0), count: footprints.count)
        var fits = true
        // Tiefste Teile zuerst, damit die Reihen gut gefüllt werden; Reihenfolge der Ausgabe bleibt.
        let order = footprints.indices.sorted { footprints[$0].1 > footprints[$1].1 }
        for i in order {
            let (w, d) = footprints[i]
            if x + w > printer.bedX - margin && x > margin {
                x = margin
                y += rowDepth + gap
                rowDepth = 0
            }
            positions[i] = (x + w / 2, y + d / 2)
            if x + w > printer.bedX - margin || y + d > printer.bedY - margin { fits = false }
            x += w + gap
            rowDepth = max(rowDepth, d)
        }
        return (positions, fits)
    }
}
