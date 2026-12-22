import Foundation

// MARK: - Lichtquelle

/// Mögliche Lichtquellen in der Lampe. Maße sind übliche Richtwerte.
public enum LightSource: String, Codable, Sendable, CaseIterable, Identifiable {
    case ledTealight
    case usbLED
    case e14
    case e27

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ledTealight: return "LED-Teelicht (Ø 38 mm)"
        case .usbLED: return "USB-LED (Streifen oder Puck)"
        case .e14: return "Fassung E14 (LED-Kerze)"
        case .e27: return "Fassung E27 (LED-Birne)"
        }
    }

    /// Durchmesser des Leuchtmittels in mm (Teelicht bzw. typische LED-Lampe)
    public var bulbDiameterMM: Double {
        switch self {
        case .ledTealight: return 38
        case .usbLED: return 25
        case .e14: return 37
        case .e27: return 60
        }
    }

    /// Höhe von der Sockeloberseite bis zur Oberkante des Leuchtmittels (inkl. Fassung)
    public var heightMM: Double {
        switch self {
        case .ledTealight: return 25
        case .usbLED: return 30
        case .e14: return 110
        case .e27: return 150
        }
    }

    /// Ob ein Kabel durch den Sockel geführt wird
    public var needsCable: Bool { self != .ledTealight }

    /// Netzspannung
    public var isMains: Bool { self == .e14 || self == .e27 }

    /// Teelicht: Mulde innen. USB-LED: Säule außen. Fassung: Außendurchmesser der Fassung,
    /// die beim eckigen Sockel in den Ständer geklebt wird (E14 gemessen an Baumarkt-Fassungen).
    public var defaultHolderDiameterMM: Double {
        switch self {
        case .ledTealight: return 39.5
        case .usbLED: return 25
        case .e14: return 23
        case .e27: return 40
        }
    }

    /// Loch in der Sockelplatte (Teelicht: keins)
    public var holeDiameterMM: Double {
        switch self {
        case .ledTealight: return 0
        case .usbLED: return 9            // USB-Stecker passt nicht, Kabel schon; Puck-Kabel
        case .e14, .e27: return 10.5      // Gewinderohr M10×1 der Fassung
        }
    }

    /// Breite des Kabelkanals im Sockel
    var cableSlotWidthMM: Double {
        switch self {
        case .ledTealight: return 0
        case .usbLED: return 5
        case .e14, .e27: return 7.5
        }
    }

    /// Aussparung unter der Platte für Mutter/Unterlegscheibe der Fassung bzw. Kabelknick
    var nutPocketDiameterMM: Double {
        switch self {
        case .ledTealight: return 0
        case .usbLED: return 14
        case .e14, .e27: return 20
        }
    }
}

/// Sockel, Deckel und Licht einer Lampe (Bauart „Schirm mit Sockel und Deckel“).
public struct LampSettings: Codable, Sendable, Equatable {
    public var lightSource: LightSource = .ledTealight
    public var generateBase = false
    public var generateLid = false
    /// Spiel zwischen Steckring des Deckels und Schirm
    public var lidClearanceMM: Double = 0.4
    /// Lüftungsloch im Deckel (0 = geschlossen)
    public var ventDiameterMM: Double = 20
    /// Eigene Maße, falls die gekaufte Lichtquelle abweicht (nil = Standard der Lichtquelle)
    public var bulbDiameterOverrideMM: Double?
    public var bulbHeightOverrideMM: Double?
    public var holderDiameterOverrideMM: Double?
    public var holeDiameterOverrideMM: Double?

    public init() {}

    /// Durchmesser des Leuchtmittels (für die Abstandsprüfung)
    public var bulbDiameterMM: Double {
        get { bulbDiameterOverrideMM ?? lightSource.bulbDiameterMM }
        set { bulbDiameterOverrideMM = newValue }
    }

    /// Höhe des Leuchtmittels über dem Sockel
    public var bulbHeightMM: Double {
        get { bulbHeightOverrideMM ?? lightSource.heightMM }
        set { bulbHeightOverrideMM = newValue }
    }

