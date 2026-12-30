import Foundation
import PilotLightCore

struct CLIError: Error, CustomStringConvertible {
    var description: String
    init(_ description: String) { self.description = description }
}

let usage = """
    usage: pilot-light [command]

      status       show what it's doing (the default)
      start        light it whenever it helps, from now on
      stop         don't, until `pilot-light start`
      install      install and start the background agent (LaunchAgent)
      uninstall    stop and remove it
      daemon       run in the foreground (what the LaunchAgent runs)
      --version    show the version

    On a Mac with an M5 Pro, Max or Ultra, macOS runs the memory fabric too slowly for a fast external
    5K display, so many frames are late and everything stutters. While there's such a display,
    pilot-light keeps an idle video encoder open, which has macOS run it faster.
    """

func describe(_ decision: Decision) -> String {
    switch decision {
    case .lit(let display):
        "Lit: keeping up with a \(display.width) x \(display.height) display at \(Int(display.refreshRate.rounded())) Hz."
    case .out(.noDisplay): "Out: no external display of 5K or more at 100 Hz or more."
    case .out(.battery): "Out: on battery."
    case .out(.away): "Out: the screen is locked or asleep."
    }
}

func showStatus() {
    guard LaunchAgent.isInstalled else {
        return print("Not running: `pilot-light install` starts it in the background.")
    }
    guard LaunchAgent.isRunning else { return print("Stopped (`pilot-light start` to resume).") }
    guard let report = AgentReport.load() else { return print("Starting.") }
    print(describe(report.decision))
    if let problem = report.problem { print("problem: \(problem)") }
}

func setRunning(_ isRunning: Bool) throws {
    guard LaunchAgent.isInstalled else { throw CLIError("it isn't installed yet: `pilot-light install`") }
    if isRunning {
        try LaunchAgent.start()
        // For the agent to have looked around.
        Thread.sleep(forTimeInterval: 1)
        showStatus()
    } else {
        try LaunchAgent.stop()
        print("Stopped, until `pilot-light start`.")
    }
}

func install() throws {
    // The path this was run by, not where it leads: Homebrew's `bin/pilot-light` is a symlink into a
    // versioned directory that `brew upgrade` deletes, so the LaunchAgent has to name the symlink.
    guard let executable = Bundle.main.executableURL?.path else {
        throw CLIError("couldn't work out where this pilot-light binary is")
    }
    if try LaunchAgent.install(executable: executable) {
        print("Installed: \(LaunchAgent.plistURL.path)")
        print("Runs:      \(executable)")
        print("Logs:      \(LaunchAgent.logURL.path)")
    } else {
        print("Restarted: \(executable)")
    }
    if !Chip.isAffected(Chip.name) { print("Note: this Mac has an \(Chip.name), which isn't known to need it.") }
    if URL(fileURLWithPath: executable).resolvingSymlinksInPath().path.contains("/.build/") {
        print("Note: it runs straight from the build directory, so `swift package clean` will uninstall it.")
    }
}

func uninstall() {
    LaunchAgent.uninstall()
    try? FileManager.default.removeItem(at: AgentReport.url.deletingLastPathComponent())
    print("Stopped and removed.")
}

/// From the Info.plist `make` links into the binary; a plain `swift build` has none.
var version: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
}

/// `write(_:)` would crash when it can't, as on a full disk.
func writeToStandardError(_ line: String) {
    try? FileHandle.standardError.write(contentsOf: Data((line + "\n").utf8))
}

func fail(_ message: String, status: Int32) -> Never {
    writeToStandardError(message)
    exit(status)
}

let arguments = Array(CommandLine.arguments.dropFirst())
let commands = ["status", "start", "stop", "install", "uninstall", "daemon", "help"]

do {
    switch arguments {
    case [], ["status"]: showStatus()
    case ["start"]: try setRunning(true)
    case ["stop"]: try setRunning(false)
    case ["install"]: try install()
    case ["uninstall"]: uninstall()
    case ["daemon"]: MainActor.assumeIsolated { Daemon().run() }
    case ["help"], ["-h"], ["--help"]: print(usage)
    case ["--version"], ["version"]: print("pilot-light \(version)")
    case let arguments where commands.contains(arguments[0]):
        fail("pilot-light: \(arguments[0]) doesn't take \"\(arguments[1...].joined(separator: " "))\"; see `pilot-light help`", status: 2)
    default: fail("pilot-light: unknown command \"\(arguments[0])\"; see `pilot-light help`", status: 2)
    }
} catch {
    fail("pilot-light: \(error)", status: 1)
}
