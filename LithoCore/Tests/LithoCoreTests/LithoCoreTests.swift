import Foundation
import XCTest
@testable import LithoCore

final class GrayImageTests: XCTestCase {
    func testResampleDownAverages() {
        let img = GrayImage(width: 4, height: 2, pixels: [0, 1, 0, 1,
                                                          1, 0, 1, 0])
        let small = img.resampled(width: 2, height: 1)
        XCTAssertEqual(small.pixels, [0.5, 0.5])
    }

    func testMirror() {
        let img = GrayImage(width: 3, height: 1, pixels: [0, 0.5, 1])
        XCTAssertEqual(img.mirroredHorizontally().pixels, [1, 0.5, 0])
    }

    func testBlurKeepsConstantImage() {
        let img = GrayImage(width: 10, height: 10, fill: 0.3)
        for p in img.blurred(sigma: 2).pixels { XCTAssertEqual(p, 0.3, accuracy: 1e-5) }
    }

    func testToneCurve() {
        XCTAssertEqual(ToneCurve(invert: true).apply(0.2), 0.8, accuracy: 1e-6)
        XCTAssertEqual(ToneCurve(brightness: 0.1).apply(0.5), 0.6, accuracy: 1e-6)
        XCTAssertEqual(ToneCurve(contrast: 2).apply(0.75), 1, accuracy: 1e-6)
        XCTAssertTrue(ToneCurve().isIdentity)
    }

    func testCropMatchesTargetAspect() {
        // Querformat 3:2 auf quadratisch zuschneiden
        let r = CropSettings().rect(imageAspect: 1.5, targetAspect: 1)
        XCTAssertEqual(r.width, 2.0 / 3.0, accuracy: 1e-9)
        XCTAssertEqual(r.height, 1, accuracy: 1e-9)
        XCTAssertEqual(r.x, 1.0 / 6.0, accuracy: 1e-9)
        // Zoom 2, ganz nach links geschoben
        let z = CropSettings(zoom: 2, centerX: 0, centerY: 0.5).rect(imageAspect: 1, targetAspect: 1)
        XCTAssertEqual(z.width, 0.5, accuracy: 1e-9)
        XCTAssertEqual(z.x, 0, accuracy: 1e-9)
        XCTAssertEqual(z.y, 0.25, accuracy: 1e-9)
    }
}

final class FlatLithophaneTests: XCTestCase {
    /// Verlauf von schwarz (links) nach weiß (rechts).
    private func gradient(width: Int = 64, height: Int = 48) -> GrayImage {
        var px = [Float]()
        for _ in 0..<height { for x in 0..<width { px.append(Float(x) / Float(width - 1)) } }
        return GrayImage(width: width, height: height, pixels: px)
    }

    func testHeightMapMapsDarkToThick() {
        var s = LithophaneSettings()
        s.widthMM = 40
        s.heightMM = 30
        s.borderWidthMM = 0
        s.resolutionMM = 1
        let map = FlatLithophaneBuilder.heightMap(from: gradient(), settings: s)
        XCTAssertEqual(map.columns, 41)
        XCTAssertEqual(map.rows, 31)
        XCTAssertEqual(map[0, 15], 3.0, accuracy: 0.05)   // schwarz → max
        XCTAssertEqual(map[40, 15], 0.8, accuracy: 0.05)  // weiß → min
        XCTAssertGreaterThan(map[10, 15], map[30, 15])
    }

    func testBorderHasBorderThickness() {
        var s = LithophaneSettings()
        s.widthMM = 40
        s.heightMM = 30
        s.borderWidthMM = 3
        s.resolutionMM = 0.5
        s.borderThicknessMM = 3.5
        let map = FlatLithophaneBuilder.heightMap(from: GrayImage(width: 10, height: 10, fill: 1), settings: s)
        XCTAssertEqual(map[0, 0], 3.5)
        XCTAssertEqual(map[2, 30], 3.5)       // x = 1 mm → Rahmen
        XCTAssertEqual(map[40, 30], 0.8)      // Mitte → weiß → min
        XCTAssertEqual(map[map.columns - 1, map.rows - 1], 3.5)
    }

    func testMeshIsWatertightWithPositiveVolume() {
        var s = LithophaneSettings()
        s.widthMM = 30
        s.heightMM = 20
        s.resolutionMM = 0.5
        s.borderWidthMM = 2
        let map = FlatLithophaneBuilder.heightMap(from: gradient(), settings: s)
        let mesh = FlatLithophaneBuilder.mesh(from: map)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
        // Volumen liegt zwischen min- und max-Dicke × Fläche
        XCTAssertGreaterThan(mesh.signedVolume, 30 * 20 * 0.8)
        XCTAssertLessThan(mesh.signedVolume, 30 * 20 * 3.0)
    }

    func testUniformPlateVolumeIsExact() {
        var s = LithophaneSettings()
        s.widthMM = 20
        s.heightMM = 10
        s.resolutionMM = 1
        s.borderWidthMM = 0
        s.minThicknessMM = 1
        s.maxThicknessMM = 3
        let map = FlatLithophaneBuilder.heightMap(from: GrayImage(width: 4, height: 4, fill: 0), settings: s)
        let mesh = FlatLithophaneBuilder.mesh(from: map)
        XCTAssertEqual(mesh.signedVolume, 20 * 10 * 3, accuracy: 0.01)
    }

