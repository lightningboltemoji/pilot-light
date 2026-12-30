import CoreGraphics
import IOKit.ps

/// Whether to be lit right now, and if not, why not.
public enum Decision: Equatable, Codable, Sendable {
    case lit(Display)
    case out(Reason)

    public enum Reason: String, Codable, Sendable {
        case noDisplay, battery, away
    }
}

/// What the decision goes by.
public struct Conditions: Sendable {
    public var displays: [Display]
    public var onACPower: Bool
    /// The screen is locked, or every display is asleep.
    public var isAway: Bool

    public init(displays: [Display], onACPower: Bool, isAway: Bool) {
        self.displays = displays
        self.onACPower = onACPower
        self.isAway = isAway
    }
}

public enum Policy {
    public static func decide(_ conditions: Conditions) -> Decision {
        guard let display = conditions.displays.first(where: \.needsPilotLight) else { return .out(.noDisplay) }
        guard conditions.onACPower else { return .out(.battery) }
        guard !conditions.isAway else { return .out(.away) }
        return .lit(display)
    }
}

public enum Power {
    /// True on a desktop Mac, too.
    public static var isOnAC: Bool {
        IOPSGetTimeRemainingEstimate() == kIOPSTimeRemainingUnlimited
    }
}

public enum Screen {
    public static var isAway: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool == true || CGDisplayIsAsleep(CGMainDisplayID()) != 0
    }
}
