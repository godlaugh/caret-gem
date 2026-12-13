import AppKit
import ApplicationServices

@MainActor
final class GemPanel: NSPanel {
    private let gem = CAShapeLayer()
    private var centerPoint: CGPoint?
    private var lastSize: GemSize?
    private var lastColor: NSColor?
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        let frame = NSRect(x: 0, y: 0, width: 16, height: 16)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = true
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        let root = NSView(frame: frame)
        root.wantsLayer = true
        contentView = root
        gem.position = CGPoint(x: 8, y: 8)
        gem.lineWidth = GemSize.stroke
        gem.strokeColor = NSColor.black.withAlphaComponent(0.14).cgColor
        root.layer?.addSublayer(gem)
    }

    func display(at point: CGPoint, tint: NSColor, size: GemSize) {
        if lastColor != tint || lastSize != size {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if lastSize != size {
                gem.path = size.path
                lastSize = size
            }
            gem.fillColor = tint.cgColor
            CATransaction.commit()
            lastColor = tint
        }
        if centerPoint != point {
            setFrameOrigin(NSPoint(x: point.x.rounded() - 8, y: point.y.rounded() - 8))
            centerPoint = point
        }
        if !isVisible { orderFrontRegardless() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let reader = Reader()
    private let panel = GemPanel()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let defaults = UserDefaults.standard
    private var detection = DetectionMode(saved: UserDefaults.standard.string(forKey: "detectionMode"))
    private var editing: Mode = .chinese
    private var size = GemSize(saved: UserDefaults.standard.string(forKey: "gemSize"))
    private var position: GemPosition {
        GemPosition(saved: defaults.string(forKey: "gemPosition"))
    }
    private var paused = false
    private var trusted = false
    private var lastMode: Mode?
    private var lastSource: Source = .other
    private var task: Task<Void, Never>?
    private let palette: [(String, Int)] = [
        ("橙色", 0xF9691F), ("蓝色", 0x1677F2), ("绿色", 0x0DA779),
        ("紫色", 0x8850E0), ("玫红", 0xEC3774), ("金黄", 0xF5BC12),
        ("青色", 0x00ADCA), ("石墨", 0x34363C)
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.delegate = self
        status.menu = menu
        status.button?.image = NSImage(systemSymbolName: "diamond.lefthalf.filled", accessibilityDescription: "CaretGem")
        status.button?.toolTip = "CaretGem · 输入状态"
        trusted = AXIsProcessTrusted()
        if !trusted {
            status.button?.image = NSImage(systemSymbolName: "diamond", accessibilityDescription: "CaretGem 待授权")
            if !defaults.bool(forKey: "didRequestAccess") {
                defaults.set(true, forKey: "didRequestAccess")
                requestAccess()
            }
        }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let delay = await self.refresh()
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        task?.cancel()
    }

    private func hide() {
        if panel.isVisible { panel.orderOut(nil) }
        lastMode = nil
    }

    private func refresh() async -> Int {
        let access = AXIsProcessTrusted()
        if access != trusted {
            trusted = access
            status.button?.image = NSImage(systemSymbolName: access ? "diamond.lefthalf.filled" : "diamond",
                                           accessibilityDescription: "CaretGem")
        }
        guard !paused, trusted else { hide(); return 800 }
        let source = Source.current()
        lastSource = source
        guard source != .other,
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier else { hide(); return 240 }
        let strategy = detection
        let reading = await reader.sample(pid: pid, source: source, detection: strategy)
        guard !paused, strategy == detection, source == Source.current(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let anchor = reading.anchor, let primary = NSScreen.screens.first,
              let point = anchor.point(primaryTop: primary.frame.maxY,
                                       screens: NSScreen.screens.map(\.frame), position: position)
        else { hide(); return 175 }
        panel.display(at: point, tint: color(reading.mode), size: size)
        lastMode = reading.mode
        return anchor.fallback ? 125 : 80
    }

    private func rgb(_ n: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((n >> 16) & 255) / 255,
                green: CGFloat((n >> 8) & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
    }

    private func color(_ mode: Mode) -> NSColor {
        if mode == .unknown { return .systemGray }
        let value = defaults.object(forKey: mode.rawValue) as? Int
        return rgb(value ?? palette[mode == .chinese ? 0 : 1].1)
    }

    private func swatch(_ color: NSColor) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18))
        image.lockFocus()
        let path = NSBezierPath(roundedRect: NSRect(x: 3.5, y: 3.5, width: 11, height: 11),
                                xRadius: 2.3, yRadius: 2.3)
        var t = AffineTransform(translationByX: 9, byY: 9)
        t.rotate(byDegrees: 45)
        t.translate(x: -9, y: -9)
        path.transform(using: t)
        color.setFill()
        path.fill()
        image.unlockFocus()
        return image
    }

    @discardableResult
    private func add(_ target: NSMenu, _ title: String, _ action: Selector? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        target.addItem(item)
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let summary: String
        if !trusted { summary = "需要辅助功能权限" }
        else if paused { summary = "已暂停" }
        else if lastMode == .chinese { summary = "中文" }
        else if lastMode == .english { summary = "英文" }
        else if lastMode == .unknown { summary = "状态未知，试按 Shift" }
        else if lastSource == .other { summary = "等待搜狗拼音" }
        else { summary = "等待输入框" }
        add(menu, "CaretGem  ·  " + summary)
        if !trusted { add(menu, "打开辅助功能设置…", #selector(requestAccess)) }
        menu.addItem(.separator())
        let detectionMenu = NSMenu()
        for option in DetectionMode.allCases {
            let choice = add(detectionMenu, option.title, #selector(setDetection(_:)))
            choice.representedObject = option.rawValue
            choice.state = option == detection ? .on : .off
        }
        add(menu, "识别方式").submenu = detectionMenu
        menu.addItem(.separator())
        for mode in [Mode.chinese, .english] {
            let row = add(menu, mode == .chinese ? "中文颜色" : "英文颜色")
            row.image = swatch(color(mode))
            let sub = NSMenu()
            for (title, value) in palette {
                let choice = add(sub, title, #selector(pick(_:)))
                choice.image = swatch(rgb(value))
                choice.representedObject = mode.rawValue
                choice.tag = value
                choice.state = color(mode) == rgb(value) ? .on : .off
            }
            sub.addItem(.separator())
            add(sub, "自定义…", #selector(custom(_:))).representedObject = mode.rawValue
            row.submenu = sub
        }
        add(menu, "恢复默认颜色", #selector(reset))
        menu.addItem(.separator())
        let positions = NSMenu()
        for option in GemPosition.allCases {
            let choice = add(positions, option.title, #selector(setPosition(_:)))
            choice.representedObject = option.rawValue
            choice.state = option == position ? .on : .off
        }
        add(menu, "指示位置").submenu = positions
        let sizes = NSMenu()
        for option in GemSize.allCases {
            let choice = add(sizes, option.title, #selector(setSize(_:)))
            choice.representedObject = option.rawValue
            choice.state = option == size ? .on : .off
        }
        add(menu, "指示大小").submenu = sizes
        menu.addItem(.separator())
        add(menu, paused ? "继续显示" : "暂停显示", #selector(toggle))
        add(menu, "退出 CaretGem", #selector(quit)).keyEquivalent = "q"
    }

    @objc private func setDetection(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String, let choice = DetectionMode(rawValue: key),
              choice != detection else { return }
        detection = choice
        defaults.set(key, forKey: "detectionMode")
        hide()
    }
    @objc private func setSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let choice = GemSize(rawValue: raw) else { return }
        size = choice
        defaults.set(choice.rawValue, forKey: "gemSize")
    }
    @objc private func setPosition(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let choice = GemPosition(rawValue: raw) else { return }
        defaults.set(choice.rawValue, forKey: "gemPosition")
    }
    @objc private func requestAccess() {
        if !AXIsProcessTrusted() {
            let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    @objc private func toggle() { paused.toggle(); if paused { hide() } }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func reset() {
        defaults.removeObject(forKey: Mode.chinese.rawValue)
        defaults.removeObject(forKey: Mode.english.rawValue)
    }
    @objc private func pick(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        defaults.set(sender.tag, forKey: key)
    }
    @objc private func custom(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let mode = Mode(rawValue: id) else { return }
        editing = mode
        let picker = NSColorPanel.shared
        picker.setTarget(nil)
        picker.showsAlpha = false
        picker.color = color(mode)
        picker.title = mode == .chinese ? "中文颜色" : "英文颜色"
        picker.setTarget(self)
        picker.setAction(#selector(changed(_:)))
        NSApp.activate()
        picker.makeKeyAndOrderFront(nil)
    }
    @objc private func changed(_ sender: NSColorPanel) {
        guard let c = sender.color.usingColorSpace(.sRGB) else { return }
        func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        defaults.set((byte(c.redComponent) << 16) | (byte(c.greenComponent) << 8) |
                     byte(c.blueComponent), forKey: editing.rawValue)
    }
}
