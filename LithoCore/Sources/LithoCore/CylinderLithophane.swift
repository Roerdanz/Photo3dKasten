import Foundation

/// Runde Lampenschirme: Die Dickenkarte wird um einen Zylinder gewickelt.
/// Relief außen, glatte Innenwand (passt sauber auf den Sockel), Achse = Z.
public enum CylinderLithophaneBuilder {
    /// Baut einen geschlossenen Zylindermantel.
    /// - Spalte 0 (Naht) liegt hinten (+Y), die Bildmitte vorne (−Y).
    /// - Von außen betrachtet ist das Bild seitenrichtig; Zeile 0 ist oben.
    public static func mesh(from map: HeightMap, innerRadiusMM: Double) -> Mesh {
        precondition(map.wraps, "Für einen Zylinder muss die Dickenkarte rundum geschlossen sein")
        let n = map.columns, m = map.rows
        let r = Float(innerRadiusMM)
        let h = Float(map.heightMM)
        let sy = Float(map.spacingY)

        var cosines = [Float](), sines = [Float]()
        cosines.reserveCapacity(n)
        sines.reserveCapacity(n)
        for i in 0..<n {
            let angle = Double.pi / 2 + 2 * Double.pi * Double(i) / Double(n)
            cosines.append(Float(cos(angle)))
            sines.append(Float(sin(angle)))
        }

        var vertices = [Vec3]()
        vertices.reserveCapacity(n * m + 2 * n)
        // Außenfläche mit Relief
        for j in 0..<m {
            let z = h - Float(j) * sy
            for i in 0..<n {
                let radius = r + map[i, j]
                vertices.append(Vec3(radius * cosines[i], radius * sines[i], z))
            }
        }
        // Innenwand: nur oberer und unterer Ring (glatt)
        let innerTop = UInt32(vertices.count)
        for i in 0..<n { vertices.append(Vec3(r * cosines[i], r * sines[i], h)) }
        let innerBottom = UInt32(vertices.count)
        for i in 0..<n { vertices.append(Vec3(r * cosines[i], r * sines[i], 0)) }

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
