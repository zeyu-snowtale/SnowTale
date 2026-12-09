import Cocoa
import SpriteKit
import Metal
import QuartzCore

/// Explicit per-display rendering avoids SKView's cross-display frame scheduler.
@MainActor final class SnowRenderView: NSView {
    private let metalLayer = CAMetalLayer()
    private let renderer: SKRenderer
    private let queue: MTLCommandQueue
    private let inFlight = DispatchSemaphore(value: 2)
    private var lastFrame = -Double.infinity
    private(set) var scene: SnowScene?
    private(set) var presentedFrames: UInt64 = 0
    var isPaused = false
    var preferredFramesPerSecond = 60

    override init(frame: NSRect) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            fatalError("Metal device unavailable")
        }
        self.queue = queue
        renderer = SKRenderer(device: device)
        super.init(frame: frame)
        renderer.ignoresSiblingOrder = true
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.isOpaque = false
        metalLayer.backgroundColor = NSColor.clear.cgColor
        metalLayer.framebufferOnly = true
        metalLayer.maximumDrawableCount = 2
        metalLayer.allowsNextDrawableTimeout = true
        wantsLayer = true
        layer = metalLayer
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    func presentScene(_ next: SnowScene?) {
        scene?.overlayView = nil
        renderer.scene = nil
        scene = next
        if let next = next {
            next.overlayView = self
            next.prepareScene()
            renderer.scene = next
        }
        lastFrame = -Double.infinity
    }
    func render(at now: TimeInterval) {
        guard !isPaused, let scene = scene, window?.isVisible == true,
              bounds.width > 0, bounds.height > 0,
              now - lastFrame >= 0.9 / Double(preferredFramesPerSecond) else { return }
        guard inFlight.wait(timeout: .now()) == .success else { return }
        let scale = window?.backingScaleFactor ?? 1
        metalLayer.contentsScale = scale
        let pixels = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if metalLayer.drawableSize != pixels { metalLayer.drawableSize = pixels }
        if scene.size != bounds.size { scene.size = bounds.size }
        guard let drawable = metalLayer.nextDrawable(), let command = queue.makeCommandBuffer() else {
            inFlight.signal(); return
        }
        lastFrame = now
        renderer.update(atTime: now)
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        renderer.render(withViewport: CGRect(origin: .zero, size: pixels), commandBuffer: command, renderPassDescriptor: pass)
        command.present(drawable)
        let semaphore = inFlight
        command.addCompletedHandler { _ in semaphore.signal() }
        command.commit()
        presentedFrames += 1
    }
    override func mouseDown(with event: NSEvent) { scene?.mouseDown(with: event) }
    override func mouseDragged(with event: NSEvent) { scene?.mouseDragged(with: event) }
    override func mouseUp(with event: NSEvent) { scene?.mouseUp(with: event) }
}