    /// Teelicht: Innendurchmesser der Mulde. USB-LED: Durchmesser der Säule. Fassung: Außendurchmesser der Fassung.
    public var holderDiameterMM: Double {
        get { holderDiameterOverrideMM ?? lightSource.defaultHolderDiameterMM }
        set { holderDiameterOverrideMM = newValue }
    }

    /// Loch für Kabel bzw. Gewinderohr der Fassung
    public var holeDiameterMM: Double {
        get { holeDiameterOverrideMM ?? lightSource.holeDiameterMM }
        set { holeDiameterOverrideMM = newValue }
    }

    /// Ob eigene Maße gesetzt sind
    public var hasCustomDimensions: Bool {
        bulbDiameterOverrideMM != nil || bulbHeightOverrideMM != nil || holderDiameterOverrideMM != nil
            || holeDiameterOverrideMM != nil
    }

    /// Setzt die Maße auf die Standardwerte der Lichtquelle zurück.
    public mutating func resetDimensions() {
        bulbDiameterOverrideMM = nil
        bulbHeightOverrideMM = nil
        holderDiameterOverrideMM = nil
        holeDiameterOverrideMM = nil
    }

    private enum CodingKeys: String, CodingKey {
        case lightSource, generateBase, generateLid, lidClearanceMM, ventDiameterMM
        case bulbDiameterOverrideMM, bulbHeightOverrideMM, holderDiameterOverrideMM, holeDiameterOverrideMM
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LampSettings()
        lightSource = try c.decodeIfPresent(LightSource.self, forKey: .lightSource) ?? d.lightSource
        generateBase = try c.decodeIfPresent(Bool.self, forKey: .generateBase) ?? d.generateBase
        generateLid = try c.decodeIfPresent(Bool.self, forKey: .generateLid) ?? d.generateLid
        lidClearanceMM = try c.decodeIfPresent(Double.self, forKey: .lidClearanceMM) ?? d.lidClearanceMM
        ventDiameterMM = try c.decodeIfPresent(Double.self, forKey: .ventDiameterMM) ?? d.ventDiameterMM
        bulbDiameterOverrideMM = try c.decodeIfPresent(Double.self, forKey: .bulbDiameterOverrideMM)
        bulbHeightOverrideMM = try c.decodeIfPresent(Double.self, forKey: .bulbHeightOverrideMM)
        holderDiameterOverrideMM = try c.decodeIfPresent(Double.self, forKey: .holderDiameterOverrideMM)
        holeDiameterOverrideMM = try c.decodeIfPresent(Double.self, forKey: .holeDiameterOverrideMM)
    }
}

// MARK: - Sockel und Deckel

public enum LampPartsBuilder {
    /// Dicke der Fußplatte (untere Lage mit Mutter-Aussparung + obere Lage)
    public static let plateLowerMM = 4.0
    public static let plateUpperMM = 4.0
    public static var plateThicknessMM: Double { plateLowerMM + plateUpperMM }
    static let wallMM = 2.5
    static let footOverhangMM = 4.0
    static let lidPlateMM = 3.0

    /// Grundform des Schirms für Sockel und Deckel.
    struct Footprint {
        /// Außenkontur des Schirms (bei Steckplatten inkl. Pfosten)
        var outer: Extrusion.Outline
        /// Maß, auf das der Schirm gesteckt wird (nil = kein Steckring, z. B. Steckplatten)
        var plug: Extrusion.Outline?
        /// Lichter Innenraum
        var inner: Extrusion.Outline
        /// Höhe des Steckrings (unterer Rand des Schirms)
        var plugHeight: Double
        /// Höhe des Deckel-Steckrings (oberer Rand des Schirms)
        var lidPlugHeight: Double
    }

