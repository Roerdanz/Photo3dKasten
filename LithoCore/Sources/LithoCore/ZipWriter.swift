import Foundation

/// Minimaler ZIP-Schreiber für 3MF-Dateien (ohne ZIP64, also bis 4 GB).
/// Auf macOS wird mit Deflate komprimiert, sonst unkomprimiert gespeichert.
public struct ZipWriter {
    private struct Entry {
        var name: [UInt8]
        var crc: UInt32
        var compressedSize: UInt32
        var size: UInt32
        var method: UInt16
        var offset: UInt32
    }

    private var output = Data()
    private var entries = [Entry]()
    public var compress: Bool

    public init(compress: Bool = true) {
        self.compress = compress
    }

    public mutating func add(path: String, data: Data) {
        let name = Array(path.utf8)
        let crc = CRC32.checksum(data)
        var payload = data
        var method: UInt16 = 0
        if compress, let deflated = Self.deflate(data), deflated.count < data.count {
            payload = deflated
            method = 8
        }
        let entry = Entry(name: name, crc: crc, compressedSize: UInt32(payload.count), size: UInt32(data.count),
                          method: method, offset: UInt32(output.count))
        // Lokaler Header
        output.appendLE(UInt32(0x0403_4B50))
        output.appendLE(UInt16(20))      // benötigte Version
        output.appendLE(UInt16(0x0800))  // Flags: UTF-8-Namen
        output.appendLE(method)
        output.appendLE(UInt16(0))       // Uhrzeit
        output.appendLE(UInt16(0x21))    // Datum: 1980-01-01
        output.appendLE(crc)
        output.appendLE(entry.compressedSize)
        output.appendLE(entry.size)
        output.appendLE(UInt16(name.count))
        output.appendLE(UInt16(0))       // Extra-Feld
        output.append(contentsOf: name)
        output.append(payload)
        entries.append(entry)
    }

    public mutating func add(path: String, string: String) {
        add(path: path, data: Data(string.utf8))
    }

    /// Schreibt das Inhaltsverzeichnis und liefert die fertige ZIP-Datei.
    public func finish() -> Data {
        var out = output
        let directoryStart = UInt32(out.count)
        for e in entries {
            out.appendLE(UInt32(0x0201_4B50))
            out.appendLE(UInt16(20))     // erstellt mit
            out.appendLE(UInt16(20))     // benötigt
            out.appendLE(UInt16(0x0800))
            out.appendLE(e.method)
            out.appendLE(UInt16(0))
            out.appendLE(UInt16(0x21))
            out.appendLE(e.crc)
            out.appendLE(e.compressedSize)
            out.appendLE(e.size)
            out.appendLE(UInt16(e.name.count))
            out.appendLE(UInt16(0))      // Extra
            out.appendLE(UInt16(0))      // Kommentar
            out.appendLE(UInt16(0))      // Disk
            out.appendLE(UInt16(0))      // interne Attribute
            out.appendLE(UInt32(0))      // externe Attribute
            out.appendLE(e.offset)
            out.append(contentsOf: e.name)
        }
        let directorySize = UInt32(out.count) - directoryStart
        out.appendLE(UInt32(0x0605_4B50))
        out.appendLE(UInt16(0))
        out.appendLE(UInt16(0))
        out.appendLE(UInt16(entries.count))
        out.appendLE(UInt16(entries.count))
        out.appendLE(directorySize)
        out.appendLE(directoryStart)
        out.appendLE(UInt16(0))
        return out
    }

    /// Rohes Deflate (RFC 1951), wie es ZIP erwartet.
    private static func deflate(_ data: Data) -> Data? {
        #if canImport(Darwin)
        return try? (data as NSData).compressed(using: .zlib) as Data
        #else
        return nil
        #endif
    }
}

enum CRC32 {
    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            for byte in buffer {
                crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}

extension Data {
    mutating func appendLE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8(value >> 8))
    }

    mutating func appendLE(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8(value >> 24))
    }
}
