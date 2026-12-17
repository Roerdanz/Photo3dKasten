import Foundation

/// Ein Hinweis zu den Einstellungen.
public struct ValidationIssue: Sendable, Equatable, Identifiable {
    public enum Severity: Sendable, Equatable { case error, warning, info }

    public var severity: Severity
    public var message: String
    public var id: String { message }

    public init(_ severity: Severity, _ message: String) {
        self.severity = severity
        self.message = message
    }
}

public enum LithophaneValidator {
    /// Prüft Einstellungen gegen Druckraum und Erfahrungswerte.
    public static func check(_ s: LithophaneSettings, printer: PrinterProfile = .mk4) -> [ValidationIssue] {
        var issues = [ValidationIssue]()

        // Druckraum
        switch s.shape {
        case .flat:
            checkFlatSize(s, printer: printer, into: &issues)
        case .cylinder:
            checkCylinder(s, printer: printer, into: &issues)
        case .box:
            checkBox(s, printer: printer, into: &issues)
        }
        if s.shape != .flat {
            LampPartsBuilder.check(s, into: &issues)
            checkLampParts(s, printer: printer, into: &issues)
        }

        // Dicken
        if s.minThicknessMM >= s.maxThicknessMM {
            issues.append(.init(.error, "Die minimale Dicke muss kleiner als die maximale sein."))
        }
        if s.minThicknessMM < 2 * printer.nozzleMM {
            issues.append(.init(.warning, "Minimale Dicke unter \(String(format: "%.1f", 2 * printer.nozzleMM)) mm: helle Stellen können Löcher bekommen."))
        }
        if s.maxThicknessMM - s.minThicknessMM < 1.2 {
            issues.append(.init(.warning, "Wenig Dickenunterschied: Das Bild wird im Licht kontrastarm."))
        }
        if s.maxThicknessMM > 6 {
            issues.append(.init(.warning, "Über 6 mm lässt kaum noch Licht durch."))
        }

        // Rahmen
        if s.shape == .flat, s.borderWidthMM > 0 && s.borderWidthMM < 1.5 {
            issues.append(.init(.warning, "Ein Rahmen unter 1,5 mm ist sehr zerbrechlich."))
        }
        if s.shape == .flat, s.borderWidthMM * 2 >= min(s.widthMM, s.heightMM) - 2 {
            issues.append(.init(.error, "Der Rahmen ist so breit, dass kein Platz für das Bild bleibt."))
        }

        // Auflösung
        if s.resolutionMM < printer.nozzleMM / 4 {
            issues.append(.init(.info, "Feiner als \(String(format: "%.2f", printer.nozzleMM / 4)) mm bringt mit einer \(String(format: "%.1f", printer.nozzleMM))-mm-Düse kaum mehr Details, nur größere Dateien."))
        }
        let canvas = LithophaneLayout.canvas(for: s)
        let points = (canvas.width / max(0.05, s.resolutionMM)) * (canvas.height / max(0.05, s.resolutionMM))
        if points > 4_000_000 {
            issues.append(.init(.warning, "Sehr viele Messpunkte (\(Int(points / 1_000_000)) Mio.): Export und PrusaSlicer werden langsam. Auflösung gröber stellen."))
        }
        return issues
    }

    private static func mm(_ v: Double) -> String { String(format: "%.0f", v) }

    private static func checkFlatSize(_ s: LithophaneSettings, printer: PrinterProfile, into issues: inout [ValidationIssue]) {
        switch s.orientation {
        case .upright:
            if s.widthMM > printer.bedX {
                issues.append(.init(.error, "Breite \(mm(s.widthMM)) mm ist größer als das Druckbett (\(mm(printer.bedX)) mm)."))
            }
            if s.heightMM > printer.maxZ {
                issues.append(.init(.error, "Höhe \(mm(s.heightMM)) mm ist stehend höher als der Druckraum (\(mm(printer.maxZ)) mm)."))
            }
            if s.heightMM / max(0.1, s.totalThicknessMM) > 40 {
                issues.append(.init(.info, "Hohe, dünne Platte: Der Export setzt automatisch einen Brim (Haftrand), damit sie nicht umkippt."))
            }
        case .flat:
            let fits = s.widthMM <= printer.bedX && s.heightMM <= printer.bedY
            let fitsRotated = s.heightMM <= printer.bedX && s.widthMM <= printer.bedY
            if !fits && !fitsRotated {
                issues.append(.init(.error, "\(mm(s.widthMM)) × \(mm(s.heightMM)) mm passt nicht auf das Druckbett (\(mm(printer.bedX)) × \(mm(printer.bedY)) mm)."))
            } else if !fits {
                issues.append(.init(.info, "Passt nur um 90° gedreht auf das Bett – in PrusaSlicer einmal drehen."))
            }
        }
    }

