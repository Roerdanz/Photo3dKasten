import LithoCore
import SwiftUI
import UniformTypeIdentifiers

/// Rechte Seite: Ablagefläche für Fotos und die drei Vorschauen.
struct PreviewArea: View {
    @Bindable var model: AppModel
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            if let image = model.sourceImage {
                Picker("Ansicht", selection: $model.previewMode) {
                    ForEach(PreviewMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 420)
                .padding(10)

                ZStack(alignment: .topTrailing) {
                    switch model.previewMode {
                    case .photo:
                        PhotoCropView(model: model, image: image)
                    case .backlit:
                        BacklitView(image: model.backlitImage)
                    case .model3D:
                        if let mesh = model.previewMesh {
                            MeshSceneView(mesh: mesh, revision: model.meshRevision)
                        } else {
                            Color.clear
                        }
                    }
                    if model.isUpdating {
                        ProgressView()
                            .controlSize(.small)
                            .padding(12)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                DropPlaceholder()
            }
            StatusBar(model: model)
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $dropTargeted) { providers in
            model.handleDrop(providers)
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.accentColor, lineWidth: 4)
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct DropPlaceholder: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("Foto hierher ziehen")
                .font(.title2)
            Text("oder oben rechts „Datei öffnen“ bzw. „Fotos-Mediathek“ wählen")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Foto mit verschiebbarem Ausschnittsrahmen.
private struct PhotoCropView: View {
    @Bindable var model: AppModel
    let image: CGImage
    @State private var dragStart: CropSettings?

    var body: some View {
        GeometryReader { geo in
            let fit = Self.aspectFit(CGSize(width: image.width, height: image.height), in: geo.size)
            let r = model.cropRect
            let crop = CGRect(x: fit.minX + r.x * fit.width, y: fit.minY + r.y * fit.height,
                              width: r.width * fit.width, height: r.height * fit.height)
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .frame(width: fit.width, height: fit.height)
                    .offset(x: fit.minX, y: fit.minY)
                Path { path in
                    path.addRect(fit)
                    path.addRect(crop)
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                Rectangle()
                    .stroke(Color.white, lineWidth: 2)
                    .frame(width: crop.width, height: crop.height)
                    .offset(x: crop.minX, y: crop.minY)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { drag in
                        if dragStart == nil { dragStart = model.settings.crop }
                        guard let start = dragStart, fit.width > 0, fit.height > 0 else { return }
                        model.moveCrop(from: start,
                                       dx: drag.translation.width / fit.width,
                                       dy: drag.translation.height / fit.height)
                    }
                    .onEnded { _ in dragStart = nil }
            )
        }
        .padding(16)
    }

    static func aspectFit(_ size: CGSize, in bounds: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0, bounds.width > 0, bounds.height > 0 else { return .zero }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
    }
}

/// Simulierter Blick auf die beleuchtete Lithophanie.
private struct BacklitView: View {
    let image: CGImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.85)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .colorMultiply(Color(red: 1.0, green: 0.9, blue: 0.75)) // warmweißes Licht
                    .shadow(color: .orange.opacity(0.35), radius: 24)
                    .padding(24)
            }
        }
    }
}

private struct StatusBar: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 16) {
            if model.sourceImage != nil {
                let s = model.settings
                Text("\(format(s.widthMM)) × \(format(s.heightMM)) mm, \(format(s.minThicknessMM, 1))–\(format(s.totalThicknessMM, 1)) mm dick")
                Text(s.orientation.displayName)
            }
            Spacer()
            if model.isExporting {
                ProgressView().controlSize(.small)
            }
            if let message = model.statusMessage {
                Text(message)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private func format(_ value: Double, _ digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)))
    }
}
