import SwiftUI

@main
struct Photo3dKastenApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Photo3dKasten") {
            ContentView(model: model)
                .frame(minWidth: 960, minHeight: 640)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Foto öffnen …") { model.showImporter = true }
                    .keyboardShortcut("o")
            }
            CommandGroup(after: .saveItem) {
                Button(model.seriesMode ? "Serie exportieren …" : "Als 3MF exportieren …") { model.export(.threeMF) }
                    .keyboardShortcut("e")
                    .disabled(!model.canExport)
                Button("Als STL exportieren …") { model.export(.stl) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(!model.canExport || model.seriesMode)
            }
        }
    }
}
