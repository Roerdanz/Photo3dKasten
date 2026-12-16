import Foundation

public struct Vec3: Sendable, Equatable {
    public var x: Float
    public var y: Float
    public var z: Float

    public init(_ x: Float, _ y: Float, _ z: Float) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }

    public func cross(_ o: Vec3) -> Vec3 {
        Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    }

    public func dot(_ o: Vec3) -> Float { x * o.x + y * o.y + z * o.z }

    public var length: Float { (x * x + y * y + z * z).squareRoot() }

    public var normalized: Vec3 {
        let l = length
        return l > 0 ? Vec3(x / l, y / l, z / l) : Vec3(0, 0, 0)
    }
}

public struct Triangle: Sendable, Equatable {
    public var a: UInt32
    public var b: UInt32
    public var c: UInt32

    public init(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
        self.a = a
        self.b = b
        self.c = c
    }
}

/// Ein Dreiecksnetz in Millimetern. Dreiecke sind gegen den Uhrzeigersinn orientiert
/// (von außen betrachtet), wie es STL und 3MF erwarten.
public struct Mesh: Sendable {
    public var vertices: [Vec3]
    public var triangles: [Triangle]

    public init(vertices: [Vec3] = [], triangles: [Triangle] = []) {
        self.vertices = vertices
        self.triangles = triangles
    }

    public var bounds: (min: Vec3, max: Vec3) {
        guard var lo = vertices.first else { return (Vec3(0, 0, 0), Vec3(0, 0, 0)) }
        var hi = lo
        for v in vertices {
            lo = Vec3(min(lo.x, v.x), min(lo.y, v.y), min(lo.z, v.z))
            hi = Vec3(max(hi.x, v.x), max(hi.y, v.y), max(hi.z, v.z))
        }
        return (lo, hi)
    }

    public var size: Vec3 {
        let b = bounds
        return b.max - b.min
    }

    /// Wendet eine Abbildung auf alle Eckpunkte an.
    public func mapped(_ transform: (Vec3) -> Vec3) -> Mesh {
        Mesh(vertices: vertices.map(transform), triangles: triangles)
    }

    public func translated(by d: Vec3) -> Mesh { mapped { $0 + d } }

    /// Verschiebt das Netz so, dass es in X/Y mittig um den Ursprung liegt und auf Z = 0 steht.
    public func centeredOnBed() -> Mesh {
        let b = bounds
        return translated(by: Vec3(-(b.min.x + b.max.x) / 2, -(b.min.y + b.max.y) / 2, -b.min.z))
    }

    /// Hängt ein weiteres Netz an.
    public mutating func append(_ other: Mesh) {
        let offset = UInt32(vertices.count)
        vertices.append(contentsOf: other.vertices)
        triangles.append(contentsOf: other.triangles.map { Triangle($0.a + offset, $0.b + offset, $0.c + offset) })
    }

    /// Flächennormale eines Dreiecks.
    public func normal(of t: Triangle) -> Vec3 {
        let a = vertices[Int(t.a)], b = vertices[Int(t.b)], c = vertices[Int(t.c)]
        return (b - a).cross(c - a).normalized
    }

    /// Eingeschlossenes Volumen in mm³ (positiv bei korrekt nach außen orientierten Flächen).
    public var signedVolume: Double {
        var sum = 0.0
        for t in triangles {
            let a = vertices[Int(t.a)], b = vertices[Int(t.b)], c = vertices[Int(t.c)]
            sum += Double(a.dot(b.cross(c)))
        }
        return sum / 6
    }

    /// Prüft, ob das Netz geschlossen und konsistent orientiert ist: Jede gerichtete Kante
    /// kommt genau einmal vor, und ihre Gegenrichtung ebenfalls genau einmal.
    public var isWatertight: Bool {
        var edges = [UInt64: Int]()
        edges.reserveCapacity(triangles.count * 3)
        func key(_ a: UInt32, _ b: UInt32) -> UInt64 { UInt64(a) << 32 | UInt64(b) }
        for t in triangles {
            if t.a == t.b || t.b == t.c || t.a == t.c { return false }
            for (a, b) in [(t.a, t.b), (t.b, t.c), (t.c, t.a)] {
                edges[key(a, b), default: 0] += 1
            }
        }
        for (k, n) in edges {
            if n != 1 { return false }
            let a = UInt32(k >> 32), b = UInt32(k & 0xFFFF_FFFF)
            if edges[key(b, a)] != 1 { return false }
        }
        return true
    }

    /// Glatte Eckpunkt-Normalen (Mittel der angrenzenden Flächen), z. B. für die Vorschau.
    public func vertexNormals() -> [Vec3] {
        var normals = [Vec3](repeating: Vec3(0, 0, 0), count: vertices.count)
        for t in triangles {
            let a = vertices[Int(t.a)], b = vertices[Int(t.b)], c = vertices[Int(t.c)]
            let n = (b - a).cross(c - a) // flächengewichtet
            normals[Int(t.a)] = normals[Int(t.a)] + n
            normals[Int(t.b)] = normals[Int(t.b)] + n
            normals[Int(t.c)] = normals[Int(t.c)] + n
        }
        return normals.map { $0.normalized }
    }
}
