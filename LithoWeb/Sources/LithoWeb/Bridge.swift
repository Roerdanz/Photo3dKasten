import CHost
import Foundation
import LithoCore

// Einstiegspunkte für den Web Worker. Der Worker ist einsträngig, deshalb genügt einfacher globaler Zustand.

/// Fotos als 8-Bit-Graustufen (ein Viertel des Speichers von `GrayImage`).
enum PhotoStore {
    struct Entry {
        var width: Int
        var height: Int
        var bytes: [UInt8]
    }

    nonisolated(unsafe) static var entries = [Int32: Entry]()

    /// Obergrenze der Pixel aller Fotos einer Rechnung. Sehr große Serien werden verkleinert,
    /// damit sie in den Speicher passen (WebAssembly: 4 GB).
    static let pixelBudget = 250_000_000.0

    static func inputs(_ photos: [PhotoRequest]) throws -> [PhotoInput] {
        let total = photos.reduce(0.0) { $0 + Double($1.width) * Double($1.height) }
        let scale = min(1, (pixelBudget / max(1, total)).squareRoot())
        return try photos.map { photo in
            guard let entry = entries[photo.id] else { throw BridgeError.missingPhoto(photo.name) }
            var image = GrayImage(width: entry.width, height: entry.height, bytes: entry.bytes)
            if scale < 1 {
                image = image.resampled(width: max(1, Int(Double(entry.width) * scale)),
                                        height: max(1, Int(Double(entry.height) * scale)))
            }
            return PhotoInput(image: image, crop: photo.crop, tone: photo.tone)
        }
    }
}

enum BridgeError: Error {
    case missingPhoto(String)
    case noPhoto
}

@_expose(wasm, "litho_alloc")
@_cdecl("litho_alloc")
public func lithoAlloc(_ count: Int32) -> UnsafeMutableRawPointer {
    .allocate(byteCount: max(1, Int(count)), alignment: 8)
}

@_expose(wasm, "litho_free")
@_cdecl("litho_free")
public func lithoFree(_ pointer: UnsafeMutableRawPointer) {
    pointer.deallocate()
}

@_expose(wasm, "litho_set_photo")
@_cdecl("litho_set_photo")
public func lithoSetPhoto(_ id: Int32, _ width: Int32, _ height: Int32, _ pixels: UnsafeRawPointer) {
    let bytes = [UInt8](UnsafeRawBufferPointer(start: pixels, count: Int(width) * Int(height)))
    PhotoStore.entries[id] = .init(width: Int(width), height: Int(height), bytes: bytes)
}

@_expose(wasm, "litho_remove_photo")
@_cdecl("litho_remove_photo")
public func lithoRemovePhoto(_ id: Int32) {
    PhotoStore.entries[id] = nil
}

/// Führt eine JSON-Anfrage aus. Antworten gehen über `host_result`, `host_emit` und `host_progress`.
@_expose(wasm, "litho_call")
@_cdecl("litho_call")
public func lithoCall(_ json: UnsafeRawPointer, _ length: Int32) {
    do {
        let request = try JSONDecoder().decode(Request.self, from: Data(bytes: json, count: Int(length)))
        try run(request)
    } catch BridgeError.noPhoto {
        reply(ErrorReply(error: "Es ist kein Foto geladen."))
    } catch BridgeError.missingPhoto(let name) {
        reply(ErrorReply(error: "Das Foto „\(name)“ fehlt im Rechenkern."))
    } catch {
        reply(ErrorReply(error: "\(error)"))
    }
}

private func run(_ r: Request) throws {
    switch r.op {
    case .meta:
        reply(MetaReply())
    case .info:
        reply(InfoReply(r))
    case .preview:
        try preview(r)
    case .threeMF, .stl:
        let photos = try PhotoStore.inputs(r.activePhotos)
        guard !photos.isEmpty else { throw BridgeError.noPhoto }
        // 3MF hier unkomprimiert, die Oberfläche komprimiert sie mit dem eingebauten Deflate des Browsers.
        let data = r.op == .stl
            ? LithophaneExport.stl(photos: photos, settings: r.settings, name: r.fileName, printer: r.printer)
            : LithophaneExport.threeMF(photos: photos, settings: r.settings, name: r.fileName, printer: r.printer)
        emit(r.fileName + (r.op == .stl ? ".stl" : ".3mf"), data)
        reply(FilesReply(files: 1))
    case .series:
        let photos = try PhotoStore.inputs(r.photos)
        guard !photos.isEmpty else { throw BridgeError.noPhoto }
        let items = zip(r.photos, photos).map { SeriesItem(name: $0.name, photo: $1) }
        let count = try SeriesBuilder.run(
            items: items, base: r.settings, options: r.seriesOptions, printer: r.printer, title: r.seriesTitle,
            progress: { host_progress(Int32($0), Int32($1)) }
        ) { file in
            emit(SeriesBuilder.safeFileName(file.name) + ".3mf",
                 ThreeMFWriter.data(objects: file.objects, printer: r.printer, title: file.name))
        }
        reply(FilesReply(files: count))
    }
}

/// Durchlicht-Bild und 3D-Modell, in denselben Auflösungen wie in der Mac-App.
private func preview(_ r: Request) throws {
    let photos = try PhotoStore.inputs(r.activePhotos)
    guard !photos.isEmpty else { throw BridgeError.noPhoto }
    let settings = r.effectiveSettings
    let canvas = LithophaneLayout.canvas(for: settings)
    let area = canvas.width * canvas.height
    let fine = LithophaneBuilder.heightMap(photos: photos, settings: settings,
                                           resolutionMM: max(settings.resolutionMM, (area / 600_000).squareRoot()))
    let backlit = fine.backlitPreview(attenuationPerMM: settings.filament.attenuationPerMM,
                                      minThicknessMM: settings.minThicknessMM)
    let mesh = LithophaneBuilder.previewMesh(photos: photos, settings: settings,
                                             resolutionMM: max(settings.resolutionMM, (area / 150_000).squareRoot()))
    backlit.bytes.withUnsafeBytes { emit("backlit", $0) }
    // Vec3 und Triangle sind je drei 32-Bit-Werte ohne Lücken und gehen direkt an WebGL.
    mesh.vertices.withUnsafeBytes { emit("vertices", $0) }
    mesh.vertexNormals().withUnsafeBytes { emit("normals", $0) }
    mesh.triangles.withUnsafeBytes { emit("triangles", $0) }
    reply(PreviewReply(backlitWidth: backlit.width, backlitHeight: backlit.height))
}

private func reply<T: Encodable>(_ value: T) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    data.withUnsafeBytes { host_result($0.baseAddress, Int32($0.count)) }
}

private func emit(_ name: String, _ data: Data) {
    data.withUnsafeBytes { emit(name, $0) }
}

private func emit(_ name: String, _ data: UnsafeRawBufferPointer) {
    let utf8 = Array(name.utf8)
    host_emit(utf8, Int32(utf8.count), data.baseAddress, Int32(data.count))
}
