import Foundation

/// Schreibt Netze als binäre STL-Datei.
public enum STLWriter {
    public static func data(for mesh: Mesh, name: String = "Photo3dKasten") -> Data {
        let count = mesh.triangles.count
        var bytes = [UInt8](repeating: 0, count: 84 + 50 * count)

        let header = Array("Photo3dKasten STL: \(name)".utf8.prefix(80))
        bytes.replaceSubrange(0..<header.count, with: header)
        write(UInt32(count), into: &bytes, at: 80)

        var offset = 84
        for t in mesh.triangles {
            let n = mesh.normal(of: t)
            for v in [n, mesh.vertices[Int(t.a)], mesh.vertices[Int(t.b)], mesh.vertices[Int(t.c)]] {
                write(v.x.bitPattern, into: &bytes, at: offset)
                write(v.y.bitPattern, into: &bytes, at: offset + 4)
                write(v.z.bitPattern, into: &bytes, at: offset + 8)
                offset += 12
            }
            offset += 2 // Attribut-Bytes bleiben 0
        }
        return Data(bytes)
    }

    @inline(__always)
    private static func write(_ value: UInt32, into bytes: inout [UInt8], at offset: Int) {
        bytes[offset] = UInt8(value & 0xFF)
        bytes[offset + 1] = UInt8((value >> 8) & 0xFF)
        bytes[offset + 2] = UInt8((value >> 16) & 0xFF)
        bytes[offset + 3] = UInt8((value >> 24) & 0xFF)
    }
}
