import Foundation

/// The per-user LaunchAgent that runs `pilot-light daemon`. Nothing it does needs root.
enum LaunchAgent {
    static let label = "zip.tanner.pilot-light"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(components: "Library", "LaunchAgents", "\(label).plist")
    }

    static var logURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(components: "Library", "Logs", "pilot-light.log")
    }

    private static var domain: String { "gui/\(getuid())" }
    private static var service: String { "\(domain)/\(label)" }
    private static var isLoaded: Bool { launchctl(["print", service]).0 == 0 }

    static var isInstalled: Bool { FileManager.default.fileExists(atPath: plistURL.path) }

    static var isRunning: Bool {
        let (status, output) = launchctl(["print", service])
        return status == 0 && output.contains("state = running")
    }

    /// Returns false when the agent was already registered with this exact plist and was only
    /// restarted.
    static func install(executable: String) throws -> Bool {
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable, "daemon"],
            "RunAtLoad": true,
            "KeepAlive": true,
            "LimitLoadToSessionType": "Aqua",
            "ThrottleInterval": 2,
            "StandardOutPath": logURL.path,
            "StandardErrorPath": logURL.path,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)

        // Same plist and already loaded: just restart it onto the new binary. Rewriting the plist
        // or bootstrapping it again registers it with Background Task Management again, which can
        // post another "can run in the background" notification.
        if isLoaded, (try? Data(contentsOf: plistURL)) == data {
            try run("kickstart", "-k", service)
            return false
        }

        try FileManager.default.createDirectory(
            at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: plistURL, options: .atomic)
        if isLoaded { _ = launchctl(["bootout", service]) }
        try start()
        return true
    }

    /// From now on, across reboots.
    static func start() throws {
        try run("enable", service)
        if !isLoaded { try run("bootstrap", domain, plistURL.path) }
    }

    /// Until `start()`, across reboots.
    static func stop() throws {
        try run("disable", service)
        if isLoaded { try run("bootout", service) }
    }

    /// The executable the installed plist runs, if there is one.
    static var program: String? {
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let arguments = plist["ProgramArguments"] as? [String]
        else { return nil }
        return arguments.first
    }

    /// The plist goes first: when the agent removes itself, booting it out stops this process.
    static func uninstall() {
        try? FileManager.default.removeItem(at: plistURL)
        // Or a stopped one would stay so if it's ever installed again.
        _ = launchctl(["enable", service])
        _ = launchctl(["bootout", service])
    }

    private static func run(_ arguments: String...) throws {
        let (status, output) = launchctl(arguments)
        guard status == 0 else {
            throw CLIError("launchctl \(arguments[0]) failed (\(status)): \(output.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }

    private static func launchctl(_ arguments: [String]) -> (Int32, String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, "\(error)") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
