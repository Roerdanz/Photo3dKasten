import LithoCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var model: AppModel
    @State private var photoItems: [PhotosPickerItem] = []

    var body: some View {
        NavigationSplitView {
            SettingsPanel(model: model)
                .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 460)
        } detail: {
            PreviewArea(model: model)
        }
        .navigationTitle(model.seriesMode ? "Serie: \(model.settings.shape.displayName)" : model.settings.shape.displayName)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.showImporter = true
                } label: {
                    Label("Datei öffnen", systemImage: "folder")
                }
                .help("Foto aus einer Datei öffnen (⌘O)")

                PhotosPicker(selection: $photoItems, maxSelectionCount: 12, matching: .images) {
                    Label("Fotos-Mediathek", systemImage: "photo.on.rectangle")
                }
                .help("Foto aus der Fotos-Mediathek wählen")

                if model.seriesMode {
                    Button {
                        model.exportSeries()
                    } label: {
                        Label("Serie exportieren", systemImage: "square.and.arrow.up.on.square")
                    }
                    .disabled(!model.canExport)
                    .help("Alle Fotos als 3MF-Dateien in einen Ordner speichern")
                } else {
                    Menu {
                        Button("3MF für PrusaSlicer (empfohlen) …") { model.export(.threeMF) }
                        Button("STL …") { model.export(.stl) }
                    } label: {
                        Label("Exportieren", systemImage: "square.and.arrow.up")
                    }
                    .disabled(!model.canExport)
                    .help("Druckdatei speichern")
                }
            }
        }
        .fileImporter(isPresented: $model.showImporter, allowedContentTypes: [.image],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                model.load(urls: urls)
            }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for (index, item) in items.enumerated() {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        model.load(data: data, name: "Mediathek-Foto \(index + 1)")
                    } else {
                        model.errorMessage = "Ein Foto konnte nicht aus der Mediathek geladen werden."
                    }
                }
                photoItems = []
            }
        }
        .onChange(of: model.settings) { oldValue, newValue in
            if model.keepPhotoAspect, newValue.shape == .flat,
               oldValue.widthMM != newValue.widthMM || oldValue.borderWidthMM != newValue.borderWidthMM
                || oldValue.shape != newValue.shape {
                model.adjustHeightToPhoto()
            }
            model.scheduleUpdate()
        }
        .onChange(of: model.seriesMode) { _, _ in
            model.adjustHeightToPhoto()
            model.scheduleUpdate(immediately: true)
        }
        .onChange(of: model.seriesOptions) { _, _ in
            model.scheduleUpdate(immediately: true)
        }
        .onChange(of: model.keepPhotoAspect) { _, keep in
            if keep { model.adjustHeightToPhoto() }
        }
        .alert("Hoppla", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
