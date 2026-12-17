import Foundation

/// Einfache Volumenkörper aus 2D-Umrissen, z. B. Eckpfosten, Sockel und Deckel.
public enum Extrusion {
    public struct Point2: Sendable, Equatable {
        public var x: Double
        public var y: Double

        public init(_ x: Double, _ y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// Fläche eines Umrisses (positiv = gegen den Uhrzeigersinn).
    public static func signedArea(_ polygon: [Point2]) -> Double {
        var sum = 0.0
        for i in polygon.indices {
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum / 2
    }

    /// Zerlegt einen einfachen Umriss (ohne Löcher) in Dreiecke (Ohrenschneiden).
    /// Liefert Indexdreiecke gegen den Uhrzeigersinn.
    public static func triangulate(_ input: [Point2]) -> [(Int, Int, Int)] {
        var indices = Array(input.indices)
        if signedArea(input) < 0 { indices.reverse() }
        var result = [(Int, Int, Int)]()

        func cross(_ o: Point2, _ a: Point2, _ b: Point2) -> Double {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        func inside(_ p: Point2, _ a: Point2, _ b: Point2, _ c: Point2) -> Bool {
            cross(a, b, p) >= -1e-12 && cross(b, c, p) >= -1e-12 && cross(c, a, p) >= -1e-12
        }

        var guardCounter = 0
        while indices.count > 3 && guardCounter < 10_000 {
            guardCounter += 1
            var clipped = false
            for k in indices.indices {
                let ia = indices[(k + indices.count - 1) % indices.count]
                let ib = indices[k]
                let ic = indices[(k + 1) % indices.count]
                let a = input[ia], b = input[ib], c = input[ic]
                if cross(a, b, c) <= 1e-12 { continue } // nicht konvex
                let blocked = indices.contains { j in
                    j != ia && j != ib && j != ic && inside(input[j], a, b, c)
                }
                if blocked { continue }
                result.append((ia, ib, ic))
                indices.remove(at: k)
                clipped = true
                break
            }
            if !clipped { break }
        }
        if indices.count == 3 { result.append((indices[0], indices[1], indices[2])) }
        return result
    }

    /// Extrudiert einen Umriss von Z = `bottom` bis Z = `top` zu einem geschlossenen Körper.
    public static func prism(_ polygon: [Point2], bottom: Double = 0, top: Double) -> Mesh {
        let ccw = signedArea(polygon) >= 0 ? polygon : polygon.reversed()
        let n = ccw.count
        var mesh = Mesh()
        for p in ccw { mesh.vertices.append(Vec3(Float(p.x), Float(p.y), Float(bottom))) }
        for p in ccw { mesh.vertices.append(Vec3(Float(p.x), Float(p.y), Float(top))) }
        for (a, b, c) in triangulate(ccw) {
            mesh.triangles.append(Triangle(UInt32(n + a), UInt32(n + b), UInt32(n + c))) // Deckel (+Z)
            mesh.triangles.append(Triangle(UInt32(a), UInt32(c), UInt32(b)))             // Boden (−Z)
        }
        for i in 0..<n {
            let j = (i + 1) % n
            let b0 = UInt32(i), b1 = UInt32(j), t0 = UInt32(n + i), t1 = UInt32(n + j)
            mesh.triangles.append(Triangle(b0, b1, t1))
            mesh.triangles.append(Triangle(b0, t1, t0))
        }
        return mesh
    }
}
