import Foundation

/// Ein Objekt für die 3MF-Datei.
public struct PrintObject: Sendable {
    public var name: String
    /// Netz in Millimetern, idealerweise mittig um den Ursprung und auf Z = 0 (`Mesh.centeredOnBed()`).
    public var mesh: Mesh
    /// Position der Objektmitte auf dem Druckbett (mm). `nil` = Bettmitte.
    public var position: (x: Double, y: Double)?
    /// Objektbezogene PrusaSlicer-Einstellungen (Schlüssel wie in PrusaSlicer, z. B. "fill_density").
    public var slicerSettings: [(key: String, value: String)]

    public init(name: String, mesh: Mesh, position: (x: Double, y: Double)? = nil,
                slicerSettings: [(key: String, value: String)] = []) {
        self.name = name
        self.mesh = mesh
        self.position = position
        self.slicerSettings = slicerSettings
    }
}

/// Empfohlene PrusaSlicer-Einstellungen für Lithophanien. Sie werden als Objekteinstellungen
/// gespeichert, Drucker-, Filament- und Druckprofil in PrusaSlicer bleiben unberührt.
public enum PrusaSlicerSettings {
    /// Passende Objekteinstellungen für Form und Ausrichtung.
    public static func lithophane(for s: LithophaneSettings) -> [(key: String, value: String)] {
        switch s.shape {
        case .flat:
            return lithophane(orientation: s.orientation)
        case .box where s.box.construction == .panels:
            return lithophane(orientation: s.orientation)
        case .cylinder, .box:
            let size = s.printSizeMM
            let slender = size.z / max(1, min(size.x, size.y)) > 3
            return [
                ("fill_density", "100%"),
                ("layer_height", "0.1"),
                ("brim_type", slender ? "outer_only" : "no_brim"),
                ("brim_width", slender ? "5" : "0"),
            ]
        }
    }

    /// Eckpfosten: normale Festigkeit reicht, Brim gegen Umkippen.
    public static let post: [(key: String, value: String)] = [
        ("fill_density", "30%"),
        ("layer_height", "0.2"),
        ("brim_type", "outer_only"),
        ("brim_width", "5"),
    ]

    public static func lithophane(orientation: PrintOrientation) -> [(key: String, value: String)] {
        var settings: [(key: String, value: String)] = [
            ("fill_density", "100%"),
            ("layer_height", "0.1"),
        ]
        switch orientation {
        case .upright:
            settings.append(("brim_type", "outer_only"))
            settings.append(("brim_width", "5"))
        case .flat:
            settings.append(("brim_width", "0"))
        }
        return settings
    }
}

/// Schreibt 3MF-Dateien, die PrusaSlicer samt Objekteinstellungen öffnet.
public enum ThreeMFWriter {
    public static func data(objects: [PrintObject], printer: PrinterProfile = .mk4,
                            title: String = "Photo3dKasten", compress: Bool = true) -> Data {
        var zip = ZipWriter(compress: compress)
        zip.add(path: "[Content_Types].xml", string: contentTypes)
        zip.add(path: "_rels/.rels", string: relationships)
        zip.add(path: "3D/3dmodel.model", data: model(objects: objects, printer: printer, title: title))
        zip.add(path: "Metadata/Slic3r_PE_model.config", string: prusaModelConfig(objects: objects))
        return zip.finish()
    }

    static let contentTypes = """
    <?xml version="1.0" encoding="UTF-8"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
     <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
     <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/>
     <Default Extension="config" ContentType="text/xml"/>
    </Types>
    """

    static let relationships = """
    <?xml version="1.0" encoding="UTF-8"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
     <Relationship Target="/3D/3dmodel.model" Id="rel-1" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/>
    </Relationships>
    """