    private static func checkBox(_ s: LithophaneSettings, printer: PrinterProfile, into issues: inout [ValidationIssue]) {
        let b = s.box
        if b.heightMM > printer.maxZ {
            issues.append(.init(.error, "Höhe \(mm(b.heightMM)) mm ist höher als der Druckraum (\(mm(printer.maxZ)) mm)."))
        }
        if min(b.baseWidthMM, b.baseDepthMM) < 30 {
            issues.append(.init(.error, "Innenmaß unter 30 mm: Darin hat keine Lichtquelle Platz."))
        }
        if b.rimTopMM + b.rimBottomMM >= b.heightMM - 10 {
            issues.append(.init(.error, "Die Ränder oben und unten lassen kaum Platz für die Bilder."))
        }
        switch b.construction {
        case .onePiece:
            let size = s.printSizeMM
            let fits = size.x <= printer.bedX && size.y <= printer.bedY
            let fitsRotated = size.y <= printer.bedX && size.x <= printer.bedY
            if !fits && !fitsRotated {
                issues.append(.init(.error, "Grundfläche \(mm(size.x)) × \(mm(size.y)) mm passt nicht auf das Druckbett."))
            }
            if b.rimBottomMM < 3 {
                issues.append(.init(.warning, "Unterer Rand unter 3 mm: Der Schirm sitzt wackelig auf dem Sockel."))
            }
            if b.cornerMM < 2 {
                issues.append(.init(.warning, "Ecken unter 2 mm sind sehr dünn und brechen leicht."))
            }
        case .panels:
            let tb = s.effectiveBorderThicknessMM
            if b.postSizeMM < 2 * b.slotDepthMM + tb + b.slotClearanceMM + 1 {
                issues.append(.init(.error, "Eckpfosten zu schmal für zwei Nuten: mindestens \(mm((2 * b.slotDepthMM + tb + b.slotClearanceMM + 1).rounded(.up))) mm."))
            }
            if b.slotDepthMM < 2 {
                issues.append(.init(.warning, "Nuttiefe unter 2 mm: Die Platten halten schlecht."))
            }
            if b.slotClearanceMM < 0.15 {
                issues.append(.init(.warning, "Weniger als 0,15 mm Spiel in der Nut: Die Platten klemmen eventuell."))
            }
            let footprints = BoxLithophaneBuilder.panelFootprints(s)
            if footprints.contains(where: { $0.0 > printer.bedX }) {
                issues.append(.init(.error, "Eine Platte ist breiter als das Druckbett."))
            } else if !BedPacking.pack(footprints, printer: printer).fits {
                issues.append(.init(.warning, "Nicht alle Teile passen auf eine Druckplatte. In PrusaSlicer auf zwei Druckaufträge verteilen."))
            }
        }
        issues.append(.init(.info, "Nur LED-Licht verwenden (LED-Teelicht oder LED-Lampe). Echte Kerzen und Glühbirnen machen PLA weich."))
    }

    private static func checkLampParts(_ s: LithophaneSettings, printer: PrinterProfile, into issues: inout [ValidationIssue]) {
        guard LampPartsBuilder.hasParts(s) else { return }
        var footprints: [(Double, Double)]
        if s.shape == .box && s.box.construction == .panels {
            footprints = BoxLithophaneBuilder.panelFootprints(s)
        } else {
            let size = s.printSizeMM
            footprints = [(size.x, size.y)]
        }
        for part in LampPartsBuilder.printObjects(s, name: "") {
            let size = part.mesh.size
            footprints.append((Double(size.x), Double(size.y)))
            if Double(size.x) > printer.bedX - 4 || Double(size.y) > printer.bedY - 4 {
                issues.append(.init(.error, "\(part.name) (\(mm(Double(size.x))) × \(mm(Double(size.y))) mm) passt nicht auf das Druckbett."))
            }
        }
        if !BedPacking.pack(footprints, printer: printer).fits {
            issues.append(.init(.info, "Schirm, Sockel und Deckel passen nicht zusammen auf eine Druckplatte. In PrusaSlicer einzelne Teile auf einen zweiten Druckauftrag verschieben."))
        }
    }

    private static func checkCylinder(_ s: LithophaneSettings, printer: PrinterProfile, into issues: inout [ValidationIssue]) {
        let c = s.cylinder
        let outer = s.printSizeMM.x
        if outer > min(printer.bedX, printer.bedY) {
            issues.append(.init(.error, "Außendurchmesser \(mm(outer)) mm passt nicht auf das Druckbett (\(mm(min(printer.bedX, printer.bedY))) mm)."))
        }
        if c.heightMM > printer.maxZ {
            issues.append(.init(.error, "Höhe \(mm(c.heightMM)) mm ist höher als der Druckraum (\(mm(printer.maxZ)) mm)."))
        }
        if c.baseDiameterMM < 30 {
            issues.append(.init(.error, "Sockeldurchmesser unter 30 mm: Darin hat keine Lichtquelle Platz."))
        }
        if c.rimTopMM + c.rimBottomMM >= c.heightMM - 10 {
            issues.append(.init(.error, "Die Ränder oben und unten lassen kaum Platz für das Bild."))
        }
        if c.rimBottomMM < 3 {
            issues.append(.init(.warning, "Unterer Rand unter 3 mm: Der Schirm sitzt wackelig auf dem Sockel."))
        }
        if c.clearanceMM < 0.2 {
            issues.append(.init(.warning, "Weniger als 0,2 mm Spiel: Der Schirm klemmt eventuell auf dem Sockel."))
        } else if c.clearanceMM > 1.5 {
            issues.append(.init(.warning, "Mehr als 1,5 mm Spiel: Der Schirm sitzt locker."))
        }
        if c.heightMM / max(1, outer) > 3 {
            issues.append(.init(.warning, "Sehr schlanker, hoher Schirm: Beim Drucken kann er wackeln. Ein Brim in PrusaSlicer hilft."))
        }
        issues.append(.init(.info, "Nur LED-Licht verwenden (LED-Teelicht oder LED-Lampe). Echte Kerzen und Glühbirnen machen PLA weich."))
    }
}
