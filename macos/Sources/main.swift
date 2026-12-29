import Cocoa

// MARK: - Archive Engine

struct ArchiveEntry {
    let path: String
    let size: Int64
    let isDir: Bool
}

enum ArchiveError: LocalizedError {
    case passwordRequired
    case wrongPassword
    case commandFailed(String)
    case unsupportedFormat(String)

    var errorDescription: String? {
        switch self {
        case .passwordRequired: return "该压缩包已加密，请输入密码"
        case .wrongPassword: return "密码错误，请重新输入"
        case .commandFailed(let msg): return msg
        case .unsupportedFormat(let ext): return "暂不支持该格式：.\(ext)"
        }
    }
}

final class ArchiveEngine {
    static let archiveExtensions: Set<String> = [
        "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "tbz", "tbz2",
        "xz", "txz", "zst", "tzst", "iso", "cab", "lzma", "cpio", "ar", "cbz", "cbr"
    ]

    static var sevenZipPath: String? {
        let candidates = ["/opt/homebrew/bin/7zz", "/usr/local/bin/7zz", "/opt/homebrew/bin/7z", "/usr/local/bin/7z"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var unarPath: String? {
        let candidates = ["/opt/homebrew/bin/unar", "/usr/local/bin/unar"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func isArchive(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return false
        }
        let lower = url.lastPathComponent.lowercased()
        if lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tar.bz2") || lower.hasSuffix(".tar.xz") || lower.hasSuffix(".tar.zst") {
            return true
        }
        return archiveExtensions.contains(url.pathExtension.lowercased())
    }

    static func isTarCompound(_ url: URL) -> Bool {
        let lower = url.lastPathComponent.lowercased()
        return lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tgz") ||
               lower.hasSuffix(".tar.bz2") || lower.hasSuffix(".tbz2") || lower.hasSuffix(".tbz") ||
               lower.hasSuffix(".tar.xz") || lower.hasSuffix(".txz") ||
               lower.hasSuffix(".tar.zst") || lower.hasSuffix(".tzst") ||
               lower.hasSuffix(".tar")
    }

    static func strippedBaseName(for url: URL) -> String {
        let name = url.lastPathComponent
        let lower = name.lowercased()
        for suffix in [".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst"] {
            if lower.hasSuffix(suffix) {
                return String(name.dropLast(suffix.count))
            }
        }
        let stem = url.deletingPathExtension().lastPathComponent
        return stem.isEmpty ? "解压结果" : stem
    }

    static func runProcess(_ executable: String, args: [String], cwd: URL? = nil) -> (Int32, String, String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        if let cwd = cwd { proc.currentDirectoryURL = cwd }
        var env = ProcessInfo.processInfo.environment
        env["LC_ALL"] = "en_US.UTF-8"
        env["LANG"] = "en_US.UTF-8"
        proc.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        let outStr = String(data: outData, encoding: .utf8) ?? String(data: outData, encoding: .ascii) ?? ""
        let errStr = String(data: errData, encoding: .utf8) ?? String(data: errData, encoding: .ascii) ?? ""
        return (proc.terminationStatus, outStr, errStr)
    }

    static func listContents(of url: URL, password: String? = nil) throws -> [ArchiveEntry] {
        if isTarCompound(url) {
            let (code, out, err) = runProcess("/usr/bin/bsdtar", args: ["-tvf", url.path])
            if code != 0 {
                throw ArchiveError.commandFailed(err.isEmpty ? "无法读取压缩包内容" : err.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            var entries: [ArchiveEntry] = []
            for line in out.components(separatedBy: "\n") where !line.isEmpty {
                let parts = line.split(maxSplits: 8, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
                if parts.count >= 9 {
                    let isDir = parts[0].hasPrefix("d")
                    let size = Int64(parts[4]) ?? 0
                    let path = String(parts[8])
                    if !path.hasPrefix("__MACOSX") && !path.hasSuffix(".DS_Store") {
                        entries.append(ArchiveEntry(path: path, size: size, isDir: isDir))
                    }
                }
            }
            return entries
        }

        if let sz = sevenZipPath {
            var args = ["l", "-slt", "-ba"]
            if let pw = password {
                args.append("-p\(pw)")
            } else {
                args.append("-p")
            }
            args.append(url.path)
            let (code, out, err) = runProcess(sz, args: args)
            let combined = (out + "\n" + err).lowercased()
            if code != 0 {
                if combined.contains("wrong password") || combined.contains("can not open encrypted archive") {
                    throw password == nil ? ArchiveError.passwordRequired : ArchiveError.wrongPassword
                }
            }
            var entries: [ArchiveEntry] = []
            var curPath: String?
            var curSize: Int64 = 0
            var curIsDir = false
            for raw in out.components(separatedBy: "\n") {
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if line.isEmpty {
                    if let p = curPath, !p.hasPrefix("__MACOSX"), !p.hasSuffix(".DS_Store") {
                        entries.append(ArchiveEntry(path: p, size: curSize, isDir: curIsDir))
                    }
                    curPath = nil; curSize = 0; curIsDir = false
                    continue
                }
                if line.hasPrefix("Path = ") {
                    curPath = String(line.dropFirst(7))
                } else if line.hasPrefix("Size = ") {
                    curSize = Int64(line.dropFirst(7)) ?? 0
                } else if line.hasPrefix("Folder = ") {
                    curIsDir = (line == "Folder = +")
                } else if line.hasPrefix("Attributes = ") && line.contains("D") {
                    curIsDir = true
                }
            }
            if let p = curPath, !p.hasPrefix("__MACOSX"), !p.hasSuffix(".DS_Store") {
                entries.append(ArchiveEntry(path: p, size: curSize, isDir: curIsDir))
            }
            if !entries.isEmpty { return entries }
        }

        // Fallback to bsdtar
        let (code, out, err) = runProcess("/usr/bin/bsdtar", args: ["-tf", url.path])
        if code != 0 {
            throw ArchiveError.commandFailed(err.isEmpty ? "无法读取压缩包内容" : err)
        }
        return out.components(separatedBy: "\n")
            .filter { !$0.isEmpty && !$0.hasPrefix("__MACOSX") && !$0.hasSuffix(".DS_Store") }
            .map { ArchiveEntry(path: $0, size: 0, isDir: $0.hasSuffix("/")) }
    }

    static func uniqueURL(in dir: URL, preferredName: String) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(preferredName)
        if !fm.fileExists(atPath: candidate.path) { return candidate }
        let ext = (preferredName as NSString).pathExtension
        let stem = (preferredName as NSString).deletingPathExtension
        var idx = 2
        while fm.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(stem) (\(idx))" : "\(stem) (\(idx)).\(ext)"
            candidate = dir.appendingPathComponent(nextName)
            idx += 1
        }
        return candidate
    }

    static func extract(archiveURL: URL, toParentDir parentDir: URL, password: String? = nil) throws -> URL {
        let fm = FileManager.default
        let tmpDir = parentDir.appendingPathComponent(".liteunzip_tmp_\(UUID().uuidString.prefix(8))")
        try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        var succeeded = false
        defer {
            if !succeeded {
                try? fm.removeItem(at: tmpDir)
            }
        }

        let ext = archiveURL.pathExtension.lowercased()

        if isTarCompound(archiveURL) {
            let (code, _, err) = runProcess("/usr/bin/bsdtar", args: ["-xf", archiveURL.path, "-C", tmpDir.path])
            if code != 0 {
                throw ArchiveError.commandFailed(err.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        } else if ext == "rar" || ext == "cbr" {
            // 7zz open-source build lacks proprietary RAR codec; prefer unar, fallback to bsdtar
            if let unar = unarPath {
                var args = ["-force-overwrite", "-no-directory", "-output-directory", tmpDir.path]
                if let pw = password {
                    args.append(contentsOf: ["-password", pw])
                } else {
                    args.append(contentsOf: ["-password", ""])
                }
                args.append(archiveURL.path)
                let (code, out, err) = runProcess(unar, args: args)
                let combined = (out + "\n" + err).lowercased()
                if code != 0 {
                    if combined.contains("password") || combined.contains("encrypted") || combined.contains("decryption") {
                        throw password == nil ? ArchiveError.passwordRequired : ArchiveError.wrongPassword
                    }
                    // Fallback to bsdtar
                    let (bCode, _, bErr) = runProcess("/usr/bin/bsdtar", args: ["-xf", archiveURL.path, "-C", tmpDir.path])
                    if bCode != 0 {
                        let msg = err.trimmingCharacters(in: .whitespacesAndNewlines)
                        throw ArchiveError.commandFailed(msg.isEmpty ? bErr : msg)
                    }
                }
            } else {
                let (code, _, err) = runProcess("/usr/bin/bsdtar", args: ["-xf", archiveURL.path, "-C", tmpDir.path])
                if code != 0 {
                    let low = err.lowercased()
                    if low.contains("passphrase") || low.contains("encrypted") || low.contains("password") {
                        throw ArchiveError.passwordRequired
                    }
                    throw ArchiveError.commandFailed(err.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        } else if let sz = sevenZipPath {
            var args = ["x", "-y", "-o\(tmpDir.path)"]
            if let pw = password {
                args.append("-p\(pw)")
            } else {
                args.append("-p")
            }
            args.append(archiveURL.path)
            let (code, out, err) = runProcess(sz, args: args)
            let combined = (out + "\n" + err).lowercased()
            if code != 0 {
                if combined.contains("wrong password") || combined.contains("can not open encrypted archive") || combined.contains("encrypted") {
                    throw password == nil ? ArchiveError.passwordRequired : ArchiveError.wrongPassword
                }
                // Fallback to unar / ditto / bsdtar on unsupported method
                if let unar = unarPath {
                    var uArgs = ["-force-overwrite", "-no-directory", "-output-directory", tmpDir.path]
                    if let pw = password { uArgs.append(contentsOf: ["-password", pw]) }
                    uArgs.append(archiveURL.path)
                    let (uCode, _, _) = runProcess(unar, args: uArgs)
                    if uCode == 0 {
                        // ok
                    } else if ext == "zip" && password == nil {
                        let (dCode, _, dErr) = runProcess("/usr/bin/ditto", args: ["-x", "-k", archiveURL.path, tmpDir.path])
                        if dCode != 0 { throw ArchiveError.commandFailed(dErr.isEmpty ? err : dErr) }
                    } else {
                        let msg = err.trimmingCharacters(in: .whitespacesAndNewlines)
                        throw ArchiveError.commandFailed(msg.isEmpty ? "解压失败（错误码 \(code)）" : msg)
                    }
                } else if ext == "zip" && password == nil {
                    let (dCode, _, dErr) = runProcess("/usr/bin/ditto", args: ["-x", "-k", archiveURL.path, tmpDir.path])
                    if dCode != 0 {
                        throw ArchiveError.commandFailed(dErr.isEmpty ? err : dErr)
                    }
                } else {
                    let (bCode, _, _) = runProcess("/usr/bin/bsdtar", args: ["-xf", archiveURL.path, "-C", tmpDir.path])
                    if bCode != 0 {
                        let msg = err.trimmingCharacters(in: .whitespacesAndNewlines)
                        throw ArchiveError.commandFailed(msg.isEmpty ? "解压失败（错误码 \(code)）" : msg)
                    }
                }
            }
        } else if ext == "zip" && password == nil {
            let (code, _, err) = runProcess("/usr/bin/ditto", args: ["-x", "-k", archiveURL.path, tmpDir.path])
            if code != 0 {
                throw ArchiveError.commandFailed(err.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        } else {
            let (code, _, err) = runProcess("/usr/bin/bsdtar", args: ["-xf", archiveURL.path, "-C", tmpDir.path])
            if code != 0 {
                let low = err.lowercased()
                if low.contains("passphrase") || low.contains("encrypted") || low.contains("password") {
                    throw ArchiveError.passwordRequired
                }
                throw ArchiveError.commandFailed(err.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        // Remove __MACOSX junk if present
        let macosxJunk = tmpDir.appendingPathComponent("__MACOSX")
        if fm.fileExists(atPath: macosxJunk.path) {
            try? fm.removeItem(at: macosxJunk)
        }

        // Smart unwrap: single top-level item vs multiple items
        let items = try fm.contentsOfDirectory(at: tmpDir, includingPropertiesForKeys: nil, options: [])
            .filter { $0.lastPathComponent != ".DS_Store" && $0.lastPathComponent != "__MACOSX" }

        let finalURL: URL
        if items.count == 1 {
            let onlyItem = items[0]
            finalURL = uniqueURL(in: parentDir, preferredName: onlyItem.lastPathComponent)
            try fm.moveItem(at: onlyItem, to: finalURL)
            try? fm.removeItem(at: tmpDir)
        } else {
            let folderName = strippedBaseName(for: archiveURL)
            finalURL = uniqueURL(in: parentDir, preferredName: folderName)
            try fm.moveItem(at: tmpDir, to: finalURL)
        }

        succeeded = true
        return finalURL
    }

    static func compress(urls: [URL], format: String, password: String? = nil) throws -> URL {
        guard let first = urls.first else {
            throw ArchiveError.commandFailed("没有可压缩的文件")
        }
        let parentDir = first.deletingLastPathComponent()
        let baseName: String
        if urls.count == 1 {
            baseName = first.deletingPathExtension().lastPathComponent.isEmpty ? first.lastPathComponent : first.deletingPathExtension().lastPathComponent
        } else {
            baseName = "归档"
        }
        let outURL = uniqueURL(in: parentDir, preferredName: "\(baseName).\(format)")
        let relNames = urls.map { $0.lastPathComponent }

        if let sz = sevenZipPath {
            var args = ["a"]
            if format == "zip" {
                args.append("-tzip")
            } else if format == "7z" {
                args.append("-t7z")
                args.append("-mhe=on")
            }
            if let pw = password, !pw.isEmpty {
                args.append("-p\(pw)")
            }
            args.append(contentsOf: ["-xr!.DS_Store", "-xr!__MACOSX", outURL.path])
            args.append(contentsOf: relNames)
            let (code, _, err) = runProcess(sz, args: args, cwd: parentDir)
            if code != 0 {
                throw ArchiveError.commandFailed(err.isEmpty ? "压缩失败（错误码 \(code)）" : err)
            }
            return outURL
        }

        // Fallback to /usr/bin/zip
        var args = ["-r", "-q"]
        if let pw = password, !pw.isEmpty {
            args.append(contentsOf: ["-P", pw])
        }
        args.append(outURL.path)
        args.append(contentsOf: relNames)
        args.append(contentsOf: ["-x", "*.DS_Store", "__MACOSX/*"])
        let (code, _, err) = runProcess("/usr/bin/zip", args: args, cwd: parentDir)
        if code != 0 {
            throw ArchiveError.commandFailed(err.isEmpty ? "压缩失败（错误码 \(code)）" : err)
        }
        return outURL
    }
}

// MARK: - Drop Zone View

final class DropZoneView: NSView {
    var onDropURLs: (([URL]) -> Void)?
    private var isDragging = false {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let rect = bounds.insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)

        if isDragging {
            NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
            path.fill()
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = 2.5
        } else {
            NSColor.labelColor.withAlphaComponent(0.035).setFill()
            path.fill()
            NSColor.separatorColor.withAlphaComponent(0.7).setStroke()
            path.lineWidth = 1.5
            let dash: [CGFloat] = [6, 5]
            path.setLineDash(dash, count: 2, phase: 0)
        }
        path.stroke()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        isDragging = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDragging = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDragging = false
        guard let items = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !items.isEmpty else { return false }
        onDropURLs?(items)
        return true
    }
}

// MARK: - Main Window Controller

final class MainWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private let dropZone = DropZoneView()
    private let dropTitle = NSTextField(labelWithString: "拖入压缩包直接解压，或拖入文件一键压缩")
    private let dropSubtitle = NSTextField(labelWithString: "支持 ZIP · RAR · 7Z · TAR.GZ · XZ · ISO · 加密包")
    private let autoExtractCheckbox = NSButton(checkboxWithTitle: "打开/拖入压缩包时自动解压", target: nil, action: nil)

    private let statusLabel = NSTextField(labelWithString: "就绪")
    private let progress = NSProgressIndicator()
    private let revealButton = NSButton(title: "在访达中显示", target: nil, action: nil)
    private let extractHereButton = NSButton(title: "解压到原目录", target: nil, action: nil)
    private let extractToButton = NSButton(title: "解压到...", target: nil, action: nil)

    private let tableView = NSTableView()
    private let scrollView = NSScrollView()

    private var entries: [ArchiveEntry] = []
    private var currentArchiveURL: URL?
    private var lastOutputURL: URL?
    private var isBusy = false

    private let defaultsAutoKey = "LiteUnzipAutoExtract"

    init() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 470),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "轻压 LiteUnzip"
        win.titlebarAppearsTransparent = true
        win.minSize = NSSize(width: 480, height: 380)
        win.center()
        super.init(window: win)
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        let bg = NSVisualEffectView()
        bg.material = .underWindowBackground
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(bg)
        NSLayoutConstraint.activate([
            bg.topAnchor.constraint(equalTo: contentView.topAnchor),
            bg.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            bg.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            bg.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])

        // Top action bar
        let openBtn = makePillButton(title: "打开压缩包", symbol: "doc.zipper", action: #selector(pickArchiveToOpen))
        let compressBtn = makePillButton(title: "压缩文件", symbol: "archivebox", action: #selector(pickFilesToCompress))

        if UserDefaults.standard.object(forKey: defaultsAutoKey) == nil {
            UserDefaults.standard.set(true, forKey: defaultsAutoKey)
        }
        autoExtractCheckbox.state = UserDefaults.standard.bool(forKey: defaultsAutoKey) ? .on : .off
        autoExtractCheckbox.target = self
        autoExtractCheckbox.action = #selector(toggleAutoExtract)
        autoExtractCheckbox.font = .systemFont(ofSize: 12)

        let topBar = NSStackView(views: [openBtn, compressBtn, NSView(), autoExtractCheckbox])
        topBar.orientation = .horizontal
        topBar.spacing = 10
        topBar.translatesAutoresizingMaskIntoConstraints = false

        // Drop zone
        dropZone.translatesAutoresizingMaskIntoConstraints = false
        dropZone.onDropURLs = { [weak self] urls in
            self?.handleIncomingURLs(urls, fromOpenEvent: false)
        }

        let iconView = NSImageView()
        if let sym = NSImage(systemSymbolName: "arrow.down.doc", accessibilityDescription: nil) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 30, weight: .regular)
            iconView.image = sym.withSymbolConfiguration(cfg)
            iconView.contentTintColor = .controlAccentColor
        }
        dropTitle.font = .systemFont(ofSize: 14, weight: .semibold)
        dropTitle.alignment = .center
        dropSubtitle.font = .systemFont(ofSize: 11.5)
        dropSubtitle.textColor = .secondaryLabelColor
        dropSubtitle.alignment = .center

        let dropStack = NSStackView(views: [iconView, dropTitle, dropSubtitle])
        dropStack.orientation = .vertical
        dropStack.alignment = .centerX
        dropStack.spacing = 6
        dropStack.translatesAutoresizingMaskIntoConstraints = false
        dropZone.addSubview(dropStack)
        NSLayoutConstraint.activate([
            dropStack.centerXAnchor.constraint(equalTo: dropZone.centerXAnchor),
            dropStack.centerYAnchor.constraint(equalTo: dropZone.centerYAnchor),
        ])

        // Preview table
        let colName = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        colName.title = "压缩包内容预览"
        colName.width = 410
        let colSize = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("size"))
        colSize.title = "大小"
        colSize.width = 100
        tableView.addTableColumn(colName)
        tableView.addTableColumn(colSize)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.rowHeight = 22
        tableView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.borderType = .bezelBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        // Bottom bar
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        progress.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingMiddle

        extractHereButton.bezelStyle = .rounded
        extractHereButton.target = self
        extractHereButton.action = #selector(extractCurrentHere)
        extractHereButton.isHidden = true

        extractToButton.bezelStyle = .rounded
        extractToButton.target = self
        extractToButton.action = #selector(extractCurrentToFolder)
        extractToButton.isHidden = true

        revealButton.bezelStyle = .rounded
        revealButton.target = self
        revealButton.action = #selector(revealLastOutput)
        revealButton.isHidden = true

        let bottomBar = NSStackView(views: [progress, statusLabel, NSView(), extractHereButton, extractToButton, revealButton])
        bottomBar.orientation = .horizontal
        bottomBar.spacing = 8
        bottomBar.translatesAutoresizingMaskIntoConstraints = false

        bg.addSubview(topBar)
        bg.addSubview(dropZone)
        bg.addSubview(scrollView)
        bg.addSubview(bottomBar)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: bg.topAnchor, constant: 38),
            topBar.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 18),
            topBar.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -18),

            dropZone.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 14),
            dropZone.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 18),
            dropZone.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -18),
            dropZone.heightAnchor.constraint(equalToConstant: 120),

            scrollView.topAnchor.constraint(equalTo: dropZone.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 18),
            scrollView.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -18),
            scrollView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor, constant: -12),

            bottomBar.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 18),
            bottomBar.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -18),
            bottomBar.bottomAnchor.constraint(equalTo: bg.bottomAnchor, constant: -14),
            bottomBar.heightAnchor.constraint(equalToConstant: 26),
        ])

        let engineText = ArchiveEngine.sevenZipPath != nil ? "7zz + bsdtar 引擎就绪" : "bsdtar + ditto 引擎就绪"
        statusLabel.stringValue = engineText
    }

    private func makePillButton(title: String, symbol: String, action: Selector) -> NSButton {
        let btn = NSButton(title: title, target: self, action: action)
        btn.bezelStyle = .rounded
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        btn.imagePosition = .imageLeading
        return btn
    }

    @objc private func toggleAutoExtract() {
        UserDefaults.standard.set(autoExtractCheckbox.state == .on, forKey: defaultsAutoKey)
    }

    @objc private func pickArchiveToOpen() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.message = "选择要解压或预览的压缩包"
        if panel.runModal() == .OK {
            handleIncomingURLs(panel.urls, fromOpenEvent: false)
        }
    }

    @objc private func pickFilesToCompress() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "选择要压缩的文件或文件夹"
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            promptCompress(urls: panel.urls)
        }
    }

    @objc private func extractCurrentHere() {
        guard let url = currentArchiveURL else { return }
        runExtract(archiveURL: url, toDir: url.deletingLastPathComponent(), password: nil)
    }

    @objc private func extractCurrentToFolder() {
        guard let url = currentArchiveURL else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "解压到这里"
        if panel.runModal() == .OK, let dir = panel.url {
            runExtract(archiveURL: url, toDir: dir, password: nil)
        }
    }

    @objc private func revealLastOutput() {
        guard let url = lastOutputURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func handleIncomingURLs(_ urls: [URL], fromOpenEvent: Bool) {
        guard !urls.isEmpty else { return }
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)

        let archives = urls.filter { ArchiveEngine.isArchive($0) }
        if archives.count == urls.count {
            // All archives
            let autoExtract = UserDefaults.standard.bool(forKey: defaultsAutoKey)
            if archives.count == 1 {
                let archive = archives[0]
                currentArchiveURL = archive
                extractHereButton.isHidden = false
                extractToButton.isHidden = false
                loadPreview(for: archive, password: nil)
                if autoExtract {
                    runExtract(archiveURL: archive, toDir: archive.deletingLastPathComponent(), password: nil)
                }
            } else {
                // Batch extract multiple archives
                runBatchExtract(archives: archives)
            }
        } else {
            // Compress normal files/folders
            promptCompress(urls: urls)
        }
    }

    private func setBusy(_ busy: Bool, message: String) {
        isBusy = busy
        statusLabel.stringValue = message
        if busy {
            progress.startAnimation(nil)
        } else {
            progress.stopAnimation(nil)
        }
    }

    private func loadPreview(for url: URL, password: String?) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let list = try ArchiveEngine.listContents(of: url, password: password)
                DispatchQueue.main.async {
                    self?.entries = list
                    self?.tableView.reloadData()
                    if self?.isBusy == false {
                        self?.statusLabel.stringValue = "\(url.lastPathComponent)（共 \(list.count) 项）"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.entries = []
                    self?.tableView.reloadData()
                }
            }
        }
    }

    private func runExtract(archiveURL: URL, toDir: URL, password: String?) {
        setBusy(true, message: "正在解压 \(archiveURL.lastPathComponent)…")
        revealButton.isHidden = true

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let outURL = try ArchiveEngine.extract(archiveURL: archiveURL, toParentDir: toDir, password: password)
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.lastOutputURL = outURL
                    self.revealButton.isHidden = false
                    self.setBusy(false, message: "解压完成 → \(outURL.lastPathComponent)")
                    if self.entries.isEmpty {
                        self.loadPreview(for: archiveURL, password: password)
                    }
                }
            } catch ArchiveError.passwordRequired {
                DispatchQueue.main.async {
                    self?.setBusy(false, message: "需要密码才能解压")
                    self?.askPassword(for: archiveURL, toDir: toDir, retry: false)
                }
            } catch ArchiveError.wrongPassword {
                DispatchQueue.main.async {
                    self?.setBusy(false, message: "密码错误")
                    self?.askPassword(for: archiveURL, toDir: toDir, retry: true)
                }
            } catch {
                DispatchQueue.main.async {
                    self?.setBusy(false, message: "解压失败：\(error.localizedDescription)")
                    self?.showError(title: "解压失败", message: error.localizedDescription)
                }
            }
        }
    }

    private func runBatchExtract(archives: [URL]) {
        setBusy(true, message: "正在批量解压 \(archives.count) 个压缩包…")
        revealButton.isHidden = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var lastOut: URL?
            var errors: [String] = []
            for (idx, url) in archives.enumerated() {
                DispatchQueue.main.async {
                    self?.statusLabel.stringValue = "正在解压 (\(idx + 1)/\(archives.count))：\(url.lastPathComponent)"
                }
                do {
                    lastOut = try ArchiveEngine.extract(archiveURL: url, toParentDir: url.deletingLastPathComponent(), password: nil)
                } catch {
                    errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.lastOutputURL = lastOut
                self.revealButton.isHidden = (lastOut == nil)
                if errors.isEmpty {
                    self.setBusy(false, message: "批量解压完成（共 \(archives.count) 个）")
                } else {
                    self.setBusy(false, message: "完成，但有 \(errors.count) 个失败")
                    self.showError(title: "部分解压失败", message: errors.joined(separator: "\n"))
                }
            }
        }
    }

    private func askPassword(for archiveURL: URL, toDir: URL, retry: Bool) {
        let alert = NSAlert()
        alert.messageText = retry ? "密码错误，请重试" : "输入解压密码"
        alert.informativeText = archiveURL.lastPathComponent
        alert.addButton(withTitle: "解压")
        alert.addButton(withTitle: "取消")
        let input = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        input.placeholderString = "输入密码"
        alert.accessoryView = input
        alert.window.initialFirstResponder = input
        if alert.runModal() == .alertFirstButtonReturn {
            runExtract(archiveURL: archiveURL, toDir: toDir, password: input.stringValue)
        }
    }

    private func promptCompress(urls: [URL]) {
        let alert = NSAlert()
        alert.messageText = "压缩 \(urls.count) 个项目"
        alert.informativeText = "自动排除 .DS_Store 与 __MACOSX，发给 Windows 同样干净。"
        alert.addButton(withTitle: "开始压缩")
        alert.addButton(withTitle: "取消")

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 64))
        let fmtLabel = NSTextField(labelWithString: "格式：")
        fmtLabel.frame = NSRect(x: 0, y: 38, width: 48, height: 20)
        let seg = NSSegmentedControl(labels: ArchiveEngine.sevenZipPath != nil ? ["ZIP", "7Z"] : ["ZIP"], trackingMode: .selectOne, target: nil, action: nil)
        seg.selectedSegment = 0
        seg.frame = NSRect(x: 52, y: 36, width: 130, height: 24)

        let pwLabel = NSTextField(labelWithString: "密码：")
        pwLabel.frame = NSRect(x: 0, y: 6, width: 48, height: 20)
        let pwField = NSSecureTextField(frame: NSRect(x: 52, y: 4, width: 220, height: 24))
        pwField.placeholderString = "留空则不加密"

        container.addSubview(fmtLabel)
        container.addSubview(seg)
        container.addSubview(pwLabel)
        container.addSubview(pwField)
        alert.accessoryView = container

        if alert.runModal() == .alertFirstButtonReturn {
            let format = (seg.selectedSegment == 1) ? "7z" : "zip"
            let pw = pwField.stringValue.isEmpty ? nil : pwField.stringValue
            setBusy(true, message: "正在压缩为 .\(format)…")
            revealButton.isHidden = true
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                do {
                    let outURL = try ArchiveEngine.compress(urls: urls, format: format, password: pw)
                    let size = (try? outURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    let sizeStr = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
                    DispatchQueue.main.async {
                        self?.lastOutputURL = outURL
                        self?.revealButton.isHidden = false
                        self?.setBusy(false, message: "压缩完成 → \(outURL.lastPathComponent)（\(sizeStr)）")
                    }
                } catch {
                    DispatchQueue.main.async {
                        self?.setBusy(false, message: "压缩失败：\(error.localizedDescription)")
                        self?.showError(title: "压缩失败", message: error.localizedDescription)
                    }
                }
            }
        }
    }

    private func showError(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }

    // MARK: - TableView

    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = entries[row]
        let id = tableColumn?.identifier ?? NSUserInterfaceItemIdentifier("cell")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? {
            let c = NSTableCellView()
            c.identifier = id
            let tf = NSTextField(labelWithString: "")
            tf.lineBreakMode = .byTruncatingMiddle
            tf.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            tf.translatesAutoresizingMaskIntoConstraints = false
            c.addSubview(tf)
            c.textField = tf
            NSLayoutConstraint.activate([
                tf.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 4),
                tf.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -4),
                tf.centerYAnchor.constraint(equalTo: c.centerYAnchor),
            ])
            return c
        }()

        if id.rawValue == "name" {
            cell.textField?.stringValue = (entry.isDir ? "📁 " : "📄 ") + entry.path
        } else {
            cell.textField?.alignment = .right
            cell.textField?.textColor = .secondaryLabelColor
            cell.textField?.stringValue = entry.isDir ? "—" : ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)
        }
        return cell
    }
}

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    let windowController = MainWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        windowController.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        windowController.handleIncomingURLs(urls, fromOpenEvent: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { windowController.showWindow(nil) }
        return true
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 轻压 LiteUnzip", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 轻压", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "退出 轻压", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let fileItem = NSMenuItem()
        mainMenu.addItem(fileItem)
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu

        NSApp.mainMenu = mainMenu
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
