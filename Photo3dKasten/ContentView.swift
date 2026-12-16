import LithoCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var model: AppModel
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        NavigationSplitView {
            SettingsPanel(model: model)
                .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 460)
        } detail: {
            PreviewArea(model: model)
        }
        .navigationTitle(model.sourceName.isEmpty ? "Photo3dKasten" : model.sourceName)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.showImporter = true
                } label: {
                    Label("Datei öffnen", systemImage: "folder")
                }
                .help("Foto aus einer Datei öffnen (⌘O)")

                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Fotos-Mediathek", systemImage: "photo.on.rectangle")
                }
                .help("Foto aus der Fotos-Mediathek wählen")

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
        .fileImporter(isPresented: $model.showImporter, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result {
                model.load(url: url)
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    model.load(data: data, name: "Foto aus Mediathek")
                } else {
                    model.errorMessage = "Das Foto konnte nicht aus der Mediathek geladen werden."
                }
                photoItem = nil
            }
        }
        .onChange(of: model.settings) { oldValue, newValue in
            if model.keepPhotoAspect,
               oldValue.widthMM != newValue.widthMM || oldValue.borderWidthMM != newValue.borderWidthMM {
                model.adjustHeightToPhoto()
            }
            model.scheduleUpdate()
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
