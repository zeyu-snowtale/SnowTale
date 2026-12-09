import Cocoa
import SpriteKit

@main struct MultiDisplayTests {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            guard condition() else { fatalError("FAIL: \(message)") }
            checks += 1
            print("PASS: \(message)")
        }
        func display(_ id: UInt32, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ scale: CGFloat = 2) -> DisplayGeometry {
            let frame = CGRect(x: x, y: y, width: w, height: h)
            return DisplayGeometry(id: id, frame: frame,
                visibleFrame: frame.insetBy(dx: 0, dy: 30), primaryTop: 900, scale: scale)
        }
        let primary = display(101, 0, 0, 1440, 900)
        let left = display(102, -1920, -180, 1920, 1080, 1)
        let above = display(103, 120, 900, 1600, 1000)
        let below = display(104, 0, -1080, 1920, 1080, 1)
        check(left.quartzFrame == CGRect(x: -1920, y: 0, width: 1920, height: 1080), "negative X and lower bottom")
        check(above.quartzFrame.minY == -1000, "screen above primary has negative Quartz Y")
        check(below.quartzFrame.minY == 900, "screen below primary has positive Quartz Y")
        check(left.localPoint(CGPoint(x: -1800, y: -80)) == CGPoint(x: 120, y: 100), "mouse global to local")
        check(above.localRect(CGRect(x: 200, y: -800, width: 400, height: 300)) == CGRect(x: 80, y: 500, width: 400, height: 300), "upper display window coordinates")
        let dock = CGRect(x: -1500, y: 1010, width: 700, height: 60)
        check(left.ownsDock(dock) && !primary.ownsDock(dock) && !above.ownsDock(dock), "exactly one bottom Dock owner")
        check(!left.ownsDock(CGRect(x: -1910, y: 300, width: 60, height: 600)), "side Dock excluded as upstream")
        check(!left.ownsDock(CGRect(x: -1500, y: 1080, width: 700, height: 60)), "hidden Dock outside display excluded")
        let retina = display(102, -1920, -180, 1920, 1080, 2)
        check(retina.localRect(dock) == left.localRect(dock), "backing scale does not multiply logical coordinates")

        let delegate = AppDelegate()
        // Exercise actual SpriteKit scenes / windows without showing overlays,
        // replacing the user's running SnowTale, or changing system displays.
        delegate.renderingSuspended = true
        delegate.reconcileDisplays(geometries: [primary, left])
        check(delegate.overlays.count == 2, "two independent display contexts")
        let first = delegate.overlays[101]!
        let second = delegate.overlays[102]!
        check(first.scene !== second.scene && first.view !== second.view && first.window !== second.window, "independent windows, views and scenes")
        check(first.scene.display.scale == 2 && second.scene.display.scale == 1, "mixed scale scene contexts")
        check(!first.window.isVisible && !second.window.isVisible && first.view.isPaused && second.view.isPaused, "suspend hides windows and stops GPU views")
        check(delegate.scenes.filter { $0.allowsAudio }.count == 1, "single audio owner")
        func window(_ id: Int, _ bounds: CGRect, layer: Int = 0, owner: String = "Test App") -> [String: Any] {
            [kCGWindowLayer as String: NSNumber(value: layer),
             kCGWindowOwnerPID as String: NSNumber(value: 999999),
             kCGWindowNumber as String: NSNumber(value: id),
             kCGWindowBounds as String: bounds.dictionaryRepresentation,
             kCGWindowIsOnscreen as String: true,
             kCGWindowAlpha as String: 1.0,
             kCGWindowStoreType as String: 2,
             kCGWindowOwnerName as String: owner]
        }
        let geometry = [primary, left]
        let leftWindow = window(500, CGRect(x: -1800, y: 100, width: 500, height: 300))
        first.scene.pollWindows(dt: 0.1, windows: [leftWindow], displays: geometry)
        second.scene.pollWindows(dt: 0.1, windows: [leftWindow], displays: geometry)
        check(first.scene.piles[500] == nil && second.scene.piles[500]?.topY == 980, "window snow only on owning display with correct local Y")
        let spanning = window(501, CGRect(x: -200, y: 100, width: 400, height: 200))
        first.scene.pollWindows(dt: 0.1, windows: [spanning], displays: geometry)
        second.scene.pollWindows(dt: 0.1, windows: [spanning], displays: geometry)
        check(first.scene.piles[501]?.minX == 0 && second.scene.piles[501]!.minX > 1700, "spanning window has separate clipped top edges")
        check(first.scene.piles[501]!.width < 201 && second.scene.piles[501]!.width < 201, "off-display pile columns are not allocated")
        let moving = window(501, CGRect(x: -100, y: 100, width: 400, height: 200))
        // End Space grace so the normal drag path is exercised.
        first.scene.spaceGraceUntil = 0; second.scene.spaceGraceUntil = 0
        first.scene.pollWindows(dt: 0.1, windows: [moving], displays: geometry)
        second.scene.pollWindows(dt: 0.1, windows: [moving], displays: geometry)
        check(first.scene.piles[501]!.width > 201 && second.scene.piles[501]!.width < 101, "cross-display drag updates clipped pile widths")
        let fullscreen = window(502, left.quartzFrame)
        first.scene.pollWindows(dt: 0.1, windows: [fullscreen], displays: geometry)
        second.scene.pollWindows(dt: 0.1, windows: [fullscreen], displays: geometry)
        check(!first.scene.hasFullscreenApp && second.scene.hasFullscreenApp, "external fullscreen does not affect primary scene")
        let menu = window(503, CGRect(x: -1920, y: 0, width: 1920, height: 24), layer: 24, owner: "Window Server")
        let maximized = window(504, CGRect(x: -1920, y: 24, width: 1920, height: 1056))
        second.scene.pollWindows(dt: 0.1, windows: [menu, maximized], displays: geometry)
        check(!second.scene.hasFullscreenApp, "maximized window on Dock-less display is not native fullscreen")
        check(second.scene.piles[504] != nil && second.scene.piles[504]!.topY == 1056, "maximized external window retains top-edge snow")
        second.scene.pollWindows(dt: 0.1, windows: [leftWindow, menu, maximized], displays: geometry)
        check(second.scene.backdropWindowIDs.contains(504) && !second.scene.backdropWindowIDs.contains(500), "maximized backdrop has separate snow collision layer")
        for _ in 0..<1200 { second.scene.t += 1.0 / 60.0; second.scene.stepFlakes(1.0 / 60.0) }
        check(second.scene.piles[504]!.total > 0 && second.scene.piles[500]!.total > 0, "both maximized background and smaller foreground windows accumulate snow")
        let desktop = window(505, left.quartzFrame, owner: "Finder")
        second.scene.pollWindows(dt: 0.1, windows: [menu, desktop, leftWindow], displays: geometry)
        check(!second.scene.hasFullscreenApp && second.scene.piles[500] != nil, "Finder desktop on Dock-less screen does not suppress window snow")
        if !DockTracker.isAutoHideEnabled() {
            first.scene.applyDockFrame(dock, error: "", trusted: true)
            second.scene.applyDockFrame(dock, error: "", trusted: true)
            check(first.scene.dockRect == nil && second.scene.dockRect != nil, "measured Dock snow only on external display")
            let movedDock = CGRect(x: 400, y: 830, width: 700, height: 60)
            first.scene.applyDockFrame(movedDock, error: "", trusted: true)
            second.scene.applyDockFrame(movedDock, error: "", trusted: true)
            check(first.scene.dockRect != nil && second.scene.dockRect == nil, "Dock relocation removes old screen pile")
        }
        delegate.reconcileDisplays(geometries: [primary, left])
        check(delegate.overlays[101] === first, "unchanged display preserves scene")
        delegate.reconcileDisplays(geometries: [primary, above])
        check(delegate.overlays[102] == nil && second.window.contentView == nil && second.view.scene == nil, "unplug releases view and scene")
        check(delegate.overlays.count == 2 && delegate.overlays[103] != nil, "hot add creates only missing scene")
        delegate.reconcileDisplays(geometries: [primary, below])
        check(delegate.overlays[103] == nil && delegate.overlays[104] != nil, "layout above to below")
        let resized = display(104, -200, -800, 1280, 800, 2)
        let previous = delegate.overlays[104]!
        delegate.reconcileDisplays(geometries: [primary, resized])
        check(delegate.overlays[104] !== previous && previous.view.scene == nil, "resolution, origin and scale changes reset stale geometry")
        check(delegate.overlays[104]!.scene.size == CGSize(width: 1280, height: 800), "scene uses logical display size")
        delegate.applySnowfall(120)
        check(Cfg.targetFlakes == 120, "shared snowfall setting")
        delegate.applyDrift(32)
        check(delegate.scenes.allSatisfy { $0.ground?.maxH == 32 }, "drift updates all scene piles")
        delegate.toggleSnowOnWindows()
        check(!Cfg.snowOnWindows && delegate.scenes.allSatisfy { $0.piles.isEmpty }, "window snow toggle updates every screen")
        delegate.adjustBuddy(.puppy, delta: 1)
        check(Cfg.buddyCounts[0] == 2 && delegate.scenes.allSatisfy { $0.buddies.filter { $0.kind == .puppy }.count == 2 }, "buddy count changes once and synchronizes")
        delegate.toggleDockBuddy()
        check(delegate.scenes.allSatisfy { $0.buddies.isEmpty }, "buddy off clears all scenes")
        delegate.toggleDockBuddy()
        check(delegate.scenes.allSatisfy { $0.buddies.count == Cfg.buddyCounts.reduce(0, +) }, "buddy on restores all scenes")
        Cfg.showOverFullscreen = false
        let affected = delegate.overlays[104]!
        delegate.handleFullscreenState(true, overlay: affected)
        check(affected.hiddenForFullscreen && !first.hiddenForFullscreen && !delegate.hiddenForFullscreen, "fullscreen hiding is per display")
        delegate.handleFullscreenState(true, overlay: first)
        check(delegate.hiddenForFullscreen && delegate.scenes.allSatisfy { !$0.allowsAudio }, "all fullscreen views have no audio owner")
        delegate.handleFullscreenState(false, overlay: first)
        check(!delegate.hiddenForFullscreen && delegate.scenes.filter { $0.allowsAudio }.count == 1, "audio ownership resumes on visible display")
        delegate.togglePause()
        check(delegate.stopRequested && delegate.scenes.allSatisfy { $0.isPaused && !$0.snowfallEnabled }, "pause stops every scene")
        delegate.reconcileDisplays(geometries: [primary, left, above])
        check(delegate.scenes.allSatisfy { $0.isPaused && !$0.snowfallEnabled }, "hot plug while paused stays paused")
        delegate.togglePause()
        check(!delegate.stopRequested && delegate.scenes.allSatisfy { !$0.isPaused && $0.snowfallEnabled }, "resume restores every scene")
        delegate.reconcileDisplays(geometries: [])
        check(delegate.overlays.isEmpty, "all displays removed cleanly")
        delegate.reconcileDisplays(geometries: [primary])
        check(delegate.overlays.count == 1, "display returns after all removed")
        delegate.reconcileDisplays(geometries: [])
        print("\(checks) checks passed. Synthetic/offscreen tests only; no physical display rearrangement or visual dual-display acceptance.")
    }
}
