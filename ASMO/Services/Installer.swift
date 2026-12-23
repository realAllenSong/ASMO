#if os(macOS)
import AppKit
import SwiftUI

/// Opened from somewhere that isn't an Applications folder (the disk image, Downloads, the Desktop): 逐日 is its own
/// installer. One small window: it puts itself in Applications, opens from there, and clears away what it was opened
/// from. On the disk image the double-click was the yes (its window says so) and it starts at once; elsewhere there is
/// one button.
/// Left where it was, macOS runs it from a hidden read-only copy (updates can't go in), and nobody
/// finds it again.
///
/// Runs before the planner's store opens, so the copy that installs never touches any data.
enum Installer {
    static func offerIfNeeded() {
        #if DEBUG
        // Debug builds live in DerivedData. ASMO_TEST_INSTALL=<folder> tries the whole thing into that folder.
        guard ProcessInfo.processInfo.environment["ASMO_TEST_INSTALL"] != nil else { return }
        #endif
        let running = Bundle.main.bundleURL
        guard needed(running) else { return }
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            app.appearance = NSAppearance(named: .darkAqua)
            let model = InstallModel(source: running)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 330),
                                  styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: InstallView(model: model))
            host.safeAreaRegions = []
            host.sizingOptions = []
            window.contentView = host
            window.center()
            let closed = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: nil) { _ in
                MainActor.assumeIsolated { app.stopModal() }
            }
            app.activate(ignoringOtherApps: true)
            app.runModal(for: window)
            NotificationCenter.default.removeObserver(closed)
            // Installed: the copy in Applications is opening. Closed without installing: nothing was started.
            exit(0)
        }
    }

    /// On the disk image, in Downloads or on the Desktop, or run by macOS from its hidden copy. Anywhere else (an
    /// Applications folder, a tools folder, a developer's build) is where someone chose to keep it: it just opens.
    static func needed(_ app: URL) -> Bool {
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["ASMO_TEST_INSTALL"] { return !InstallPlace.isInstalled(app.path, folders: [test]) }
        #endif
        return InstallPlace.isPassingThrough(app.path, home: NSHomeDirectory())
    }

    enum Problem: Error { case signature, copy(String), stillOpen }

    /// /Applications, or the person's own Applications folder on a Mac where they may not write there.
    static func folder() -> URL {
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["ASMO_TEST_INSTALL"] { return URL(fileURLWithPath: test, isDirectory: true) }
        #endif
        let shared = URL(fileURLWithPath: "/Applications", isDirectory: true)
        if FileManager.default.isWritableFile(atPath: shared.path) { return shared }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
    }

    /// Copies this app into place and opens it. The copy is made beside the target and checked before anything there
    /// is replaced; what it replaces goes to the Trash.
    static func install(from source: URL, inPlace: @escaping @MainActor () -> Void) async throws {
        let files = FileManager.default
        let folder = folder()
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent("ASMO.app", isDirectory: true)
        let fresh = folder.appendingPathComponent(".ASMO-installing-\(ProcessInfo.processInfo.processIdentifier).app", isDirectory: true)
        defer { try? files.removeItem(at: fresh) }

        // A newer one is installed already (an old download opened again): that one opens, nothing is put back.
        let mine = version(source)
        if files.fileExists(atPath: target.path), let there = version(target), let mine, there.compare(mine, options: .numeric) == .orderedDescending {
            await inPlace()
            await reopen(target, from: source)
            return
        }
        do {
            try await Task.detached(priority: .userInitiated) {
                try run("/usr/bin/ditto", [source.path, fresh.path])
            }.value
        } catch { throw Problem.copy(error.localizedDescription) }
        do {
            try await Task.detached(priority: .userInitiated) {
                try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh.path])
            }.value
        } catch { throw Problem.signature }

        // The installed one is open: it saves and quits first.
        let me = ProcessInfo.processInfo.processIdentifier
        let open = NSWorkspace.shared.runningApplications.filter {
            $0.processIdentifier != me && $0.bundleURL?.standardizedFileURL == target.standardizedFileURL
        }
        open.forEach { $0.terminate() }
        for _ in 0..<50 where open.contains(where: { !$0.isTerminated }) { try? await Task.sleep(for: .seconds(0.2)) }
        guard open.allSatisfy(\.isTerminated) else { throw Problem.stillOpen }

        do {
            if files.fileExists(atPath: target.path) { try files.trashItem(at: target, resultingItemURL: nil) }
            try files.moveItem(at: fresh, to: target)
        } catch { throw Problem.copy(error.localizedDescription) }
        // macOS has checked this very app (it is running) and its copy is intact: it opens without being asked again.
        try? await Task.detached { try run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target.path]) }.value
        await inPlace()
        await reopen(target, from: source)
    }

    private static func version(_ app: URL) -> String? {
        Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    /// Opens the installed one and stays until its window is there, so the screen never goes empty in between. Once
    /// this copy has quit, the disk image it came on is ejected; a copy left in Downloads goes to the Trash (two
    /// copies is how people end up opening the wrong one).
    @MainActor
    private static func reopen(_ target: URL, from source: URL) async {
        let how = NSWorkspace.OpenConfiguration()
        how.createsNewApplicationInstance = true
        #if DEBUG
        // A test's own home folder and store go along, so the copy it opens stays away from the real planner, and in the
        // background.
        let environment = ProcessInfo.processInfo.environment
        if environment["ASMO_TEST_INSTALL"] != nil {
            how.activates = false
            how.environment = environment.filter { ["CFFIXED_USER_HOME", "ASMO_TEST_STORE", "ASMO_TEST_FIRST"].contains($0.key) }
        }
        #endif
        let opened = try? await NSWorkspace.shared.openApplication(at: target, configuration: how)
        if let opened {
            for _ in 0..<120 where !opened.isTerminated && !hasWindow(opened.processIdentifier) { try? await Task.sleep(for: .seconds(0.05)) }
        }

        let original = original(of: source)
        var after = "while /bin/kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do /bin/sleep 0.1; done\n"
        if opened == nil { after += "/usr/bin/open -n \(quoted(target.path))\n" }
        if let volume = InstallPlace.volume(of: original.path) {
            after += "for i in 1 2 3 4 5; do /usr/bin/hdiutil detach \(quoted(volume)) -quiet && break; /bin/sleep 1; done\n"
        } else if InstallPlace.isDownload(original.path, home: NSHomeDirectory()) {
            try? FileManager.default.trashItem(at: original, resultingItemURL: nil)
        }
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/bash")
        shell.arguments = ["-c", after]
        try? shell.run()
    }

    /// Its main window is on the screen.
    private static func hasWindow(_ process: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == process, window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any] else { return false }
            return (bounds["Width"] as? Double ?? 0) > 600
        }
    }

    private static func quoted(_ path: String) -> String { "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// Where the app really is when macOS is running it from its hidden copy (App Translocation).
    fileprivate static func original(of app: URL) -> URL {
        guard app.path.contains("/AppTranslocation/"),
              let library = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY) else { return app }
        defer { dlclose(library) }
        guard let symbol = dlsym(library, "SecTranslocateCreateOriginalPathForURL") else { return app }
        typealias Original = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        let call = unsafeBitCast(symbol, to: Original.self)
        return (call(app as CFURL, nil)?.takeRetainedValue() as URL?) ?? app
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let said = Pipe()
        process.standardError = said
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        let text = said.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "ASMO.Installer", code: Int(process.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: String(decoding: text, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)])
        }
    }
}

