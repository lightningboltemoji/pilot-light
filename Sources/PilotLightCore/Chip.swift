import Foundation

public enum Chip {
    /// "Apple M5 Pro".
    public static var name: String {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 else { return "unknown chip" }
        var name = [UInt8](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &name, &size, nil, 0) == 0 else { return "unknown chip" }
        return String(decoding: name.prefix { $0 != 0 }, as: UTF8.self)
    }

    /// Whether macOS is known to miss refreshes with this one.
    public static func isAffected(_ name: String) -> Bool {
        ["M5 Pro", "M5 Max", "M5 Ultra"].contains { name.hasSuffix($0) }
    }
}
