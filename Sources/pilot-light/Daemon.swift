import CoreGraphics
import Foundation
import PilotLightCore

/// What the LaunchAgent runs: once a second it looks at the displays and the power source, and lights the
/// flame or puts it out, as `Policy` says.
@MainActor
final class Daemon {
    private let flame = Flame()
    private var report: AgentReport?
    private var timer: DispatchSourceTimer?

    /// The file this was started from, as found through the path launchd ran (a symlink, under
    /// Homebrew), so a binary replaced by an upgrade can be noticed.
    private let startedFrom = Bundle.main.executablePath.flatMap(FileID.init(path:))
    private var missingSince: UInt64?
    /// How long the path can be missing before it counts as uninstalled. An upgrade puts the new
    /// binary in place within a second or two.
    private static let uninstalledAfter: UInt64 = 30 * NSEC_PER_SEC
    private let timestamp: DateFormatter = {
        let formatter = DateFormatter()
        // Or the year and the digits are those of the user's calendar and language.
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    func run() -> Never {
        log("started (pid \(getpid()), \(Bundle.main.executablePath ?? "?"))")
        // Without one of these a process keeps seeing the displays that were there as it started.
        CGDisplayRegisterReconfigurationCallback({ _, _, _ in }, nil)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .seconds(1), leeway: .milliseconds(100))
        timer.setEventHandler { MainActor.assumeIsolated { self.check() } }
        timer.resume()
        self.timer = timer
        CFRunLoopRun()
        exit(0)
    }

    private func check() {
        uninstallIfDeleted()
        restartIfReplaced()
        let decision = Policy.decide(Conditions(displays: Display.connected(), onACPower: Power.isOnAC, isAway: Screen.isAway))
        tell(decision, problem: apply(decision))
    }

    /// Returns why it can't be lit, if it can't. It tries again with the next check.
    private func apply(_ decision: Decision) -> String? {
        guard case .lit = decision else {
            flame.putOut()
            return nil
        }
        do {
            // Every time, in case it went out.
            try flame.light()
            return nil
        } catch {
            return "\(error)"
        }
    }

    private func tell(_ decision: Decision, problem: String?) {
        let report = AgentReport(pid: getpid(), decision: decision, problem: problem)
        guard report != self.report else { return }
        if decision != self.report?.decision { log(describe(decision)) }
        if problem != self.report?.problem {
            // Going out ends a problem, too, but that's not to say that it works.
            if let problem { log("problem: \(problem)") } else if case .lit = decision { log("it works again") }
        }
        self.report = report
        // One run by hand has its output to read, and would hide what the real agent says.
        guard getppid() == 1 else { return }
        do { try report.save() } catch { log("couldn't save \(AgentReport.url.path): \(error)") }
    }

    /// `brew upgrade` (or `make install`) puts a new binary where launchd runs this one from. Exit,
    /// and launchd's KeepAlive starts the new one, rather than running old code until next login.
    private func restartIfReplaced() {
        guard let startedFrom, let path = Bundle.main.executablePath,
              let current = FileID(path: path), current != startedFrom else { return }
        log("\(path) has been replaced; exiting to be restarted onto it")
        exit(0)
    }

    /// The binary going missing is either an upgrade, which `restartIfReplaced` follows, or an
    /// uninstall: `brew uninstall`, or deleting it. Then this cleans up after itself, rather than
    /// have launchd keep trying to start a binary that isn't there.
    private func uninstallIfDeleted() {
        guard let path = Bundle.main.executablePath else { return }
        guard FileID(path: path) == nil else {
            if missingSince != nil { log("\(path) is back") }
            missingSince = nil
            return
        }
        let now = DispatchTime.now().uptimeNanoseconds
        guard let since = missingSince else {
            missingSince = now
            log("\(path) is gone; the agent removes itself if it's still gone in \(Self.uninstalledAfter / NSEC_PER_SEC) s")
            return
        }
        guard now - since >= Self.uninstalledAfter else { return }
        // One run by hand from a deleted build isn't the installed one, so it leaves that be.
        if let program = LaunchAgent.program, program != path {
            log("\(path) is still gone; exiting (the installed agent is \(program))")
            exit(0)
        }
        log("\(path) is still gone, so pilot-light was uninstalled; removing the agent")
        // First, since uninstalling the agent stops this process.
        try? FileManager.default.removeItem(at: AgentReport.url.deletingLastPathComponent())
        LaunchAgent.uninstall()
        exit(0)
    }

    private func log(_ message: String) {
        writeToStandardError("\(timestamp.string(from: Date())) \(message)")
    }
}

/// Which file a path leads to, following symlinks. A path that's missing, as it briefly is in the
/// middle of an upgrade, has none.
struct FileID: Equatable {
    var device: dev_t
    var inode: ino_t

    init?(path: String) {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        device = info.st_dev
        inode = info.st_ino
    }
}