@MainActor
private final class InstallModel: ObservableObject {
    enum Phase: Equatable { case ready, installing, done, failed(String) }
    @Published var phase: Phase = .ready
    let source: URL
    /// Opened on the disk image.
    let onDisk: Bool
    init(source: URL) {
        self.source = source
        onDisk = InstallPlace.volume(of: Installer.original(of: source).path) != nil
    }

    func install() {
        phase = .installing
        Task {
            do {
                try await Installer.install(from: source) { self.phase = .done }
                // 逐日 is up: this window fades from behind it.
                if let window = NSApp.modalWindow {
                    await NSAnimationContext.runAnimationGroup { step in
                        step.duration = 0.25
                        window.animator().alphaValue = 0
                    }
                }
                NSApp.stopModal()
            } catch Installer.Problem.stillOpen {
                phase = .failed(String(localized: "已经装好的逐日还开着。先退出它，再点一次。"))
            } catch Installer.Problem.signature {
                phase = .failed(String(localized: "这份下载不完整。请重新下载一次。"))
            } catch Installer.Problem.copy(let why) {
                phase = .failed(String(localized: "没能放进「应用程序」：\(why)"))
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}

private struct InstallView: View {
    @ObservedObject var model: InstallModel
    @Environment(\.colorScheme) private var scheme
    private var theme: PlannerTheme { PlannerTheme(dark: scheme == .dark) }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)).resizable().frame(width: 104, height: 104)
                .padding(.top, 34)
            Text(verbatim: AppLanguage.isEnglish ? "ASMO" : "逐日").font(.system(size: 24, weight: .semibold)).foregroundStyle(theme.ink).padding(.top, 10)
            Text(line).font(.system(size: 13)).foregroundStyle(failed ? .orange : theme.quiet)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6).padding(.horizontal, 34)
            Spacer(minLength: 0)
            Group {
                switch model.phase {
                case .ready, .failed:
                    Button { model.install() } label: {
                        Text(failed ? "再试一次" : "安装").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.onAccent).frame(width: 180, height: 38)
                            .background(theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain).keyboardShortcut(.defaultAction)
                case .installing: ProgressView().controlSize(.small)
                case .done:
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 26)).foregroundStyle(theme.accent)
                }
            }
            .frame(height: 38).padding(.bottom, 30)
        }
        .frame(width: 380, height: 330)
        .background(theme.paper)
        .onAppear { if model.onDisk { model.install() } }
    }

    private var failed: Bool { if case .failed = model.phase { true } else { false } }

    private var line: String {
        switch model.phase {
        case .ready: String(localized: "点一下就装好，然后自动打开。")
        case .installing: String(localized: "正在放进「应用程序」…")
        case .done: String(localized: "装好了，正在打开")
        case .failed(let why): why
        }
    }
}
#endif
