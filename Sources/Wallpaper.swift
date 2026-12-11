import AppKit
import ImageIO

/// 桌面壁纸库：扫描本地壁纸文件夹、切换壁纸、按间隔轮播
@MainActor
final class WallpaperStore {
    static let shared = WallpaperStore()

    private(set) var urls: [URL] = []
    private(set) var currentIndex = 0
    private(set) var rotating = false
    private(set) var intervalMinutes = 5
    var onChange: (() -> Void)?

    private var timer: Timer?

    private static let folderName = "SnowTale壁纸"
    private static let imageExts: Set<String> = ["jpg", "jpeg", "png", "heic"]

    /// 随 App 一起打包的壁纸（Contents/Resources/Wallpapers），保证开箱就有图可选
    private static var bundledRoot: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("Wallpapers", isDirectory: true)
    }

    private init() {
        let ud = UserDefaults.standard
        intervalMinutes = ud.object(forKey: "wic_wall_interval") as? Int ?? 5
        rotating = ud.object(forKey: "wic_wall_rotate") as? Bool ?? false
        currentIndex = ud.object(forKey: "wic_wall_index") as? Int ?? 0
        reload()
    }

    // MARK: - 扫描

    func reload() {
        let fm = FileManager.default
        var found: [URL] = []

        // ① 内置壁纸：即使不动任何设置，面板里也有三张可点
        if let bundled = Self.bundledRoot, fm.fileExists(atPath: bundled.path) {
            let entries = (try? fm.contentsOfDirectory(at: bundled,
                                                       includingPropertiesForKeys: nil)) ?? []
            found += entries
                .filter { Self.imageExts.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        }

        // ② 用户自己的壁纸文件夹（递归，子目录也认）
        let root = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Pictures/\(Self.folderName)", isDirectory: true)
        var mine: [URL] = []
        if fm.fileExists(atPath: root.path) {
            let e = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey],
                                  options: [.skipsHiddenFiles, .skipsPackageDescendants])
            while let u = e?.nextObject() as? URL {
                if Self.imageExts.contains(u.pathExtension.lowercased()) { mine.append(u) }
            }
        }
        mine.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        found += mine

        urls = found
        if currentIndex >= urls.count { currentIndex = 0 }
    }

    /// 前 `builtInCount` 张来自 App 内置资源
    var builtInCount: Int {
        guard let bundled = Self.bundledRoot else { return 0 }
        return urls.filter { $0.path.hasPrefix(bundled.path) }.count
    }

    // MARK: - 缩略图

    nonisolated static func thumbnail(_ url: URL, maxPixel: Int = 360) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    // MARK: - 应用壁纸

    func apply(index: Int) {
        guard urls.indices.contains(index) else { return }
        currentIndex = index
        UserDefaults.standard.set(index, forKey: "wic_wall_index")
        let url = urls[index]
        let opts: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSNumber(value: NSImageScaling.scaleAxesIndependently.rawValue)
        ]
        for screen in NSScreen.screens {
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: opts)
        }
        onChange?()
    }

    func next() {
        guard !urls.isEmpty else { return }
        apply(index: (currentIndex + 1) % urls.count)
    }

    // MARK: - 轮播

    func setRotating(_ on: Bool) {
        rotating = on
        UserDefaults.standard.set(on, forKey: "wic_wall_rotate")
        restartTimer()
        onChange?()
    }

    func cycleInterval() {
        let steps = [1, 5, 15, 30, 60]
        let i = steps.firstIndex(of: intervalMinutes) ?? 1
        intervalMinutes = steps[(i + 1) % steps.count]
        UserDefaults.standard.set(intervalMinutes, forKey: "wic_wall_interval")
        restartTimer()
        onChange?()
    }

    private func restartTimer() {
        timer?.invalidate()
        timer = nil
        guard rotating else { return }
        let t = Timer(timeInterval: Double(intervalMinutes) * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.next() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func resumeIfNeeded() { restartTimer() }
}

/// 壁纸缩略图按钮：圆角缩略图 + 选中金边
final class WallpaperThumbButton: NSView {
    var onClick: (() -> Void)?
    private let imgView = NSImageView()
    var isPicked = false { didSet { refreshRing() } }

    init(url: URL, size: NSSize) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        layer?.cornerRadius = 6
        layer?.borderWidth = 1.5
        imgView.image = WallpaperStore.thumbnail(url)
        imgView.imageScaling = .scaleAxesIndependently
        imgView.wantsLayer = true
        imgView.layer?.cornerRadius = 5
        imgView.layer?.masksToBounds = true
        imgView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imgView)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size.width),
            heightAnchor.constraint(equalToConstant: size.height),
            imgView.topAnchor.constraint(equalTo: topAnchor, constant: 1.5),
            imgView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1.5),
            imgView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1.5),
            imgView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1.5),
        ])
        refreshRing()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }

    private func refreshRing() {
        layer?.borderColor = (isPicked ? PanelTheme.accentGold
                                       : NSColor(calibratedWhite: 1, alpha: 0.12)).cgColor
    }
}