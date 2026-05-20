import AppKit
import Foundation

private let languageDefaultsKey = "SizeCapsuleLanguage"

private enum AppLanguage: String {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
}

private enum SelectionReadResult {
    case paths([String])
    case permissionDenied
    case unavailable
}

private final class FinderSelectionReader {
    private let script = NSAppleScript(source: """
    tell application "Finder"
        set selectedItems to selection as alias list
        if (count of selectedItems) is 0 then return ""
        set pathText to ""
        repeat with selectedItem in selectedItems
            set pathText to pathText & POSIX path of selectedItem & linefeed
        end repeat
        return pathText
    end tell
    """)

    func readSelection() -> SelectionReadResult {
        var error: NSDictionary?
        let output = script?.executeAndReturnError(&error)

        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int
            return code == -1743 ? .permissionDenied : .unavailable
        }

        let text = output?.stringValue ?? ""
        let paths = text
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty }

        return .paths(paths)
    }
}

private final class SizeComputer {
    private let fileManager = FileManager.default
    private let keys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .totalFileAllocatedSizeKey,
        .fileAllocatedSizeKey,
        .fileSizeKey
    ]

    func totalSize(paths: [String], isCancelled: () -> Bool) -> UInt64? {
        var total: UInt64 = 0

        for path in paths {
            if isCancelled() { return nil }
            total &+= size(of: URL(fileURLWithPath: path), isCancelled: isCancelled)
        }

        return total
    }

    private func size(of url: URL, isCancelled: () -> Bool) -> UInt64 {
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }

        if values.isDirectory == true {
            return directorySize(url: url, isCancelled: isCancelled)
        }

        return byteSize(from: values)
    }

    private func directorySize(url: URL, isCancelled: () -> Bool) -> UInt64 {
        var total = allocatedSize(url)
        var scanned = 0

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return total
        }

        for case let childURL as URL in enumerator {
            scanned += 1
            if scanned % 128 == 0, isCancelled() { return 0 }

            guard let values = try? childURL.resourceValues(forKeys: keys) else { continue }
            total &+= byteSize(from: values)
        }

        return total
    }

    private func allocatedSize(_ url: URL) -> UInt64 {
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        return byteSize(from: values)
    }

    private func byteSize(from values: URLResourceValues) -> UInt64 {
        if let totalFileAllocatedSize = values.totalFileAllocatedSize {
            return UInt64(max(0, totalFileAllocatedSize))
        }
        if let fileAllocatedSize = values.fileAllocatedSize {
            return UInt64(max(0, fileAllocatedSize))
        }
        if let fileSize = values.fileSize {
            return UInt64(max(0, fileSize))
        }
        return 0
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let finderReader = FinderSelectionReader()
    private let sizeComputer = SizeComputer()
    private let sizeQueue = DispatchQueue(label: "io.github.hboyboy3277.sizecapsule.size", qos: .utility)

    private var timer: DispatchSourceTimer?
    private var currentPaths: [String] = []
    private var currentWorkItem: DispatchWorkItem?
    private var currentDisplayText = "-- MB"
    private var currentDisplayColor = NSColor.systemBlue
    private var currentLanguage: AppLanguage = {
        let savedLanguage = UserDefaults.standard.string(forKey: languageDefaultsKey)
        return savedLanguage.flatMap(AppLanguage.init(rawValue:)) ?? .english
    }()

    private let selectedItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let sizeItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let hintItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let refreshItem = NSMenuItem(title: "", action: #selector(refreshNow), keyEquivalent: "r")
    private let privacyItem = NSMenuItem(title: "", action: #selector(openPrivacySettings), keyEquivalent: "")
    private let languageMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let englishItem = NSMenuItem(title: "English", action: #selector(selectEnglish), keyEquivalent: "")
    private let simplifiedChineseItem = NSMenuItem(title: "简体中文", action: #selector(selectSimplifiedChinese), keyEquivalent: "")
    private let quitItem = NSMenuItem(title: "", action: #selector(quit), keyEquivalent: "q")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        configureMenu()
        updateStaticText()
        pollSelection()
        startTimer()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.title = ""
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.toolTip = localized("Size Capsule", "体积胶囊")
        renderCapsule(text: currentDisplayText, color: .systemBlue)
    }

    private func configureMenu() {
        let menu = NSMenu()
        menu.delegate = self

        for item in [selectedItem, sizeItem, hintItem] {
            item.isEnabled = false
            menu.addItem(item)
        }

        menu.addItem(.separator())

        refreshItem.target = self
        menu.addItem(refreshItem)

        privacyItem.target = self
        menu.addItem(privacyItem)

        let languageMenu = NSMenu()
        englishItem.target = self
        simplifiedChineseItem.target = self
        languageMenu.addItem(englishItem)
        languageMenu.addItem(simplifiedChineseItem)
        languageMenuItem.submenu = languageMenu
        menu.addItem(languageMenuItem)

        menu.addItem(.separator())

        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func updateStaticText() {
        statusItem.button?.toolTip = localized("Size Capsule", "体积胶囊")
        refreshItem.title = localized("Refresh Now", "立即刷新")
        privacyItem.title = localized("Open Privacy Settings", "打开隐私授权设置")
        languageMenuItem.title = localized("Language", "语言")
        englishItem.state = currentLanguage == .english ? .on : .off
        simplifiedChineseItem.state = currentLanguage == .simplifiedChinese ? .on : .off
        quitItem.title = localized("Quit Size Capsule", "退出体积胶囊")

        updateMenuForCurrentState()
        updateDisplay(text: currentDisplayText, color: currentDisplayColor)
    }

    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + .milliseconds(500), repeating: .milliseconds(900), leeway: .milliseconds(250))
        timer.setEventHandler { [weak self] in
            self?.pollSelection()
        }
        timer.resume()
        self.timer = timer
    }

    private func pollSelection() {
        switch finderReader.readSelection() {
        case .permissionDenied:
            currentWorkItem?.cancel()
            currentPaths = []
            updateDisplay(text: localized("Access", "需授权"), color: .systemOrange)
            selectedItem.title = localized("Current: Finder access needed", "当前：需要 Finder 授权")
            sizeItem.title = localized("Size: -- MB", "大小：-- MB")
            hintItem.title = localized("Allow Size Capsule to control Finder", "请允许体积胶囊控制 Finder")

        case .unavailable:
            currentWorkItem?.cancel()
            currentPaths = []
            updateDisplay(text: "-- MB", color: .systemGray)
            selectedItem.title = localized("Current: Finder unavailable", "当前：Finder 不可用")
            sizeItem.title = localized("Size: -- MB", "大小：-- MB")
            hintItem.title = localized("Open Finder and select files or folders", "打开 Finder 后再选择文件或文件夹")

        case .paths(let paths):
            let normalizedPaths = paths.sorted()
            guard normalizedPaths != currentPaths else { return }

            currentPaths = normalizedPaths
            currentWorkItem?.cancel()

            if normalizedPaths.isEmpty {
                updateDisplay(text: "-- MB", color: .systemGray)
                selectedItem.title = localized("Current: No selection", "当前：未选择")
                sizeItem.title = localized("Size: -- MB", "大小：-- MB")
                hintItem.title = localized("Select files or folders in Finder", "选择 Finder 里的文件或文件夹")
                return
            }

            updateDisplay(text: localized("Sizing", "计算中"), color: .systemBlue)
            selectedItem.title = selectionTitle(paths: normalizedPaths)
            sizeItem.title = localized("Size: calculating", "大小：计算中")
            hintItem.title = localized("Folders are calculated in the background", "文件夹会在后台计算合计体积")
            calculateSize(for: normalizedPaths)
        }
    }

    private func calculateSize(for paths: [String]) {
        var workItem: DispatchWorkItem?

        workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }

            let total = self.sizeComputer.totalSize(paths: paths) {
                workItem?.isCancelled ?? true
            }

            DispatchQueue.main.async { [weak self] in
                guard
                    let self,
                    !(workItem?.isCancelled ?? true),
                    self.currentPaths == paths,
                    let total
                else {
                    return
                }

                let text = self.formatMegabytes(total)
                self.updateDisplay(text: text, color: .systemBlue)
                self.sizeItem.title = self.localized("Size: \(text)", "大小：\(text)")
                self.hintItem.title = paths.count > 1
                    ? self.localized("Total for \(paths.count) items", "已合计 \(paths.count) 个项目")
                    : self.localized("Current item size loaded", "已读取当前项目体积")
            }
        }

        currentWorkItem = workItem
        if let workItem {
            sizeQueue.async(execute: workItem)
        }
    }

    private func updateDisplay(text: String, color: NSColor) {
        currentDisplayText = text
        currentDisplayColor = color
        renderCapsule(text: text, color: color)
        statusItem.button?.toolTip = "\(localized("Size Capsule", "体积胶囊"))\n\(text)"
    }

    private func updateMenuForCurrentState() {
        if currentPaths.isEmpty {
            selectedItem.title = localized("Current: No selection", "当前：未选择")
            sizeItem.title = localized("Size: -- MB", "大小：-- MB")
            hintItem.title = localized("Select files or folders in Finder", "选择 Finder 里的文件或文件夹")
            return
        }

        selectedItem.title = selectionTitle(paths: currentPaths)
        sizeItem.title = localized("Size: \(currentDisplayText)", "大小：\(currentDisplayText)")
    }

    private func selectionTitle(paths: [String]) -> String {
        if paths.count > 1 {
            return localized("Current: \(paths.count) items selected", "当前：已选择 \(paths.count) 个项目")
        }

        let name = URL(fileURLWithPath: paths[0]).lastPathComponent
        if name.count > 18 {
            return localized("Current: \(name.prefix(16))...", "当前：\(name.prefix(16))...")
        }
        return localized("Current: \(name)", "当前：\(name)")
    }

    private func formatMegabytes(_ bytes: UInt64) -> String {
        let megabytes = Double(bytes) / 1_048_576

        if megabytes < 0.05 {
            return "0MB"
        }
        if megabytes < 10 {
            return String(format: "%.1fMB", megabytes)
        }
        return "\(Int(megabytes.rounded()))MB"
    }

    private func renderCapsule(text: String, color: NSColor) {
        statusItem.button?.image = capsuleImage(text: text, color: color)
    }

    private func capsuleImage(text: String, color: NSColor) -> NSImage {
        let font = capsuleFont(size: 10.5)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let attributedText = NSAttributedString(string: text, attributes: attributes)
        let textSize = attributedText.size()

        let capsuleWidth = min(max(textSize.width + 12, 38), 78)
        let imageSize = NSSize(width: capsuleWidth + 4, height: 21)
        let image = NSImage(size: imageSize)
        image.isTemplate = false

        image.lockFocus()
        defer { image.unlockFocus() }

        let capsuleRect = NSRect(x: 2, y: 3, width: capsuleWidth, height: 15)
        let capsulePath = NSBezierPath(
            roundedRect: capsuleRect,
            xRadius: capsuleRect.height / 2,
            yRadius: capsuleRect.height / 2
        )

        NSGraphicsContext.current?.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -0.8)
        shadow.shadowBlurRadius = 1.5
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.set()
        color.withAlphaComponent(0.45).setFill()
        capsulePath.fill()
        NSGraphicsContext.current?.restoreGraphicsState()

        let gradient = NSGradient(colors: [
            color.withAlphaComponent(0.95),
            color.withAlphaComponent(0.62)
        ])
        gradient?.draw(in: capsulePath, angle: -90)

        NSGraphicsContext.current?.saveGraphicsState()
        capsulePath.addClip()

        let highlightRect = NSRect(
            x: capsuleRect.minX + 3,
            y: capsuleRect.midY + 1.5,
            width: capsuleRect.width - 6,
            height: 2.8
        )
        let highlightPath = NSBezierPath(
            roundedRect: highlightRect,
            xRadius: highlightRect.height / 2,
            yRadius: highlightRect.height / 2
        )
        NSColor.white.withAlphaComponent(0.34).setFill()
        highlightPath.fill()

        NSGraphicsContext.current?.restoreGraphicsState()

        color.withAlphaComponent(0.95).setStroke()
        capsulePath.lineWidth = 1.2
        capsulePath.stroke()

        let innerStroke = NSBezierPath(
            roundedRect: capsuleRect.insetBy(dx: 1, dy: 1),
            xRadius: (capsuleRect.height - 2) / 2,
            yRadius: (capsuleRect.height - 2) / 2
        )
        NSColor.white.withAlphaComponent(0.24).setStroke()
        innerStroke.lineWidth = 0.8
        innerStroke.stroke()

        let textShadow = NSShadow()
        textShadow.shadowOffset = NSSize(width: 0, height: -0.5)
        textShadow.shadowBlurRadius = 0.8
        textShadow.shadowColor = NSColor.black.withAlphaComponent(0.3)

        NSGraphicsContext.current?.saveGraphicsState()
        textShadow.set()
        let point = NSPoint(
            x: capsuleRect.midX - textSize.width / 2,
            y: capsuleRect.midY - textSize.height / 2 + 0.35
        )
        attributedText.draw(at: point)
        NSGraphicsContext.current?.restoreGraphicsState()

        return image
    }

    private func capsuleFont(size: CGFloat) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        guard
            let roundedDescriptor = base.fontDescriptor.withDesign(.rounded),
            let roundedFont = NSFont(descriptor: roundedDescriptor, size: size)
        else {
            return base
        }
        return roundedFont
    }

    private func localized(_ english: String, _ simplifiedChinese: String) -> String {
        currentLanguage == .english ? english : simplifiedChinese
    }

    func menuWillOpen(_ menu: NSMenu) {
        pollSelection()
    }

    @objc private func refreshNow() {
        currentPaths = []
        pollSelection()
    }

    @objc private func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func selectEnglish() {
        setLanguage(.english)
    }

    @objc private func selectSimplifiedChinese() {
        setLanguage(.simplifiedChinese)
    }

    private func setLanguage(_ language: AppLanguage) {
        guard currentLanguage != language else { return }
        currentLanguage = language
        UserDefaults.standard.set(language.rawValue, forKey: languageDefaultsKey)
        updateStaticText()
    }

    @objc private func quit() {
        currentWorkItem?.cancel()
        NSApp.terminate(nil)
    }
}

private let app = NSApplication.shared
private let delegate = AppDelegate()
app.delegate = delegate
app.run()