    static func footprint(_ s: LithophaneSettings) -> Footprint? {
        switch s.shape {
        case .flat:
            return nil
        case .cylinder:
            let c = s.cylinder
            let outerR = c.innerRadiusMM + s.totalThicknessMM
            return Footprint(outer: .circle(radius: outerR), plug: .circle(radius: c.baseDiameterMM / 2),
                             inner: .circle(radius: c.innerRadiusMM),
                             plugHeight: max(2, c.rimBottomMM - 0.5), lidPlugHeight: max(2, c.rimTopMM - 0.5))
        case .box:
            let b = s.box
            let size = s.printSizeMM
            switch b.construction {
            case .onePiece:
                return Footprint(outer: .rect(width: size.x, depth: size.y),
                                 plug: .rect(width: b.baseWidthMM, depth: b.baseDepthMM),
                                 inner: .rect(width: b.innerWidthMM, depth: b.innerDepthMM),
                                 plugHeight: max(2, b.rimBottomMM - 0.5), lidPlugHeight: max(2, b.rimTopMM - 0.5))
            case .panels:
                return Footprint(outer: .rect(width: size.x, depth: size.y), plug: nil,
                                 inner: .rect(width: b.innerWidthMM, depth: b.innerDepthMM),
                                 plugHeight: 4, lidPlugHeight: 4)
            }
        }
    }

    static func grown(_ o: Extrusion.Outline, by d: Double) -> Extrusion.Outline {
        switch o {
        case .circle(let r): return .circle(radius: r + d)
        case .rect(let w, let h): return .rect(width: w + 2 * d, depth: h + 2 * d)
        }
    }

    static func ring(outer: Extrusion.Outline, inner: Extrusion.Outline, bottom: Double, top: Double) -> Mesh {
        let segments = 96
        return Extrusion.annulus(outer: Extrusion.plate(outer, segments: segments),
                                 inner: Extrusion.plate(inner, segments: segments), bottom: bottom, top: top)
    }

    /// Sockel: Fußplatte (mit Kabelkanal), Steckring für den Schirm und Halterung für das Licht. Steht auf Z = 0.
    /// Eckige Lampen bekommen einen Rahmen mit Rippen statt einer vollen Platte (warpt nicht).
    public static func base(_ s: LithophaneSettings) -> Mesh? {
        guard let f = footprint(s) else { return nil }
        if s.shape == .box { return frameBase(s, f) }
        let light = s.lamp.lightSource
        let foot = grown(f.outer, by: footOverhangMM)
        var mesh = Mesh()
        let z1 = plateLowerMM, z2 = plateThicknessMM

        // Fußplatte in zwei Lagen
        if light.needsCable {
            let hole = holeDiameter(s)
            let slot = min(light.cableSlotWidthMM, hole - 1)
            let pocket = max(light.nutPocketDiameterMM, hole + 4)
            let lower = Extrusion.slottedPlate(foot, holeRadius: pocket / 2, slotWidth: slot)
            let upper = Extrusion.slottedPlate(foot, holeRadius: hole / 2, slotWidth: slot)
            mesh.append(Extrusion.prism(lower, bottom: 0, top: z1))
            mesh.append(Extrusion.prism(upper, bottom: z1, top: z2))
        } else {
            mesh.append(Extrusion.prism(Extrusion.plate(foot), bottom: 0, top: z2))
        }

        // Steckring bzw. Randleiste
        if let plug = f.plug {
            mesh.append(ring(outer: plug, inner: grown(plug, by: -wallMM), bottom: z2, top: z2 + f.plugHeight))
        } else {
            let lipInner = grown(f.outer, by: 0.6)
            mesh.append(ring(outer: grown(lipInner, by: wallMM), inner: lipInner, bottom: z2, top: z2 + f.plugHeight))
        }

        // Halterung für das Licht
        switch light {
        case .ledTealight:
            let r = holderDiameter(s) / 2
            mesh.append(ring(outer: .circle(radius: r + 2), inner: .circle(radius: r), bottom: z2, top: z2 + 6))
        case .usbLED:
            // Säule für LED-Streifen bzw. Puck, Kabel läuft innen durch
            let column = holderDiameter(s) / 2
            mesh.append(ring(outer: .circle(radius: column), inner: .circle(radius: holeDiameter(s) / 2),
                             bottom: z2, top: z2 + 30))
        case .e14, .e27:
            break // Fassung wird mit Gewinderohr und Mutter direkt durch die Platte geschraubt
        }
        return mesh
    }