    func testUprightOrientation() {
        var s = LithophaneSettings()
        s.widthMM = 50
        s.heightMM = 70
        s.resolutionMM = 1
        s.orientation = .upright
        let mesh = FlatLithophaneBuilder.build(from: gradient(), settings: s)
        let size = mesh.size
        XCTAssertEqual(size.x, 50, accuracy: 1e-3)
        XCTAssertEqual(size.z, 70, accuracy: 1e-3)
        XCTAssertEqual(size.y, 3, accuracy: 0.01)
        XCTAssertEqual(mesh.bounds.min.z, 0, accuracy: 1e-4)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
    }

    func testFlatOrientation() {
        var s = LithophaneSettings()
        s.widthMM = 50
        s.heightMM = 70
        s.resolutionMM = 1
        s.orientation = .flat
        let mesh = FlatLithophaneBuilder.build(from: gradient(), settings: s)
        XCTAssertEqual(mesh.size.y, 70, accuracy: 1e-3)
        XCTAssertEqual(mesh.size.z, 3, accuracy: 0.01)
        XCTAssertEqual(mesh.bounds.min.x, -25, accuracy: 1e-3)
    }

    func testBacklitPreviewIsBrightWhereThin() {
        var s = LithophaneSettings()
        s.widthMM = 20
        s.heightMM = 10
        s.borderWidthMM = 0
        s.resolutionMM = 1
        let map = FlatLithophaneBuilder.heightMap(from: gradient(), settings: s)
        let preview = map.backlitPreview(attenuationPerMM: 1.4, minThicknessMM: 0.8)
        XCTAssertGreaterThan(preview[20, 5], 0.9)   // hell → dünn → viel Licht
        XCTAssertLessThan(preview[0, 5], 0.1)       // dunkel → dick → wenig Licht
        let white = FlatLithophaneBuilder.heightMap(from: GrayImage(width: 4, height: 4, fill: 1), settings: s)
        XCTAssertEqual(white.backlitPreview(attenuationPerMM: 1.4, minThicknessMM: 0.8)[3, 3], 1, accuracy: 1e-5)
    }
}

final class CylinderTests: XCTestCase {
    private func cylinderSettings() -> LithophaneSettings {
        var s = LithophaneSettings()
        s.shape = .cylinder
        s.cylinder.baseDiameterMM = 60
        s.cylinder.clearanceMM = 0
        s.cylinder.heightMM = 40
        s.resolutionMM = 1
        return s
    }

    func testLayoutSplitsCircumference() {
        let s = cylinderSettings()
        let canvas = LithophaneLayout.canvas(for: s)
        XCTAssertTrue(canvas.wraps)
        XCTAssertEqual(canvas.width, 2 * Double.pi * 33, accuracy: 1e-9)
        let regions = LithophaneLayout.regions(for: s, photoCount: 3)
        XCTAssertEqual(regions.count, 3)
        XCTAssertEqual(regions[0].x, 1, accuracy: 1e-9)                       // halber Steg
        XCTAssertEqual(regions[1].x - regions[0].x, canvas.width / 3, accuracy: 1e-9)
        XCTAssertEqual(regions[0].y, 3)                                        // Rand oben
        XCTAssertEqual(regions[0].height, 40 - 3 - 6)                          // minus Rand unten
    }

    func testUniformCylinderVolume() {
        var s = cylinderSettings()
        s.minThicknessMM = 1
        s.maxThicknessMM = 2
        s.borderThicknessMM = 2
        // schwarzes Foto → überall max. Dicke = Randdicke
        let photo = PhotoInput(image: GrayImage(width: 8, height: 8, fill: 0))
        let map = LithophaneBuilder.heightMap(photos: [photo], settings: s)
        XCTAssertTrue(map.wraps)
        let mesh = LithophaneBuilder.mesh(from: map, settings: s)
        XCTAssertTrue(mesh.isWatertight)
        let expected = Double.pi * (32 * 32 - 30 * 30) * 40
        XCTAssertEqual(mesh.signedVolume, expected, accuracy: expected * 0.01)
        let size = mesh.size
        XCTAssertEqual(size.z, 40, accuracy: 1e-3)
        XCTAssertEqual(size.x, 64, accuracy: 0.05)
        XCTAssertEqual(mesh.bounds.min.z, 0, accuracy: 1e-4)
    }

    func testMultiPhotoCylinderIsWatertight() {
        var s = cylinderSettings()
        s.smoothingMM = 0.5
        var px = [Float]()
        for y in 0..<20 { for x in 0..<30 { px.append(Float((x + y) % 7) / 6) } }
        let img = GrayImage(width: 30, height: 20, pixels: px)
        let photos = [PhotoInput(image: img), PhotoInput(image: img.mirroredHorizontally()),
                      PhotoInput(image: img, crop: CropSettings(zoom: 2))]
        let mesh = LithophaneBuilder.build(photos: photos, settings: s)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
    }

