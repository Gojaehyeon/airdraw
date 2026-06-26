import SwiftUI
import ARKit
import SceneKit

/// SwiftUI wrapper around an `ARSCNView` that detects a horizontal surface
/// (the paper / desk), lets the user tap to anchor the reference image onto
/// it, and keeps that image glued to the surface in world space so it reads
/// as if it were printed on the paper while you trace.
struct ARTracingView: UIViewRepresentable {
    @ObservedObject var store: OverlayStore

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView(frame: .zero)
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.sync()
    }

    static func dismantleUIView(_ uiView: ARSCNView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, ARSCNViewDelegate, ARCoachingOverlayViewDelegate, UIGestureRecognizerDelegate {
        private let store: OverlayStore
        private weak var sceneView: ARSCNView?

        /// Container anchored to the surface. Holds position + yaw + scale.
        private var anchorNode: SCNNode?
        /// Child that actually shows the textured image (fixed flat rotation).
        private var imageNode: SCNNode?

        /// Translucent fills drawn over detected planes until the image is placed.
        private var planeVisuals: [UUID: SCNNode] = [:]

        // Cached signatures so we only do expensive work when inputs change.
        private var lastFilter: TraceFilter?
        private var lastImage: UIImage?
        private var lastResetToken = 0

        init(store: OverlayStore) {
            self.store = store
            super.init()
        }

        // MARK: Setup / teardown

        func attach(to view: ARSCNView) {
            sceneView = view
            view.delegate = self
            view.automaticallyUpdatesLighting = true
            view.scene = SCNScene()

            addCoaching(to: view)
            addGestures(to: view)
            runSession()

            // Keep the screen awake while tracing.
            UIApplication.shared.isIdleTimerDisabled = true
        }

        func teardown() {
            sceneView?.session.pause()
            UIApplication.shared.isIdleTimerDisabled = false
        }

        private func runSession() {
            guard ARWorldTrackingConfiguration.isSupported else { return }
            let config = ARWorldTrackingConfiguration()
            config.planeDetection = [.horizontal]
            config.environmentTexturing = .none
            sceneView?.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        }

        // MARK: Live sync from SwiftUI state

        func sync() {
            // Reset requested: tear down the placed image, show plane guides again.
            if store.resetToken != lastResetToken {
                lastResetToken = store.resetToken
                removePlacedImage()
            }

            // Opacity is cheap — apply every time.
            anchorNode?.opacity = CGFloat(store.opacity)

            // Rebuild texture only when the source image or filter changed.
            if let processed = store.processedImage,
               store.filter != lastFilter || store.sourceImage !== lastImage {
                lastFilter = store.filter
                lastImage = store.sourceImage
                if imageNode != nil { applyTexture(processed) }
            }
        }

        // MARK: Coaching overlay

        private func addCoaching(to view: ARSCNView) {
            let coaching = ARCoachingOverlayView()
            coaching.delegate = self
            coaching.session = view.session
            coaching.goal = .horizontalPlane
            coaching.activatesAutomatically = true
            coaching.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(coaching)
            NSLayoutConstraint.activate([
                coaching.topAnchor.constraint(equalTo: view.topAnchor),
                coaching.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                coaching.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                coaching.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ])
        }

        // MARK: Gestures

        private func addGestures(to view: ARSCNView) {
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            let rotate = UIRotationGestureRecognizer(target: self, action: #selector(handleRotate(_:)))
            for g in [tap, pan, pinch, rotate] as [UIGestureRecognizer] {
                g.delegate = self
                view.addGestureRecognizer(g)
            }
        }

        @objc private func handleTap(_ g: UITapGestureRecognizer) {
            guard let view = sceneView, anchorNode == nil else { return }
            guard let transform = surfaceTransform(at: g.location(in: view)) else { return }
            placeImage(at: transform)
        }

        @objc private func handlePan(_ g: UIPanGestureRecognizer) {
            guard !store.locked, let node = anchorNode, let view = sceneView else { return }
            guard let transform = surfaceTransform(at: g.location(in: view)) else { return }
            node.simdPosition = transform.columns.3.xyz
        }

        @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
            guard !store.locked, let node = anchorNode else { return }
            if g.state == .changed || g.state == .ended {
                let s = Float(g.scale)
                node.simdScale *= SIMD3<Float>(repeating: s)
                g.scale = 1
            }
        }

        @objc private func handleRotate(_ g: UIRotationGestureRecognizer) {
            guard !store.locked, let node = anchorNode else { return }
            if g.state == .changed || g.state == .ended {
                node.eulerAngles.y -= Float(g.rotation)
                g.rotation = 0
            }
        }

        // Allow pinch + rotate (and pan) to run together for natural manipulation.
        nonisolated func gestureRecognizer(_ g: UIGestureRecognizer,
                                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            !(g is UITapGestureRecognizer || other is UITapGestureRecognizer)
        }

        // MARK: Placement

        /// Raycasts from a screen point to the nearest horizontal surface.
        private func surfaceTransform(at point: CGPoint) -> simd_float4x4? {
            guard let view = sceneView,
                  let query = view.raycastQuery(from: point,
                                                allowing: .estimatedPlane,
                                                alignment: .horizontal),
                  let result = view.session.raycast(query).first else { return nil }
            return result.worldTransform
        }

        private func placeImage(at transform: simd_float4x4) {
            guard let processed = store.processedImage else { return }

            let container = SCNNode()
            container.simdPosition = transform.columns.3.xyz

            let plane = SCNPlane(width: 0.2, height: 0.2)
            let node = SCNNode(geometry: plane)
            node.eulerAngles.x = -.pi / 2 // lay flat, facing up

            container.addChildNode(node)
            container.opacity = CGFloat(store.opacity)
            sceneView?.scene.rootNode.addChildNode(container)

            anchorNode = container
            imageNode = node
            lastFilter = store.filter
            lastImage = store.sourceImage
            applyTexture(processed)

            clearPlaneVisuals()
            store.isPlaced = true
        }

        /// Updates the plane geometry + material to match the image's aspect ratio.
        private func applyTexture(_ image: UIImage) {
            guard let node = imageNode, let plane = node.geometry as? SCNPlane else { return }

            let aspect = image.size.height == 0 ? 1 : image.size.width / image.size.height
            let longSide: CGFloat = 0.2
            if aspect >= 1 {
                plane.width = longSide
                plane.height = longSide / aspect
            } else {
                plane.height = longSide
                plane.width = longSide * aspect
            }

            let material = SCNMaterial()
            material.diffuse.contents = image
            material.isDoubleSided = true
            material.lightingModel = .constant // show true colors, ignore AR lighting
            plane.materials = [material]
        }

        private func removePlacedImage() {
            anchorNode?.removeFromParentNode()
            anchorNode = nil
            imageNode = nil
            lastImage = nil
            lastFilter = nil
        }

        // MARK: Plane visualization

        nonisolated func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
            guard let planeAnchor = anchor as? ARPlaneAnchor else { return }
            Task { @MainActor in
                self.store.surfaceReady = true
                self.addPlaneVisual(node: node, for: planeAnchor)
            }
        }

        nonisolated func renderer(_ renderer: SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) {
            guard let planeAnchor = anchor as? ARPlaneAnchor else { return }
            Task { @MainActor in
                self.updatePlaneVisual(for: planeAnchor)
            }
        }

        private func addPlaneVisual(node: SCNNode, for anchor: ARPlaneAnchor) {
            guard anchorNode == nil, planeVisuals[anchor.identifier] == nil,
                  let device = sceneView?.device,
                  let geometry = ARSCNPlaneGeometry(device: device) else { return }
            geometry.update(from: anchor.geometry)
            let material = geometry.firstMaterial
            material?.diffuse.contents = UIColor.systemGreen.withAlphaComponent(0.12)
            material?.isDoubleSided = true
            let visual = SCNNode(geometry: geometry)
            node.addChildNode(visual)
            planeVisuals[anchor.identifier] = visual
        }

        private func updatePlaneVisual(for anchor: ARPlaneAnchor) {
            guard let visual = planeVisuals[anchor.identifier],
                  let geometry = visual.geometry as? ARSCNPlaneGeometry else { return }
            geometry.update(from: anchor.geometry)
        }

        private func clearPlaneVisuals() {
            planeVisuals.values.forEach { $0.removeFromParentNode() }
            planeVisuals.removeAll()
        }
    }
}

// MARK: - Helpers

extension SIMD4 where Scalar == Float {
    /// The xyz translation component of a transform column.
    var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}
