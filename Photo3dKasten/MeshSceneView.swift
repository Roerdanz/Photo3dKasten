import AppKit
import LithoCore
import SceneKit
import SwiftUI

/// 3D-Vorschau des Modells mit SceneKit. Mit der Maus drehen, mit Scrollen zoomen.
struct MeshSceneView: NSViewRepresentable {
    let mesh: Mesh
    let revision: Int

    final class Coordinator {
        var revision = -1
        let modelNode = SCNNode()
        let cameraNode = SCNNode()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = NSColor.windowBackgroundColor

        let scene = SCNScene()
        scene.rootNode.addChildNode(context.coordinator.modelNode)

        let camera = SCNCamera()
        camera.fieldOfView = 35
        camera.zNear = 1
        camera.zFar = 5000
        context.coordinator.cameraNode.camera = camera
        scene.rootNode.addChildNode(context.coordinator.cameraNode)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 350
        scene.rootNode.addChildNode(ambient)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.eulerAngles = SCNVector3(x: -0.6, y: 0.5, z: 0) // schräg von oben links: Relief wird sichtbar
        scene.rootNode.addChildNode(key)

        view.scene = scene
        view.pointOfView = context.coordinator.cameraNode
        update(view, context: context, resetCamera: true)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        update(view, context: context, resetCamera: false)
    }

    private func update(_ view: SCNView, context: Context, resetCamera: Bool) {
        let coordinator = context.coordinator
        guard coordinator.revision != revision else { return }
        let sizeChanged = coordinator.modelNode.geometry == nil
            || abs(Float(coordinator.modelNode.boundingBox.max.x - coordinator.modelNode.boundingBox.min.x) - mesh.size.x) > 0.5
            || abs(Float(coordinator.modelNode.boundingBox.max.y - coordinator.modelNode.boundingBox.min.y) - mesh.size.y) > 0.5
        coordinator.revision = revision
        coordinator.modelNode.geometry = Self.geometry(for: mesh)

        if resetCamera || sizeChanged {
            let size = mesh.size
            let distance = CGFloat(max(size.x, size.y)) * 1.7
            coordinator.cameraNode.position = SCNVector3(x: 0, y: 0, z: distance)
            coordinator.cameraNode.eulerAngles = SCNVector3(x: 0, y: 0, z: 0)
            view.pointOfView = coordinator.cameraNode
        }
    }

    static func geometry(for mesh: Mesh) -> SCNGeometry {
        let normals = mesh.vertexNormals()
        let vertexSource = SCNGeometrySource(vertices: mesh.vertices.map {
            SCNVector3(x: CGFloat($0.x), y: CGFloat($0.y), z: CGFloat($0.z))
        })
        let normalSource = SCNGeometrySource(normals: normals.map {
            SCNVector3(x: CGFloat($0.x), y: CGFloat($0.y), z: CGFloat($0.z))
        })
        var indices = [UInt32]()
        indices.reserveCapacity(mesh.triangles.count * 3)
        for t in mesh.triangles {
            indices.append(t.a)
            indices.append(t.b)
            indices.append(t.c)
        }
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [vertexSource, normalSource], elements: [element])

        let material = SCNMaterial()
        material.diffuse.contents = NSColor(calibratedWhite: 0.96, alpha: 1)
        material.specular.contents = NSColor(calibratedWhite: 0.15, alpha: 1)
        material.lightingModel = .blinn
        geometry.materials = [material]
        return geometry
    }
}