    // MARK: Rahmen-Sockel für eckige Lampen

    static let frameRimMM = 11.0
    static let frameCornerRadiusMM = 8.0
    static let ribWidthMM = 5.0
    static let hubRadiusMM = 22.0
    /// Kabelkanal unter dem Sockel (nach unten offen)
    static let channelHeightMM = 4.0
    /// Absatz im Ständer, auf dem die Fassung sitzt
    static let ledgeMM = 2.0
    static let socketCableHoleMM = 12.0
    static let standHeightMM = 20.0
    static let standWallMM = 3.0
    /// Spiel für den Kleber zwischen Fassung und Ständer
    static let glueGapMM = 0.4

    /// Rechteck mit runden Ecken, gegen den Uhrzeigersinn. Beginnt oben links am Ende der geraden Oberkante
    /// und endet oben rechts, die Oberkante ist also die schließende Kante. Gleich viele Punkte für jeden Radius.
    static func roundedRect(width: Double, depth: Double, radius: Double, cornerSegments: Int = 12) -> [Extrusion.Point2] {
        let r = min(radius, width / 2 - 0.01, depth / 2 - 0.01)
        let cx = width / 2 - r, cy = depth / 2 - r
        let centers = [(-cx, cy), (-cx, -cy), (cx, -cy), (cx, cy)]
        var points = [Extrusion.Point2]()
        for (k, c) in centers.enumerated() {
            let start = Double.pi / 2 * Double(k + 1)
            for i in 0...cornerSegments {
                let a = start + Double.pi / 2 * Double(i) / Double(cornerSegments)
                points.append(Extrusion.Point2(c.0 + r * cos(a), c.1 + r * sin(a)))
            }
        }
        return points
    }

    /// Breite des Rahmens: mindestens so breit, dass Schirm bzw. Steckring ganz aufliegen.
    static func frameRim(_ f: Footprint, width: Double, depth: Double) -> Double {
        let support: Extrusion.Outline = f.plug.map { grown($0, by: -wallMM) } ?? f.inner
        var rim = frameRimMM
        if case .rect(let sw, let sd) = support {
            rim = max(rim, (width - sw) / 2 + 1, (depth - sd) / 2 + 1)
        }
        return min(rim, min(width, depth) / 2 - hubRadiusMM - 2)
    }

