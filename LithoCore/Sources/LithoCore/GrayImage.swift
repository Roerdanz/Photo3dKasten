import Foundation

/// Ein Graustufenbild mit Helligkeitswerten von 0 (schwarz) bis 1 (weiß).
/// Zeile 0 ist die obere Bildkante.
public struct GrayImage: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public var pixels: [Float]

    public init(width: Int, height: Int, pixels: [Float]) {
        precondition(width > 0 && height > 0, "Bild muss mindestens 1×1 Pixel groß sein")
        precondition(pixels.count == width * height, "Pixelanzahl passt nicht zur Bildgröße")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    public init(width: Int, height: Int, fill: Float = 0) {
        self.init(width: width, height: height, pixels: Array(repeating: fill, count: width * height))
    }

    /// Erzeugt ein Bild aus 8-Bit-Grauwerten (0…255).
    public init(width: Int, height: Int, bytes: [UInt8]) {
        self.init(width: width, height: height, pixels: bytes.map { Float($0) / 255 })
    }

    public var aspectRatio: Double { Double(width) / Double(height) }

    public subscript(x: Int, y: Int) -> Float {
        get { pixels[y * width + x] }
        set { pixels[y * width + x] = newValue }
    }

    /// 8-Bit-Grauwerte, z. B. für die Anzeige.
    public var bytes: [UInt8] {
        pixels.map { UInt8(max(0, min(255, ($0 * 255).rounded()))) }
    }

    /// Bilineare Abtastung mit normierten Koordinaten (0…1, Pixelzentren an den Rändern).
    public func sample(u: Float, v: Float) -> Float {
        let fx = max(0, min(1, u)) * Float(width - 1)
        let fy = max(0, min(1, v)) * Float(height - 1)
        let x0 = Int(fx), y0 = Int(fy)
        let x1 = min(x0 + 1, width - 1), y1 = min(y0 + 1, height - 1)
        let tx = fx - Float(x0), ty = fy - Float(y0)
        let a = self[x0, y0] * (1 - tx) + self[x1, y0] * tx
        let b = self[x0, y1] * (1 - tx) + self[x1, y1] * tx
        return a * (1 - ty) + b * ty
    }
}

/// Ein Rechteck in normierten Bildkoordinaten (0…1), Ursprung oben links.
public struct NormalizedRect: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)
}

// MARK: - Bildverarbeitung

extension GrayImage {
    /// Schneidet einen Ausschnitt aus (normierte Koordinaten).
    public func cropped(to rect: NormalizedRect) -> GrayImage {
        let x0 = max(0, min(width - 1, Int((rect.x * Double(width)).rounded(.down))))
        let y0 = max(0, min(height - 1, Int((rect.y * Double(height)).rounded(.down))))
        let x1 = max(x0 + 1, min(width, Int((((rect.x + rect.width) * Double(width))).rounded(.up))))
        let y1 = max(y0 + 1, min(height, Int((((rect.y + rect.height) * Double(height))).rounded(.up))))
        let w = x1 - x0, h = y1 - y0
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            let src = (y0 + y) * width + x0
            for x in 0..<w { out[y * w + x] = pixels[src + x] }
        }
        return GrayImage(width: w, height: h, pixels: out)
    }

    /// Skaliert auf eine neue Größe. Beim Verkleinern wird gemittelt (Box-Filter),
    /// beim Vergrößern bilinear interpoliert.
    public func resampled(width newWidth: Int, height newHeight: Int) -> GrayImage {
        precondition(newWidth > 0 && newHeight > 0)
        if newWidth == width && newHeight == height { return self }
        var out = [Float](repeating: 0, count: newWidth * newHeight)
        let sx = Double(width) / Double(newWidth)
        let sy = Double(height) / Double(newHeight)
        if sx > 1 || sy > 1 {
            // Flächenmittelung über den Fußabdruck jedes Zielpixels.
            for ty in 0..<newHeight {
                let ys = Int((Double(ty) * sy).rounded(.down))
                let ye = max(ys + 1, min(height, Int((Double(ty + 1) * sy).rounded(.up))))
                for tx in 0..<newWidth {
                    let xs = Int((Double(tx) * sx).rounded(.down))
                    let xe = max(xs + 1, min(width, Int((Double(tx + 1) * sx).rounded(.up))))
                    var sum: Float = 0
                    for y in ys..<ye {
                        let row = y * width
                        for x in xs..<xe { sum += pixels[row + x] }
                    }
                    out[ty * newWidth + tx] = sum / Float((ye - ys) * (xe - xs))
                }
            }
        } else {
            for ty in 0..<newHeight {
                let v = newHeight == 1 ? 0.5 : Float(ty) / Float(newHeight - 1)
                for tx in 0..<newWidth {
                    let u = newWidth == 1 ? 0.5 : Float(tx) / Float(newWidth - 1)
                    out[ty * newWidth + tx] = sample(u: u, v: v)
                }
            }
        }
        return GrayImage(width: newWidth, height: newHeight, pixels: out)
    }

    /// Spiegelt das Bild horizontal.
    public func mirroredHorizontally() -> GrayImage {
        var out = pixels
        for y in 0..<height {
            let row = y * width
            for x in 0..<width { out[row + x] = pixels[row + (width - 1 - x)] }
        }
        return GrayImage(width: width, height: height, pixels: out)
    }

    /// Gaußsche Weichzeichnung (separabel). `sigma` in Pixeln; ≤ 0 lässt das Bild unverändert.
    public func blurred(sigma: Double) -> GrayImage {
        guard sigma > 0.05 else { return self }
        let radius = max(1, Int((sigma * 3).rounded(.up)))
        var kernel = [Float](repeating: 0, count: 2 * radius + 1)
        var total: Float = 0
        for i in -radius...radius {
            let w = Float(exp(-Double(i * i) / (2 * sigma * sigma)))
            kernel[i + radius] = w
            total += w
        }
        for i in kernel.indices { kernel[i] /= total }

        var temp = [Float](repeating: 0, count: pixels.count)
        for y in 0..<height {
            let row = y * width
            for x in 0..<width {
                var acc: Float = 0
                for k in -radius...radius {
                    let xx = min(width - 1, max(0, x + k))
                    acc += pixels[row + xx] * kernel[k + radius]
                }
                temp[row + x] = acc
            }
        }
        var out = [Float](repeating: 0, count: pixels.count)
        for y in 0..<height {
            for x in 0..<width {
                var acc: Float = 0
                for k in -radius...radius {
                    let yy = min(height - 1, max(0, y + k))
                    acc += temp[yy * width + x] * kernel[k + radius]
                }
                out[y * width + x] = acc
            }
        }
        return GrayImage(width: width, height: height, pixels: out)
    }

    /// Wendet eine Tonwertkurve auf jedes Pixel an.
    public func applying(_ curve: ToneCurve) -> GrayImage {
        guard !curve.isIdentity else { return self }
        return GrayImage(width: width, height: height, pixels: pixels.map { curve.apply($0) })
    }
}
