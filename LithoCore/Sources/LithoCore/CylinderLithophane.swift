import Foundation

/// Baut geschlossene „Röhren“ mit Relief außen und glatter Innenwand, Achse = Z.
/// Grundlage für runde und eckige Lampenschirme.
public enum TubeBuilder {
    /// Eine Spalte der Röhre: Punkt auf der Innenwand (X/Y) und die Richtung, in die die Dicke aufgetragen wird.
    /// Die Richtung hat normalerweise die Länge 1; an Gehrungsecken ist sie länger.
    public struct Column: Sendable {
        public var x: Float
        public var y: Float
        public var dx: Float
        public var dy: Float

        public init(x: Float, y: Float, dx: Float, dy: Float) {
            self.x = x
            self.y = y
            self.dx = dx
            self.dy = dy
        }
    }

    /// - Parameters:
    ///   - columns: Spalten gegen den Uhrzeigersinn (von oben gesehen), rundum geschlossen
    ///   - map: Dickenkarte mit genau `columns.count` Spalten; Zeile 0 ist oben
    public static func mesh(columns: [Column], map: HeightMap) -> Mesh {
        precondition(columns.count == map.columns && columns.count >= 3)
        let n = map.columns, m = map.rows
        let h = Float(map.heightMM)
        let sy = Float(map.spacingY)

        var vertices = [Vec3]()
        vertices.reserveCapacity(n * m + 2 * n)
        for j in 0..<m {
            let z = h - Float(j) * sy
            for (i, c) in columns.enumerated() {
                let t = map[i, j]
                vertices.append(Vec3(c.x + c.dx * t, c.y + c.dy * t, z))
            }
        }
        let innerTop = UInt32(vertices.count)
        for c in columns { vertices.append(Vec3(c.x, c.y, h)) }
        let innerBottom = UInt32(vertices.count)
        for c in columns { vertices.append(Vec3(c.x, c.y, 0)) }

        func outer(_ i: Int, _ j: Int) -> UInt32 { UInt32(j * n + (i % n)) }
        func ti(_ i: Int) -> UInt32 { innerTop + UInt32(i % n) }
        func bi(_ i: Int) -> UInt32 { innerBottom + UInt32(i % n) }

        var triangles = [Triangle]()
        triangles.reserveCapacity(2 * n * (m - 1) + 6 * n)
        for i in 0..<n {
            // Außenfläche (Normale nach außen)
            for j in 0..<(m - 1) {
                let a = outer(i, j), b = outer(i + 1, j)
                let c = outer(i + 1, j + 1), d = outer(i, j + 1)
                triangles.append(Triangle(d, c, b))
                triangles.append(Triangle(d, b, a))
            }
            // Innenwand (Normale zur Achse)
            triangles.append(Triangle(bi(i), ti(i + 1), bi(i + 1)))
            triangles.append(Triangle(bi(i), ti(i), ti(i + 1)))
            // Oberer Ring (Normale +Z)
            triangles.append(Triangle(ti(i), outer(i, 0), outer(i + 1, 0)))
            triangles.append(Triangle(ti(i), outer(i + 1, 0), ti(i + 1)))
            // Unterer Ring (Normale −Z)
            triangles.append(Triangle(bi(i), outer(i + 1, m - 1), outer(i, m - 1)))
            triangles.append(Triangle(bi(i), bi(i + 1), outer(i + 1, m - 1)))
        }
        return Mesh(vertices: vertices, triangles: triangles)
    }
}

/// Runde Lampenschirme: Die Dickenkarte wird um einen Zylinder gewickelt.
/// Relief außen, glatte Innenwand (passt sauber auf den Sockel), Achse = Z.
public enum CylinderLithophaneBuilder {
    /// Baut einen geschlossenen Zylindermantel.
    /// - Spalte 0 (Naht) liegt hinten (+Y), die Bildmitte vorne (−Y).
    /// - Von außen betrachtet ist das Bild seitenrichtig; Zeile 0 ist oben.
    public static func mesh(from map: HeightMap, innerRadiusMM: Double) -> Mesh {
        precondition(map.wraps, "Für einen Zylinder muss die Dickenkarte rundum geschlossen sein")
        let r = Float(innerRadiusMM)
        let columns = (0..<map.columns).map { i -> TubeBuilder.Column in
            let angle = Double.pi / 2 + 2 * Double.pi * Double(i) / Double(map.columns)
            let c = Float(cos(angle)), s = Float(sin(angle))
            return TubeBuilder.Column(x: r * c, y: r * s, dx: c, dy: s)
        }
        return TubeBuilder.mesh(columns: columns, map: map)
    }
}