    /// Eckiger Sockel: Rahmen mit runden Ecken, vier Diagonalrippen und Nabe in der Mitte.
    /// Fassungen (E14/E27) werden in einen Ständer geklebt, der auf der Kabelseite ganz offen ist,
    /// damit der Netzstecker nicht durchgefädelt werden muss.
    static func frameBase(_ s: LithophaneSettings, _ f: Footprint) -> Mesh {
        guard case .rect(let w, let d) = grown(f.outer, by: footOverhangMM) else { return Mesh() }
        let light = s.lamp.lightSource
        let h = plateThicknessMM
        let rim = frameRim(f, width: w, depth: d)
        let outer = roundedRect(width: w, depth: d, radius: frameCornerRadiusMM)
        let inner = roundedRect(width: w - 2 * rim, depth: d - 2 * rim, radius: max(frameCornerRadiusMM - rim, 0) + 1)
        let slot = light.cableSlotWidthMM
        var mesh = Mesh()

        // Rahmen; mit Kabel unten ein Kanal nach hinten (+Y) durch den Rand
        if light.needsCable {
            let hw = slot / 2
            var cShape = [Extrusion.Point2(-hw, d / 2)] + outer + [Extrusion.Point2(hw, d / 2)]
            cShape += [Extrusion.Point2(hw, d / 2 - rim)] + inner.reversed() + [Extrusion.Point2(-hw, d / 2 - rim)]
            mesh.append(Extrusion.prism(cShape, bottom: 0, top: channelHeightMM))
            mesh.append(Extrusion.annulus(outer: outer, inner: inner, bottom: channelHeightMM, top: h))
        } else {
            mesh.append(Extrusion.annulus(outer: outer, inner: inner, bottom: 0, top: h))
        }

        // Nabe und Halterung für das Licht
        var hubR = hubRadiusMM
        switch light {
        case .ledTealight:
            let r = holderDiameter(s) / 2
            hubR = max(hubR, r + 2)
            mesh.append(Extrusion.prism(Extrusion.circle(radius: hubR), bottom: 0, top: h))
            mesh.append(ring(outer: .circle(radius: r + 2), inner: .circle(radius: r), bottom: h, top: h + 6))
        case .usbLED:
            let column = holderDiameter(s) / 2
            let hole = holeDiameter(s) / 2
            hubR = max(hubR, column)
            mesh.append(Extrusion.prism(Extrusion.slottedPlate(.circle(radius: hubR), holeRadius: hole, slotWidth: min(slot, 2 * hole - 1)),
                                        bottom: 0, top: h))
            mesh.append(ring(outer: .circle(radius: column), inner: .circle(radius: hole), bottom: h, top: h + 30))
        case .e14, .e27:
            let bore = standBoreDiameter(s) / 2
            let standR = bore + standWallMM
            hubR = max(hubR, standR + 4)
            let seat = channelHeightMM + ledgeMM
            mesh.append(Extrusion.prism(Extrusion.slottedPlate(.circle(radius: hubR), holeRadius: socketCableHoleMM / 2, slotWidth: slot),
                                        bottom: 0, top: seat))
            mesh.append(Extrusion.prism(Extrusion.slottedPlate(.circle(radius: hubR), holeRadius: bore, slotWidth: slot),
                                        bottom: seat, top: h))
            mesh.append(Extrusion.prism(Extrusion.slottedPlate(.circle(radius: standR), holeRadius: bore, slotWidth: slot),
                                        bottom: h, top: h + standHeightMM))
        }

        // Diagonalrippen von der Nabe in die Ecken
        let cx = w / 2 - frameCornerRadiusMM, cy = d / 2 - frameCornerRadiusMM
        for (sx, sy) in [(1.0, 1.0), (-1.0, 1.0), (-1.0, -1.0), (1.0, -1.0)] {
            let len = (cx * cx + cy * cy).squareRoot()
            let ux = sx * cx / len, uy = sy * cy / len           // Richtung
            let nx = -uy * ribWidthMM / 2, ny = ux * ribWidthMM / 2 // halbe Breite quer
            let a = hubR - 2
            let rib = [Extrusion.Point2(ux * a - nx, uy * a - ny), Extrusion.Point2(ux * len - nx, uy * len - ny),
                       Extrusion.Point2(ux * len + nx, uy * len + ny), Extrusion.Point2(ux * a + nx, uy * a + ny)]
            mesh.append(Extrusion.prism(rib, bottom: 0, top: h))
        }

        // Steckring bzw. Randleiste
        if let plug = f.plug {
            mesh.append(ring(outer: plug, inner: grown(plug, by: -wallMM), bottom: h, top: h + f.plugHeight))
        } else {
            let lipInner = grown(f.outer, by: 0.6)
            mesh.append(ring(outer: grown(lipInner, by: wallMM), inner: lipInner, bottom: h, top: h + f.plugHeight))
        }
        return mesh
    }

    /// Innendurchmesser des Ständers: Fassung plus Spiel für den Kleber
    static func standBoreDiameter(_ s: LithophaneSettings) -> Double {
        max(socketCableHoleMM + 2, s.lamp.holderDiameterMM) + glueGapMM
    }

    /// Loch, auf sinnvolle Werte begrenzt (Kabelschlitz muss hineinpassen)
    static func holeDiameter(_ s: LithophaneSettings) -> Double {
        let light = s.lamp.lightSource
        guard light.needsCable else { return 0 }
        var hole = max(4, s.lamp.holeDiameterMM)
        if light == .usbLED { hole = min(hole, holderDiameter(s) - 4) }
        return hole
    }