    func testSeamIsBehindAndImageCenterInFront() {
        var s = cylinderSettings()
        s.cylinder.ribWidthMM = 0
        s.cylinder.rimTopMM = 0
        s.cylinder.rimBottomMM = 0
        // links schwarz (dick), rechts weiß (dünn)
        var px = [Float]()
        for _ in 0..<10 { for x in 0..<20 { px.append(x < 10 ? 0 : 1) } }
        let map = LithophaneBuilder.heightMap(photos: [PhotoInput(image: GrayImage(width: 20, height: 10, pixels: px))],
                                              settings: s)
        let mesh = CylinderLithophaneBuilder.mesh(from: map, innerRadiusMM: 30)
        // Spalte n/4 = linke Bildhälfte liegt bei Winkel 180° (−X); von vorne (−Y) gesehen links → seitenrichtig
        let left = mesh.vertices[map.columns / 4 + 5 * map.columns]
        let right = mesh.vertices[3 * map.columns / 4 + 5 * map.columns]
        XCTAssertLessThan(left.x, 0)
        XCTAssertGreaterThan(right.x, 0)
        XCTAssertGreaterThan(-left.x, right.x)   // links dicker als rechts
        let seam = mesh.vertices[5 * map.columns]
        XCTAssertGreaterThan(seam.y, 0)          // Naht hinten
    }

    func testCylinderValidation() {
        var s = cylinderSettings()
        XCTAssertFalse(LithophaneValidator.check(s).contains { $0.severity == .error })
        s.cylinder.baseDiameterMM = 220
        XCTAssertTrue(LithophaneValidator.check(s).contains { $0.severity == .error })
        s = cylinderSettings()
        s.cylinder.heightMM = 230
        XCTAssertTrue(LithophaneValidator.check(s).contains { $0.severity == .error })
    }

    func testPerPhotoToneOverridesGlobal() {
        var s = cylinderSettings()
        s.cylinder.ribWidthMM = 0
        s.cylinder.rimTopMM = 0
        s.cylinder.rimBottomMM = 0
        s.tone = ToneCurve(invert: true)              // global: Negativ
        let white = GrayImage(width: 4, height: 4, fill: 1)
        let photos = [PhotoInput(image: white),                       // global → schwarz → dick
                      PhotoInput(image: white, tone: ToneCurve())]    // eigene Kurve → weiß → dünn
        let map = LithophaneBuilder.heightMap(photos: photos, settings: s)
        XCTAssertEqual(map[map.columns / 4, 10], 3.0, accuracy: 1e-4)
        XCTAssertEqual(map[3 * map.columns / 4, 10], 0.8, accuracy: 1e-4)
    }

    func testFlatUsesOnlyFirstPhoto() {
        var s = LithophaneSettings()
        s.widthMM = 20
        s.heightMM = 10
        s.resolutionMM = 1
        s.borderWidthMM = 0
        let white = PhotoInput(image: GrayImage(width: 4, height: 4, fill: 1))
        let black = PhotoInput(image: GrayImage(width: 4, height: 4, fill: 0))
        let map = LithophaneBuilder.heightMap(photos: [white, black], settings: s)
        XCTAssertEqual(map[10, 5], 0.8, accuracy: 1e-5)
    }
}

final class BoxTests: XCTestCase {
    private func boxSettings(_ construction: BoxConstruction) -> LithophaneSettings {
        var s = LithophaneSettings()
        s.shape = .box
        s.box.construction = construction
        s.box.baseWidthMM = 60
        s.box.baseDepthMM = 40
        s.box.clearanceMM = 0
        s.box.heightMM = 50
        s.resolutionMM = 1
        return s
    }

    private func photo(_ seed: Int) -> PhotoInput {
        var px = [Float]()
        for y in 0..<16 { for x in 0..<24 { px.append(Float((x * seed + y) % 9) / 8) } }
        return PhotoInput(image: GrayImage(width: 24, height: 16, pixels: px))
    }

    func testPolygonPrismIsWatertight() {
        let s = boxSettings(.panels)
        let post = BoxLithophaneBuilder.postMesh(s)
        XCTAssertTrue(post.isWatertight)
        let area = Extrusion.signedArea(BoxLithophaneBuilder.postOutline(s))
        XCTAssertEqual(post.signedVolume, area * 50, accuracy: 0.01)
        // L-förmiger Umriss (nicht konvex)
        typealias P = Extrusion.Point2
        let l = Extrusion.prism([P(0, 0), P(4, 0), P(4, 1), P(1, 1), P(1, 3), P(0, 3)], top: 2)
        XCTAssertTrue(l.isWatertight)
        XCTAssertEqual(l.signedVolume, (4 + 2) * 2, accuracy: 1e-4)
    }