    static func model(objects: [PrintObject], printer: PrinterProfile, title: String) -> Data {
        var out = [UInt8]()
        let vertexTotal = objects.reduce(0) { $0 + $1.mesh.vertices.count }
        let triangleTotal = objects.reduce(0) { $0 + $1.mesh.triangles.count }
        out.reserveCapacity(vertexTotal * 50 + triangleTotal * 45 + 4096)

        func put(_ s: String) { out.append(contentsOf: s.utf8) }

        put("""
        <?xml version="1.0" encoding="UTF-8"?>
        <model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" xmlns:slic3rpe="http://schemas.slic3r.org/3mf/2017/06">
         <metadata name="slic3rpe:Version3mf">1</metadata>
         <metadata name="Title">\(xmlEscape(title))</metadata>
         <metadata name="Application">Photo3dKasten</metadata>
         <resources>

        """)
        for (index, object) in objects.enumerated() {
            put("  <object id=\"\(index + 1)\" name=\"\(xmlEscape(object.name))\" type=\"model\">\n   <mesh>\n    <vertices>\n")
            for v in object.mesh.vertices {
                put("     <vertex x=\"")
                appendNumber(v.x, to: &out)
                put("\" y=\"")
                appendNumber(v.y, to: &out)
                put("\" z=\"")
                appendNumber(v.z, to: &out)
                put("\"/>\n")
            }
            put("    </vertices>\n    <triangles>\n")
            for t in object.mesh.triangles {
                put("     <triangle v1=\"")
                appendInt(Int(t.a), to: &out)
                put("\" v2=\"")
                appendInt(Int(t.b), to: &out)
                put("\" v3=\"")
                appendInt(Int(t.c), to: &out)
                put("\"/>\n")
            }
            put("    </triangles>\n   </mesh>\n  </object>\n")
        }
        put(" </resources>\n <build>\n")
        for (index, object) in objects.enumerated() {
            let x = object.position?.x ?? printer.bedX / 2
            let y = object.position?.y ?? printer.bedY / 2
            put("  <item objectid=\"\(index + 1)\" transform=\"1 0 0 0 1 0 0 0 1 \(formatted(x)) \(formatted(y)) 0\" printable=\"1\"/>\n")
        }
        put(" </build>\n</model>\n")
        return Data(out)
    }

    static func prusaModelConfig(objects: [PrintObject]) -> String {
        var s = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<config>\n"
        for (index, object) in objects.enumerated() {
            s += " <object id=\"\(index + 1)\" instances_count=\"1\">\n"
            s += "  <metadata type=\"object\" key=\"name\" value=\"\(xmlEscape(object.name))\"/>\n"
            for (key, value) in object.slicerSettings {
                s += "  <metadata type=\"object\" key=\"\(xmlEscape(key))\" value=\"\(xmlEscape(value))\"/>\n"
            }
            s += "  <volume firstid=\"0\" lastid=\"\(max(0, object.mesh.triangles.count - 1))\">\n"
            s += "   <metadata type=\"volume\" key=\"name\" value=\"\(xmlEscape(object.name))\"/>\n"
            s += "   <metadata type=\"volume\" key=\"volume_type\" value=\"ModelPart\"/>\n"
            s += "  </volume>\n </object>\n"
        }
        s += "</config>\n"
        return s
    }

    static func xmlEscape(_ s: String) -> String {
        var r = ""
        r.reserveCapacity(s.count)
        for c in s {
            switch c {
            case "&": r += "&amp;"
            case "<": r += "&lt;"
            case ">": r += "&gt;"
            case "\"": r += "&quot;"
            case "'": r += "&apos;"
            default: r.append(c)
            }
        }
        return r
    }

    static func formatted(_ value: Double) -> String {
        var bytes = [UInt8]()
        appendNumber(Float(value), to: &bytes)
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Schreibt eine Zahl mit höchstens 4 Nachkommastellen (schnell, ohne Exponentenschreibweise).
    static func appendNumber(_ value: Float, to out: inout [UInt8]) {
        var scaled = Int64((Double(value) * 10_000).rounded())
        if scaled < 0 {
            out.append(UInt8(ascii: "-"))
            scaled = -scaled
        }
        appendInt(Int(scaled / 10_000), to: &out)
        var frac = Int(scaled % 10_000)
        if frac == 0 { return }
        out.append(UInt8(ascii: "."))
        var digits = 4
        while frac % 10 == 0 {
            frac /= 10
            digits -= 1
        }
        var buffer = [UInt8](repeating: UInt8(ascii: "0"), count: digits)
        var i = digits - 1
        while frac > 0 {
            buffer[i] = UInt8(ascii: "0") + UInt8(frac % 10)
            frac /= 10
            i -= 1
        }
        out.append(contentsOf: buffer)
    }

    static func appendInt(_ value: Int, to out: inout [UInt8]) {
        if value == 0 {
            out.append(UInt8(ascii: "0"))
            return
        }
        var v = value
        if v < 0 {
            out.append(UInt8(ascii: "-"))
            v = -v
        }
        var digits = [UInt8]()
        while v > 0 {
            digits.append(UInt8(ascii: "0") + UInt8(v % 10))
            v /= 10
        }
        out.append(contentsOf: digits.reversed())
    }
}