    /// Mulde bzw. Säule, auf sinnvolle Werte begrenzt
    static func holderDiameter(_ s: LithophaneSettings) -> Double {
        switch s.lamp.lightSource {
        case .ledTealight: return max(10, s.lamp.holderDiameterMM)
        case .usbLED: return max(12, s.lamp.holderDiameterMM)
        case .e14, .e27: return max(socketCableHoleMM + 2, s.lamp.holderDiameterMM)
        }
    }

    /// Deckel: Platte mit Lüftungsloch und Steckring nach unten. Gedruckt mit der Platte auf dem Bett.
    public static func lid(_ s: LithophaneSettings) -> Mesh? {
        guard let f = footprint(s) else { return nil }
        let plate = grown(f.outer, by: 1)
        let vent = max(0, s.lamp.ventDiameterMM) / 2
        var mesh = Mesh()
        if vent > 1 {
            let ventShape: Extrusion.Outline
            switch plate {
            case .circle: ventShape = .circle(radius: vent)
            case .rect: ventShape = .rect(width: 2 * vent, depth: 2 * vent)
            }
            mesh.append(ring(outer: plate, inner: ventShape, bottom: 0, top: lidPlateMM))
        } else {
            mesh.append(Extrusion.prism(Extrusion.plate(plate), bottom: 0, top: lidPlateMM))
        }
        if f.plug != nil {
            // Steckring sitzt innen im Schirm
            let outer = grown(f.inner, by: -s.lamp.lidClearanceMM)
            mesh.append(ring(outer: outer, inner: grown(outer, by: -wallMM), bottom: lidPlateMM,
                             top: lidPlateMM + f.lidPlugHeight))
        } else {
            // Steckplatten: Randleiste außen herum
            let lipInner = grown(f.outer, by: 0.6)
            mesh.append(ring(outer: grown(lipInner, by: wallMM), inner: lipInner, bottom: lidPlateMM,
                             top: lidPlateMM + f.lidPlugHeight))
        }
        return mesh
    }

    /// Prüft Lichtquelle, Abstand und Wärme.
    static func check(_ s: LithophaneSettings, into issues: inout [ValidationIssue]) {
        guard let f = footprint(s) else { return }
        let light = s.lamp.lightSource
        let innerMin: Double
        switch f.inner {
        case .circle(let r): innerMin = 2 * r
        case .rect(let w, let d): innerMin = min(w, d)
        }
        let shadeHeight = s.shape == .cylinder ? s.cylinder.heightMM : s.box.heightMM
        let bulb = s.lamp.bulbDiameterMM
        let gap = (innerMin - bulb) / 2
        let minimumGap: Double = light.isMains ? 12 : 3
        if gap < 0 {
            issues.append(.init(.error, "Die Lichtquelle (Ø \(Int(bulb)) mm) passt nicht in den Schirm (innen \(Int(innerMin)) mm)."))
        } else if gap < minimumGap {
            issues.append(.init(.warning, "Nur \(String(format: "%.0f", gap)) mm Abstand zwischen Licht und Schirm – mindestens \(Int(minimumGap)) mm empfohlen, damit PLA nicht warm wird und kein heller Fleck entsteht."))
        }
        if s.lamp.bulbHeightMM > shadeHeight - 5 {
            issues.append(.init(.warning, "Das Leuchtmittel ist etwa \(Int(s.lamp.bulbHeightMM)) mm hoch und ragt über den Schirm (\(Int(shadeHeight)) mm)."))
        }
        if light.isMains {
            issues.append(.init(.warning, "Netzspannung: Nur LED-Leuchtmittel (E14 bis 5 W, E27 bis 9 W) und eine Fassung mit Zugentlastung verwenden. Anschluss nur, wenn du dich damit auskennst."))
            if s.filamentID != FilamentPreset.whitePETG.id {
                issues.append(.init(.info, "Für Fassungen ist PETG die bessere Wahl: Es verträgt mehr Wärme als PLA (PLA wird ab etwa 55 °C weich)."))
            }
        }
        if s.lamp.generateBase {
            let outerPlug: Double
            switch f.plug ?? f.inner {
            case .circle(let r): outerPlug = 2 * r - 2 * wallMM
            case .rect(let w, let d): outerPlug = min(w, d) - 2 * wallMM
            }
            if light == .ledTealight || light == .usbLED,
               holderDiameter(s) + (light == .ledTealight ? 4 : 0) > outerPlug {
                issues.append(.init(.error, "Die Halterung für die Lichtquelle (Ø \(Int(holderDiameter(s))) mm) ist breiter als der Sockel innen."))
            }
            if light.isMains, s.shape == .box,
               standBoreDiameter(s) + 2 * standWallMM > outerPlug {
                issues.append(.init(.error, "Der Ständer für die Fassung (Ø \(Int(standBoreDiameter(s) + 2 * standWallMM)) mm) ist breiter als der Sockel innen."))
            }
        }
        if light.needsCable && !s.lamp.generateBase {
            issues.append(.init(.info, "Tipp: „Sockel erzeugen“ einschalten – er hat einen Kabelkanal und eine Halterung für die Lichtquelle."))
        }
    }
}

