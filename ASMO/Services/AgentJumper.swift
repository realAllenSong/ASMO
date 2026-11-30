#if os(macOS)
import AppKit
import Darwin

/// Takes the person to a session where it lives, on their click: the Terminal or iTerm tab a live session runs in,
/// the app it runs in (the Claude app, VS Code, Cursor), or, when it no longer runs, a new terminal window in its
/// folder that resumes it. Nothing is typed into a running session and nothing is sent to an agent.
enum AgentJumper {
    /// What happened, for the notice bar (nil: nothing worth saying).
    @MainActor
    static func open(_ session: AgentSession) -> String? {
        let live = session.pid.flatMap { kill($0, 0) == 0 || errno == EPERM ? $0 : nil }
        let host = live.flatMap(hostApp)
        let iTerm = !NSRunningApplication.runningApplications(withBundleIdentifier: AgentJump.iTermID).isEmpty
        let jump = AgentJump.plan(session, host: host.map { ($0.bundleIdentifier ?? "", $0.processIdentifier) },
                                  tty: live.flatMap(tty), iTermRunning: iTerm)
        switch jump {
        case .tab, .resume:
            guard let script = jump.script else { return nil }
            run(script)
            if case .resume = jump { return String(localized: "在终端里接着这个会话") }
            return nil
        case .link(let url):
            NSWorkspace.shared.open(url)
            return nil
        case .app:
            host?.activate()
            // The app has no address for one session: the command that resumes it is copied, to find or reopen it.
            if let command = session.resumeCommand {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
                return String(localized: "已打开 \(host?.localizedName ?? session.clientName)，继续命令已复制")
            }
            return nil
        case .folder(let path):
            guard FileManager.default.fileExists(atPath: path) else { return String(localized: "找不到这个会话的文件夹") }
            NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
            return nil
        case .nothing:
            return String(localized: "这个会话没法从这里打开")
        }
    }

    /// The app the session lives in: the one its live process runs under, else what the source says.
    @MainActor
    static func place(_ session: AgentSession) -> AgentSession.Place {
        let live = session.pid.flatMap { kill($0, 0) == 0 || errno == EPERM ? $0 : nil }
        if let id = live.flatMap(hostApp)?.bundleIdentifier {
            let found = AgentSession.Place(bundleID: id)
            if found != .unknown { return found }
        }
        return session.place
    }

    /// The first app with a window above the process (a shell's Terminal, a helper's app).
    private static func hostApp(_ pid: Int32) -> NSRunningApplication? {
        var current = pid
        for _ in 0..<40 where current > 1 {
            if let app = NSRunningApplication(processIdentifier: current), app.activationPolicy == .regular { return app }
            guard let info = bsdInfo(current) else { return nil }
            current = Int32(info.pbi_ppid)
        }
        return nil
    }

    /// The process's terminal device ("/dev/ttys012"), when it has one.
    private static func tty(_ pid: Int32) -> String? {
        guard let info = bsdInfo(pid), info.e_tdev != UInt32.max, let name = devname(dev_t(info.e_tdev), S_IFCHR) else { return nil }
        return "/dev/" + String(cString: name)
    }

    private static func bsdInfo(_ pid: Int32) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    /// Off the main thread: the first time, macOS asks the person whether 逐日 may control the terminal.
    private static func run(_ script: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
            process.waitUntilExit()
        }
    }
}
#endif
