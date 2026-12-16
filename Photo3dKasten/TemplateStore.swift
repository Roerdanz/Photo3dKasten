import Foundation
import LithoCore
import Observation

/// Speichert eigene Vorlagen als JSON unter ~/Library/Application Support/Photo3dKasten/Vorlagen.json.
@MainActor
@Observable
final class TemplateStore {
    private(set) var userTemplates: [LithoTemplate] = []
    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("Photo3dKasten", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("Vorlagen.json")
        load()
    }

    var allTemplates: [LithoTemplate] { LithoTemplate.builtIn + userTemplates }

    func template(id: UUID) -> LithoTemplate? {
        allTemplates.first { $0.id == id }
    }

    func isBuiltIn(_ template: LithoTemplate) -> Bool {
        LithoTemplate.builtIn.contains { $0.id == template.id }
    }

    /// Speichert die Einstellungen unter einem Namen (gleichnamige Vorlage wird ersetzt).
    func save(name: String, settings: LithophaneSettings) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var stored = settings
        stored.crop = CropSettings() // Ausschnitt gehört zum Foto, nicht zur Vorlage
        if let index = userTemplates.firstIndex(where: { $0.name == trimmed }) {
            userTemplates[index].settings = stored
        } else {
            userTemplates.append(LithoTemplate(name: trimmed, settings: stored))
        }
        persist()
    }

    func delete(_ template: LithoTemplate) {
        userTemplates.removeAll { $0.id == template.id }
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([LithoTemplate].self, from: data) else { return }
        userTemplates = list
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(userTemplates) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