// MARK: - Druckteile und Vorschau

extension LampPartsBuilder {
    /// Objekteinstellungen für Sockel und Deckel: normale Festigkeit, schnelle Schichten.
    public static let partSettings: [(key: String, value: String)] = [
        ("fill_density", "25%"),
        ("layer_height", "0.2"),
        ("brim_type", "no_brim"),
        ("brim_width", "0"),
    ]

    /// Der Sockel ist groß und flach: mit Brim, damit die Ecken nicht hochkommen.
    public static let baseSettings: [(key: String, value: String)] = [
        ("fill_density", "25%"),
        ("layer_height", "0.2"),
        ("brim_type", "outer_only"),
        ("brim_width", "5"),
    ]

    /// Ob für diese Einstellungen Sockel oder Deckel erzeugt werden.
    public static func hasParts(_ s: LithophaneSettings) -> Bool {
        s.shape != .flat && (s.lamp.generateBase || s.lamp.generateLid)
    }

    /// Sockel und Deckel als Druckobjekte (ohne Position).
    public static func printObjects(_ s: LithophaneSettings, name: String) -> [PrintObject] {
        guard s.shape != .flat else { return [] }
        var objects = [PrintObject]()
        let prefix = name.isEmpty ? "" : name + " "
        if s.lamp.generateBase, let base = base(s) {
            objects.append(PrintObject(name: prefix + "Sockel", mesh: base.centeredOnBed(), slicerSettings: baseSettings))
        }
        if s.lamp.generateLid, let lid = lid(s) {
            objects.append(PrintObject(name: prefix + "Deckel", mesh: lid.centeredOnBed(), slicerSettings: partSettings))
        }
        return objects
    }

    /// Setzt Sockel unter und Deckel auf den Schirm (Druckkoordinaten: Z nach oben, Schirm ab Z = 0).
    static func assembled(shade: Mesh, settings s: LithophaneSettings) -> Mesh {
        guard hasParts(s) else { return shade }
        let shadeHeight = Float(s.shape == .cylinder ? s.cylinder.heightMM : s.box.heightMM)
        var mesh = Mesh()
        var lift: Float = 0
        if s.lamp.generateBase, let base = base(s) {
            lift = Float(plateThicknessMM)
            mesh.append(base)
        }
        mesh.append(shade.translated(by: Vec3(0, 0, lift)))
        if s.lamp.generateLid, let lid = lid(s) {
            let top = lift + shadeHeight + Float(lidPlateMM)
            mesh.append(lid.mapped { Vec3($0.x, -$0.y, top - $0.z) })
        }
        return mesh
    }

    /// Gesamthöhe der zusammengebauten Lampe.
    static func assembledHeight(_ s: LithophaneSettings) -> Double {
        let shadeHeight = s.shape == .cylinder ? s.cylinder.heightMM : s.box.heightMM
        guard s.shape != .flat else { return shadeHeight }
        return shadeHeight + (s.lamp.generateBase ? plateThicknessMM : 0) + (s.lamp.generateLid ? lidPlateMM : 0)
    }
}