    func testOnePieceUniformVolume() {
        var s = boxSettings(.onePiece)
        s.minThicknessMM = 1
        s.maxThicknessMM = 2
        let black = PhotoInput(image: GrayImage(width: 4, height: 4, fill: 0))
        let mesh = LithophaneBuilder.build(photos: [black], settings: s)
        XCTAssertTrue(mesh.isWatertight)
        // Außen 64 × 44, innen 60 × 40, Höhe 50
        XCTAssertEqual(mesh.signedVolume, (64 * 44 - 60 * 40) * 50, accuracy: 1)
        XCTAssertEqual(mesh.size.x, 64, accuracy: 1e-3)
        XCTAssertEqual(mesh.size.y, 44, accuracy: 1e-3)
        XCTAssertEqual(mesh.size.z, 50, accuracy: 1e-3)
    }

    func testOnePieceWithPhotosIsWatertight() {
        let s = boxSettings(.onePiece)
        let mesh = LithophaneBuilder.build(photos: [photo(1), photo(2), photo(3)], settings: s)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
        let map = LithophaneBuilder.heightMap(photos: [photo(1)], settings: s)
        XCTAssertTrue(map.wraps)
        XCTAssertEqual(map.widthMM, 200, accuracy: 1e-9)
    }

    func testPanelKitParts() {
        let s = boxSettings(.panels)
        let objects = LithophaneBuilder.printObjects(photos: [photo(1), photo(2), photo(3), photo(4)],
                                                     settings: s, name: "Box")
        XCTAssertEqual(objects.count, 8)
        for o in objects {
            XCTAssertTrue(o.mesh.isWatertight, o.name)
            XCTAssertGreaterThan(o.mesh.signedVolume, 0, o.name)
            XCTAssertEqual(o.mesh.bounds.min.z, 0, accuracy: 1e-4)
            XCTAssertNotNil(o.position)
        }
        // Plattenbreite: innen 60 + Rand 3 − Pfosten 12 + 2 × 3 Nut − 2 × 0,3 Spiel
        XCTAssertEqual(Double(objects[0].mesh.size.x), 60 + 3 - 12 + 6 - 0.6, accuracy: 1e-3)
        XCTAssertEqual(Double(objects[1].mesh.size.x), 40 + 3 - 12 + 6 - 0.6, accuracy: 1e-3)
    }

    func testPanelsSitInSlots() {
        // Zusammengebaut dürfen sich Platten und Pfosten nicht durchdringen: Plattenende liegt in der Nut.
        let s = boxSettings(.panels)
        let p = s.box.postSizeMM / 2, tb = s.effectiveBorderThicknessMM
        let postCenterX = s.box.innerWidthMM / 2 + tb / 2
        let panelHalf = BoxLithophaneBuilder.panelWidth(s, 0) / 2
        let slotBottom = postCenterX - p + s.box.slotDepthMM
        XCTAssertEqual(slotBottom - panelHalf, s.box.slotClearanceMM, accuracy: 1e-9)
        XCTAssertGreaterThan(panelHalf, postCenterX - p)   // greift in den Pfosten
        let assembled = BoxLithophaneBuilder.assembledMesh(photos: [photo(1)], settings: s, resolutionMM: 1)
        XCTAssertEqual(Double(assembled.size.x), 60 + tb + 2 * p, accuracy: 1e-3)
    }

    func testBoxValidation() {
        var s = boxSettings(.panels)
        XCTAssertFalse(LithophaneValidator.check(s).contains { $0.severity == .error }, "\(LithophaneValidator.check(s))")
        s.box.postSizeMM = 6
        XCTAssertTrue(LithophaneValidator.check(s).contains { $0.severity == .error })
        s = boxSettings(.onePiece)
        s.box.baseWidthMM = 260
        XCTAssertTrue(LithophaneValidator.check(s).contains { $0.severity == .error })
    }
}

final class ValidationTests: XCTestCase {
    func testTooTallUprightIsError() {
        var s = LithophaneSettings()
        s.widthMM = 100
        s.heightMM = 230
        let issues = LithophaneValidator.check(s, printer: .mk4)
        XCTAssertTrue(issues.contains { $0.severity == .error })
    }

    func testDefaultsHaveNoErrors() {
        let issues = LithophaneValidator.check(LithophaneSettings(), printer: .mk4)
        XCTAssertFalse(issues.contains { $0.severity == .error }, "\(issues)")
    }

    func testFlatRotatedHint() {
        var s = LithophaneSettings()
        s.orientation = .flat
        s.widthMM = 200
        s.heightMM = 240
        let issues = LithophaneValidator.check(s, printer: .mk4)
        XCTAssertTrue(issues.contains { $0.severity == .info })
        XCTAssertFalse(issues.contains { $0.severity == .error })
    }
}

