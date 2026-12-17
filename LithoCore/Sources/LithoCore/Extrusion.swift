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

    /// Kreis als Umriss (gegen den Uhrzeigersinn, Start bei 0°).
    public static func circle(radius: Double, segments: Int = 96, cx: Double = 0, cy: Double = 0) -> [Point2] {
        (0..<segments).map { i in
            let a = 2 * Double.pi * Double(i) / Double(segments)
            return Point2(cx + radius * cos(a), cy + radius * sin(a))
        }
    }

    /// Rechteck als Umriss (gegen den Uhrzeigersinn, Start unten links), mittig um den Ursprung.
    public static func rectangle(width: Double, depth: Double) -> [Point2] {
        let a = width / 2, b = depth / 2
        return [Point2(-a, -b), Point2(a, -b), Point2(a, b), Point2(-a, b)]
    }

    /// Ring zwischen zwei Umrissen mit gleich vielen, einander zugeordneten Punkten (beide gegen den Uhrzeigersinn).
    public static func annulus(outer: [Point2], inner: [Point2], bottom: Double = 0, top: Double) -> Mesh {
        precondition(outer.count == inner.count && outer.count >= 3)
        let n = outer.count
        var mesh = Mesh()
        for p in outer { mesh.vertices.append(Vec3(Float(p.x), Float(p.y), Float(bottom))) }
        for p in outer { mesh.vertices.append(Vec3(Float(p.x), Float(p.y), Float(top))) }
        for p in inner { mesh.vertices.append(Vec3(Float(p.x), Float(p.y), Float(bottom))) }
        for p in inner { mesh.vertices.append(Vec3(Float(p.x), Float(p.y), Float(top))) }
        func ob(_ i: Int) -> UInt32 { UInt32(i % n) }
        func ot(_ i: Int) -> UInt32 { UInt32(n + i % n) }
        func ib(_ i: Int) -> UInt32 { UInt32(2 * n + i % n) }
        func it(_ i: Int) -> UInt32 { UInt32(3 * n + i % n) }
        for i in 0..<n {
            let j = i + 1
            mesh.triangles.append(Triangle(ob(i), ob(j), ot(j)))   // außen
            mesh.triangles.append(Triangle(ob(i), ot(j), ot(i)))
            mesh.triangles.append(Triangle(ib(i), it(j), ib(j)))   // innen
            mesh.triangles.append(Triangle(ib(i), it(i), it(j)))
            mesh.triangles.append(Triangle(it(i), ot(i), ot(j)))   // oben
            mesh.triangles.append(Triangle(it(i), ot(j), it(j)))
            mesh.triangles.append(Triangle(ib(i), ob(j), ob(i)))   // unten
            mesh.triangles.append(Triangle(ib(i), ib(j), ob(j)))
        }
        return mesh
    }

    /// Grundform einer Platte.
    public enum Outline: Sendable, Equatable {
        case circle(radius: Double)
        case rect(width: Double, depth: Double)
    }

    /// Fußplatte mit Loch in der Mitte und Kabelschlitz nach hinten (+Y) bis zum Rand.
    /// Ergibt einen C-förmigen Umriss ohne Loch, der sich normal extrudieren lässt.

    public static func slottedPlate(_ outline: Outline, holeRadius: Double, slotWidth: Double,
                                    segments: Int = 96) -> [Point2] {
        let w = slotWidth / 2
        precondition(holeRadius > w, "Das Loch muss breiter als der Schlitz sein")
        var points = [Point2]()
        switch outline {
        case .circle(let r):
            let yo = (r * r - w * w).squareRoot()
            let start = atan2(yo, -w), end = atan2(yo, w) + 2 * Double.pi
            for k in 0...segments {
                let a = start + (end - start) * Double(k) / Double(segments)
                points.append(Point2(r * cos(a), r * sin(a)))
            }
        case .rect(let width, let depth):
            let a = width / 2, b = depth / 2
            points += [Point2(-w, b), Point2(-a, b), Point2(-a, -b), Point2(a, -b), Point2(a, b), Point2(w, b)]
        }
        // Loch: vom rechten Schlitzrand im Uhrzeigersinn um die Unterseite zum linken Schlitzrand
        let yc = (holeRadius * holeRadius - w * w).squareRoot()
        let holeStart = atan2(yc, w), holeEnd = atan2(yc, -w) - 2 * Double.pi
        let holeSegments = max(12, segments / 2)
        for k in 0...holeSegments {
            let a = holeStart + (holeEnd - holeStart) * Double(k) / Double(holeSegments)
            points.append(Point2(holeRadius * cos(a), holeRadius * sin(a)))
        }
        return points
    }

    /// Volle Platte ohne Loch.
    public static func plate(_ outline: Outline, segments: Int = 96) -> [Point2] {
        switch outline {
        case .circle(let r): return circle(radius: r, segments: segments)
        case .rect(let w, let d): return rectangle(width: w, depth: d)
        }
    }
}
