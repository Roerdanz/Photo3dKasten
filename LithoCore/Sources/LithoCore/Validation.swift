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
        let fmt: (Double) -> String = { String(format: "%.0f", $0) }

        // Druckraum
        switch s.orientation {
        case .upright:
            if s.widthMM > printer.bedX {
                issues.append(.init(.error, "Breite \(fmt(s.widthMM)) mm ist größer als das Druckbett (\(fmt(printer.bedX)) mm)."))
            }
            if s.heightMM > printer.maxZ {
                issues.append(.init(.error, "Höhe \(fmt(s.heightMM)) mm ist stehend höher als der Druckraum (\(fmt(printer.maxZ)) mm)."))
            }
            if s.heightMM / max(0.1, s.totalThicknessMM) > 40 {
                issues.append(.init(.info, "Hohe, dünne Platte: Der Export setzt automatisch einen Brim (Haftrand), damit sie nicht umkippt."))
            }
        case .flat:
            let fits = s.widthMM <= printer.bedX && s.heightMM <= printer.bedY
            let fitsRotated = s.heightMM <= printer.bedX && s.widthMM <= printer.bedY
            if !fits && !fitsRotated {
                issues.append(.init(.error, "\(fmt(s.widthMM)) × \(fmt(s.heightMM)) mm passt nicht auf das Druckbett (\(fmt(printer.bedX)) × \(fmt(printer.bedY)) mm)."))
            } else if !fits {
                issues.append(.init(.info, "Passt nur um 90° gedreht auf das Bett – in PrusaSlicer einmal drehen."))
            }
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
        if s.borderWidthMM > 0 && s.borderWidthMM < 1.5 {
            issues.append(.init(.warning, "Ein Rahmen unter 1,5 mm ist sehr zerbrechlich."))
        }
        if s.borderWidthMM * 2 >= min(s.widthMM, s.heightMM) - 2 {
            issues.append(.init(.error, "Der Rahmen ist so breit, dass kein Platz für das Bild bleibt."))
        }

        // Auflösung
        if s.resolutionMM < printer.nozzleMM / 4 {
            issues.append(.init(.info, "Feiner als \(String(format: "%.2f", printer.nozzleMM / 4)) mm bringt mit einer \(String(format: "%.1f", printer.nozzleMM))-mm-Düse kaum mehr Details, nur größere Dateien."))
        }
        let points = (s.widthMM / max(0.05, s.resolutionMM)) * (s.heightMM / max(0.05, s.resolutionMM))
        if points > 4_000_000 {
            issues.append(.init(.warning, "Sehr viele Messpunkte (\(Int(points / 1_000_000)) Mio.): Export und PrusaSlicer werden langsam. Auflösung gröber stellen."))
        }
        return issues
    }
}
