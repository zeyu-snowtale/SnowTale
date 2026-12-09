import Cocoa

setbuf(stdout, nil)

// Read-only diagnostics never start overlays or contend with the official app.
if CommandLine.arguments.contains("--display-info") {
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        for d in DisplayGeometry.current() {
            print("display=\(d.id) appKit=\(d.frame) quartz=\(d.quartzFrame) scale=\(d.scale)")
        }
    }
    exit(0)
}

// Single-instance guard: launching the app again (e.g. double-clicking WinterIsComing.app
// while it already snows) must not spawn a second overlay
let lockFD = open("/tmp/winter-is-coming.\(getuid()).lock", O_CREAT | O_RDWR, 0o644)
if lockFD >= 0 && flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
    print("❄︎ SnowTale 已在运行，请先从原版菜单栏退出，再打开多屏版。")
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let alert = NSAlert()
        alert.messageText = "SnowTale 已在运行"
        alert.informativeText = "请先点击原版菜单栏雪花图标，选择退出，再打开 SnowTale MultiDisplay。这样可避免重复下雪和音频叠加。"
        alert.addButton(withTitle: "好的")
        alert.runModal()
    }
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)   // no Dock icon
    app.run()
}