final class TemplateTests: XCTestCase {
    func testSettingsRoundTripAndMissingKeys() throws {
        var s = LithophaneSettings()
        s.widthMM = 123
        s.tone.gamma = 1.4
        s.orientation = .flat
        let data = try JSONEncoder().encode(LithoTemplate(name: "Test", settings: s))
        let back = try JSONDecoder().decode(LithoTemplate.self, from: data)
        XCTAssertEqual(back.settings, s)

        let old = try JSONDecoder().decode(LithophaneSettings.self, from: Data(#"{"widthMM": 90}"#.utf8))
        XCTAssertEqual(old.widthMM, 90)
        XCTAssertEqual(old.maxThicknessMM, 3.0)
    }

    func testBuiltInTemplatesFitPrinter() {
        for t in LithoTemplate.builtIn {
            XCTAssertFalse(LithophaneValidator.check(t.settings).contains { $0.severity == .error }, t.name)
        }
        XCTAssertEqual(Set(LithoTemplate.builtIn.map(\.id)).count, LithoTemplate.builtIn.count)
    }
}

final class ExportTests: XCTestCase {
    private func smallMesh() -> Mesh {
        var s = LithophaneSettings()
        s.widthMM = 10
        s.heightMM = 8
        s.resolutionMM = 1
        return FlatLithophaneBuilder.build(from: GrayImage(width: 8, height: 8, fill: 0.5), settings: s)
    }

    func testBinarySTLSize() {
        let mesh = smallMesh()
        let data = STLWriter.data(for: mesh)
        XCTAssertEqual(data.count, 84 + 50 * mesh.triangles.count)
        let count = data.subdata(in: 80..<84).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        XCTAssertEqual(Int(UInt32(littleEndian: count)), mesh.triangles.count)
    }

    func testNumberFormatting() {
        func f(_ v: Float) -> String {
            var b = [UInt8]()
            ThreeMFWriter.appendNumber(v, to: &b)
            return String(decoding: b, as: UTF8.self)
        }
        XCTAssertEqual(f(0), "0")
        XCTAssertEqual(f(1.5), "1.5")
        XCTAssertEqual(f(-2.25), "-2.25")
        XCTAssertEqual(f(0.005), "0.005")
        XCTAssertEqual(f(125), "125")
        XCTAssertEqual(f(3.00004), "3")
    }

    func testCRC32() {
        XCTAssertEqual(CRC32.checksum(Data("123456789".utf8)), 0xCBF4_3926)
    }

    func test3MFContainsExpectedParts() {
        let mesh = smallMesh()
        let object = PrintObject(name: "Test & Co", mesh: mesh,
                                 slicerSettings: PrusaSlicerSettings.lithophane(orientation: .upright))
        let data = ThreeMFWriter.data(objects: [object], title: "Test", compress: false)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(data.starts(with: [0x50, 0x4B, 0x03, 0x04]))
        XCTAssertTrue(text.contains("[Content_Types].xml"))
        XCTAssertTrue(text.contains("3D/3dmodel.model"))
        XCTAssertTrue(text.contains("key=\"fill_density\" value=\"100%\""))
        XCTAssertTrue(text.contains("name=\"Test &amp; Co\""))
        XCTAssertTrue(text.contains("transform=\"1 0 0 0 1 0 0 0 1 125 105 0\""))
        XCTAssertTrue(text.contains("lastid=\"\(mesh.triangles.count - 1)\""))
    }
}

final class LampTests: XCTestCase {
    typealias P = Extrusion.Point2

    private func lampSettings(_ shape: LithophaneShape, _ light: LightSource,
                              construction: BoxConstruction = .onePiece) -> LithophaneSettings {
        var s = LithophaneSettings()
        s.shape = shape
        s.box.construction = construction
        s.resolutionMM = 1
        s.lamp.lightSource = light
        s.lamp.generateBase = true
        s.lamp.generateLid = true
        return s
    }

    /// Prüft jede Teil-Schale eines Netzes einzeln (Sockel besteht aus mehreren Körpern).
    private func assertShellsWatertight(_ mesh: Mesh, file: StaticString = #filePath, line: UInt = #line) {
        // Teile über gemeinsame Eckpunkte gruppieren
        var parent = Array(0..<mesh.vertices.count)
        func find(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
        for t in mesh.triangles {
            let a = find(Int(t.a)), b = find(Int(t.b)), c = find(Int(t.c))
            parent[b] = a; parent[find(c)] = a
        }
        var groups = [Int: [Triangle]]()
        for t in mesh.triangles { groups[find(Int(t.a)), default: []].append(t) }
        XCTAssertFalse(groups.isEmpty, file: file, line: line)
        for (_, tris) in groups {
            let shell = Mesh(vertices: mesh.vertices, triangles: tris)
            XCTAssertTrue(shell.isWatertight, file: file, line: line)
            XCTAssertGreaterThan(shell.signedVolume, 0, file: file, line: line)
        }
    }

    func testAnnulusVolume() {
        let ring = Extrusion.annulus(outer: Extrusion.rectangle(width: 10, depth: 10),
                                     inner: Extrusion.rectangle(width: 6, depth: 6), bottom: 1, top: 3)
        XCTAssertTrue(ring.isWatertight)
        XCTAssertEqual(ring.signedVolume, (100 - 36) * 2, accuracy: 1e-3)
    }

    func testSlottedPlateVolume() {
        for outline in [Extrusion.Outline.circle(radius: 40), .rect(width: 80, depth: 60)] {
            let shape = Extrusion.slottedPlate(outline, holeRadius: 5, slotWidth: 4)
            let plate = Extrusion.prism(shape, top: 4)
            XCTAssertTrue(plate.isWatertight)
            let full = Extrusion.signedArea(Extrusion.plate(outline))
            let area = Extrusion.signedArea(shape)
            XCTAssertLessThan(area, full - 70)          // Loch (≈ 78,5) fehlt
            XCTAssertGreaterThan(area, full - 78.6 - 4 * 40)  // plus höchstens der Schlitz
            XCTAssertEqual(plate.signedVolume, area * 4, accuracy: 0.5)
        }
    }

    func testBaseAndLidForAllLightsAndShapes() {
        for light in LightSource.allCases {
            for (shape, construction) in [(LithophaneShape.cylinder, BoxConstruction.onePiece),
                                          (.box, .onePiece), (.box, .panels)] {
                let s = lampSettings(shape, light, construction: construction)
                let base = LampPartsBuilder.base(s)!
                let lid = LampPartsBuilder.lid(s)!
                assertShellsWatertight(base)
                assertShellsWatertight(lid)
                XCTAssertEqual(Double(base.bounds.min.z), 0, accuracy: 1e-4)
                // Sockel ist breiter als der Schirm
                XCTAssertGreaterThan(Double(base.size.x), s.printSizeMM.x)
            }
        }
        XCTAssertNil(LampPartsBuilder.base(LithophaneSettings()))
    }

    func testPlugFitsShade() {
        let s = lampSettings(.cylinder, .ledTealight)
        let base = LampPartsBuilder.base(s)!
        // Steckring hat den Sockeldurchmesser, der Schirm innen Sockel + Spiel
        let ringTop = base.vertices.filter { Double($0.z) > LampPartsBuilder.plateThicknessMM + 0.1 }
        let maxR = ringTop.map { Double(($0.x * $0.x + $0.y * $0.y).squareRoot()) }.max()!
        XCTAssertEqual(maxR, s.cylinder.baseDiameterMM / 2, accuracy: 0.01)
        XCTAssertLessThan(maxR, s.cylinder.innerRadiusMM)
        // Deckel-Steckring liegt innen im Schirm
        let lid = LampPartsBuilder.lid(s)!
        let lidRing = lid.vertices.filter { $0.z > 3.1 }
        let lidR = lidRing.map { Double(($0.x * $0.x + $0.y * $0.y).squareRoot()) }.max()!
        XCTAssertEqual(lidR, s.cylinder.innerRadiusMM - s.lamp.lidClearanceMM, accuracy: 0.01)
    }

    func testPrintObjectsIncludeParts() {
        var s = lampSettings(.cylinder, .usbLED)
        s.cylinder.heightMM = 60
        let photo = PhotoInput(image: GrayImage(width: 8, height: 8, pixels: Array(repeating: 0.5, count: 64)))
        let objects = LithophaneBuilder.printObjects(photos: [photo], settings: s, name: "Lampe")
        XCTAssertEqual(objects.map(\.name), ["Lampe", "Lampe Sockel", "Lampe Deckel"])
        XCTAssertTrue(objects.allSatisfy { $0.position != nil })
        // keine Überschneidung auf dem Bett
        let rects = objects.map { o -> (Double, Double, Double, Double) in
            let p = o.position!, sz = o.mesh.size
            return (p.x - Double(sz.x) / 2, p.y - Double(sz.y) / 2, p.x + Double(sz.x) / 2, p.y + Double(sz.y) / 2)
        }
        for i in 0..<rects.count { for j in (i + 1)..<rects.count {
            let a = rects[i], b = rects[j]
            XCTAssertTrue(a.2 <= b.0 || b.2 <= a.0 || a.3 <= b.1 || b.3 <= a.1)
        } }
        let panels = LithophaneBuilder.printObjects(photos: [photo], settings: lampSettings(.box, .ledTealight, construction: .panels),
                                                    name: "Box", resolutionMM: 2)
        XCTAssertEqual(panels.count, 10)
        // Vorschau: Lampe ist um Sockel und Deckel höher
        let preview = LithophaneBuilder.previewMesh(photos: [photo], settings: s, resolutionMM: 2)
        XCTAssertEqual(Double(preview.size.y), 60 + LampPartsBuilder.plateThicknessMM + 3, accuracy: 0.01)
    }

    func testDefaultLampsFitOnOneBed() {
        for template in LithoTemplate.builtIn where template.settings.shape != .flat {
            var s = template.settings
            s.lamp.generateBase = true
            s.lamp.generateLid = true
            let issues = LithophaneValidator.check(s)
            XCTAssertFalse(issues.contains { $0.severity == .error }, template.name)
        }
        var s = lampSettings(.cylinder, .ledTealight)
        s.cylinder.baseDiameterMM = 80
        XCTAssertFalse(LithophaneValidator.check(s).contains { $0.message.contains("Druckplatte") })
    }

    func testLightValidation() {
        var s = lampSettings(.cylinder, .e27)
        s.cylinder.baseDiameterMM = 50
        XCTAssertTrue(LithophaneValidator.check(s).contains { $0.severity == .error && $0.message.contains("passt nicht in den Schirm") })
        s.cylinder.baseDiameterMM = 80
        let issues = LithophaneValidator.check(s)
        XCTAssertTrue(issues.contains { $0.message.contains("Abstand") })
        XCTAssertTrue(issues.contains { $0.message.contains("Netzspannung") })
        s = lampSettings(.cylinder, .ledTealight)
        XCTAssertFalse(LithophaneValidator.check(s).contains { $0.severity != .info })
    }

    func testCustomLightDimensions() {
        var s = lampSettings(.cylinder, .ledTealight)
        s.lamp.holderDiameterMM = 45
        let base = LampPartsBuilder.base(s)!
        assertShellsWatertight(base)
        let ringR = base.vertices.filter { Double($0.z) > LampPartsBuilder.plateThicknessMM + 0.1 }
            .map { Double(($0.x * $0.x + $0.y * $0.y).squareRoot()) }
        XCTAssertTrue(ringR.contains { abs($0 - 22.5) < 0.01 })
        // zu große Mulde → Fehler
        s.lamp.holderDiameterMM = 74
        XCTAssertTrue(LithophaneValidator.check(s).contains { $0.severity == .error })
        // USB: eigene Säule und eigenes Loch, auch unsinnige Werte ergeben dichte Teile
        for (column, hole) in [(30.0, 6.0), (14.0, 20.0), (25.0, 1.0)] {
            var u = lampSettings(.box, .usbLED)
            u.lamp.holderDiameterMM = column
            u.lamp.holeDiameterMM = hole
            assertShellsWatertight(LampPartsBuilder.base(u)!)
        }
        var e = lampSettings(.cylinder, .e27)
        e.lamp.holeDiameterMM = 13
        assertShellsWatertight(LampPartsBuilder.base(e)!)
        // eigener Leuchtmittel-Durchmesser fließt in die Prüfung ein
        e.lamp.bulbDiameterMM = 45
        XCTAssertFalse(LithophaneValidator.check(e).contains { $0.message.contains("Abstand") })
        e.lamp.bulbHeightMM = 200
        XCTAssertTrue(LithophaneValidator.check(e).contains { $0.message.contains("ragt") })
        e.lamp.resetDimensions()
        XCTAssertFalse(e.lamp.hasCustomDimensions)
        XCTAssertEqual(e.lamp.bulbDiameterMM, 60)
    }

    func testBoxBaseIsFrameWithStand() {
        var s = lampSettings(.box, .e14)
        let base = LampPartsBuilder.base(s)!
        assertShellsWatertight(base)
        // Ständer: 20 mm über dem Rahmen, Bohrung = Fassung + Klebespalt
        let top = Double(base.bounds.max.z)
        XCTAssertEqual(top, LampPartsBuilder.plateThicknessMM + 20, accuracy: 0.01)
        let standTop = base.vertices.filter { Double($0.z) > top - 0.01 }
            .map { Double(($0.x * $0.x + $0.y * $0.y).squareRoot()) }
        XCTAssertEqual(standTop.min()!, (23 + 0.4) / 2, accuracy: 0.01)
        XCTAssertEqual(standTop.max()!, (23 + 0.4) / 2 + 3, accuracy: 0.01)
        // Schlitz: kein Punkt des Ständers vor der Mitte in +Y-Richtung innerhalb der Schlitzbreite
        XCTAssertFalse(base.vertices.contains { Double($0.z) > LampPartsBuilder.plateThicknessMM + 0.01
            && abs(Double($0.x)) < 3.7 && $0.y > 0 && Double($0.y) < 20 })
        // abgerundete Ecken
        let corner = Vec3(base.bounds.max.x, base.bounds.max.y, 0)
        XCTAssertFalse(base.vertices.contains { abs($0.x - corner.x) < 0.5 && abs($0.y - corner.y) < 0.5 })
        // eigene Fassung
        s.lamp.holderDiameterMM = 30
        XCTAssertEqual(Double(LampPartsBuilder.base(s)!.bounds.max.z), top, accuracy: 0.01)
        assertShellsWatertight(LampPartsBuilder.base(s)!)
        // Sockel bekommt Brim
        let objects = LampPartsBuilder.printObjects(s, name: "")
        XCTAssertTrue(objects[0].slicerSettings.contains { $0.key == "brim_type" && $0.value == "outer_only" })
    }

    func testLampSettingsRoundTrip() throws {
        var s = LithophaneSettings()
        s.lamp.lightSource = .e14
        s.lamp.generateBase = true
        s.lamp.ventDiameterMM = 0
        s.lamp.holderDiameterMM = 40
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(LithophaneSettings.self, from: data).lamp, s.lamp)
        let old = try JSONDecoder().decode(LithophaneSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(old.lamp, LampSettings())
    }
}

final class SeriesTests: XCTestCase {
    private func item(_ name: String, width: Int = 30, height: Int = 20) -> SeriesItem {
        var px = [Float]()
        for y in 0..<height { for x in 0..<width { px.append(Float((x + y) % 7) / 6) } }
        return SeriesItem(name: name, photo: PhotoInput(image: GrayImage(width: width, height: height, pixels: px)))
    }

    private func flat(_ w: Double, _ h: Double) -> LithophaneSettings {
        var s = LithophaneSettings()
        s.widthMM = w
        s.heightMM = h
        s.resolutionMM = 1
        return s
    }

    func testSizeModes() {
        let portrait = item("hoch", width: 20, height: 30).photo
        var o = SeriesOptions()
        o.sizeMode = .rotate
        var s = SeriesBuilder.settings(for: portrait, base: flat(150, 100), options: o)
        XCTAssertEqual(s.widthMM, 100)
        XCTAssertEqual(s.heightMM, 150)
        o.sizeMode = .fixed
        s = SeriesBuilder.settings(for: portrait, base: flat(150, 100), options: o)
        XCTAssertEqual(s.widthMM, 150)
        o.sizeMode = .fromPhoto
        var base = flat(100, 50)
        base.borderWidthMM = 0
        s = SeriesBuilder.settings(for: portrait, base: base, options: o)
        XCTAssertEqual(s.heightMM, 150, accuracy: 0.05)
    }

    func testFillPlates() throws {
        // 100 × 80 mm liegend: 2 × 2 passen auf 250 × 210
        var base = flat(100, 80)
        base.orientation = .flat
        var o = SeriesOptions()
        o.sizeMode = .fixed
        let items = (1...5).map { item("Bild \($0)") }
        XCTAssertEqual(SeriesBuilder.estimatedFileCount(items: items, base: base, options: o), 2)
        var files = [SeriesFile]()
        var progress = [(Int, Int)]()
        let count = try SeriesBuilder.run(items: items, base: base, options: o, title: "Serie",
                                          progress: { progress.append(($0, $1)) }) { files.append($0) }
        XCTAssertEqual(count, 2)
        XCTAssertEqual(files.map { $0.objects.count }, [4, 1])
        XCTAssertEqual(files.map(\.name), ["Serie Platte 1", "Serie Platte 2"])
        XCTAssertEqual(progress.last?.0, 5)
        for file in files {
            for o in file.objects {
                let p = o.position!, sz = o.mesh.size
                XCTAssertGreaterThanOrEqual(p.x - Double(sz.x) / 2, 0)
                XCTAssertLessThanOrEqual(p.x + Double(sz.x) / 2, 250)
                XCTAssertLessThanOrEqual(p.y + Double(sz.y) / 2, 210)
            }
            let data = ThreeMFWriter.data(objects: file.objects, title: file.name)
            XCTAssertGreaterThan(data.count, 1000)
        }
    }

    func testOnePerFileWithCopiesAndUniqueNames() throws {
        var o = SeriesOptions()
        o.layout = .onePerFile
        o.copies = 2
        var names = [String]()
        try SeriesBuilder.run(items: [item("Oma"), item("oma")], base: flat(60, 40), options: o,
                              title: "Serie") { names.append($0.name) }
        XCTAssertEqual(names, ["Oma 1", "Oma 2", "oma 1 (2)", "oma 2 (2)"])
    }

    func testLampSeriesWithParts() throws {
        var s = LithophaneSettings()
        s.shape = .cylinder
        s.cylinder.heightMM = 50
        s.resolutionMM = 2
        s.lamp.generateBase = true
        var o = SeriesOptions()
        o.layout = .fillPlates
        var files = [SeriesFile]()
        try SeriesBuilder.run(items: [item("A"), item("B")], base: s, options: o, title: "Lampen") { files.append($0) }
        let names = files.flatMap { $0.objects.map(\.name) }
        XCTAssertEqual(names, ["A", "A Sockel", "B", "B Sockel"])
        XCTAssertEqual(files.count, SeriesBuilder.estimatedFileCount(items: [item("A"), item("B")], base: s, options: o))
    }

    func testCancelAndSafeNames() throws {
        var calls = 0
        let count = try SeriesBuilder.run(items: [item("a"), item("b"), item("c")], base: flat(50, 40),
                                          options: SeriesOptions(), title: "S",
                                          isCancelled: { calls += 1; return calls > 2 }) { _ in }
        XCTAssertEqual(count, 1)
        XCTAssertEqual(SeriesBuilder.safeFileName("Oma/Opa: 2024?"), "Oma-Opa- 2024-")
        XCTAssertEqual(SeriesBuilder.safeFileName("  "), "Lithophanie")
    }

    func testSeriesIssuesDeduplicated() {
        var base = flat(240, 100)
        base.orientation = .upright
        var o = SeriesOptions()
        o.sizeMode = .rotate
        XCTAssertFalse(SeriesBuilder.issues(items: [item("quer")], base: base, options: o).contains { $0.severity == .error })
        let issues = SeriesBuilder.issues(items: [item("quer"), item("hoch", width: 20, height: 30)], base: base, options: o)
        // hochkant gedreht und stehend gedruckt: 240 mm hoch ist mehr als der Druckraum
        XCTAssertTrue(issues.contains { $0.severity == .error })
        XCTAssertEqual(Set(issues.map(\.message)).count, issues.count)
    }
}
