import Foundation

/// What the agent is doing, left where the CLI can read it. Written when it changes.
public struct AgentReport: Codable, Equatable, Sendable {
    public var pid: Int32
    public var decision: Decision
    /// Why it isn't lit though it should be.
    public var problem: String?

    public init(pid: Int32, decision: Decision, problem: String?) {
        self.pid = pid
        self.decision = decision
        self.problem = problem
    }

    public static let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(components: "pilot-light", "agent.json")

    public func save() throws {
        try FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
    }

    /// The report of an agent that's still running.
    public static func load() -> AgentReport? {
        guard let data = try? Data(contentsOf: url), let report = try? JSONDecoder().decode(AgentReport.self, from: data),
              kill(report.pid, 0) == 0 else { return nil }
        return report
    }
}
