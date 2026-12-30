import CoreGraphics

/// A connected display, as far as what it takes to keep it fed goes.
public struct Display: Equatable, Codable, Sendable {
    /// In pixels.
    public var width: Int
    public var height: Int
    public var refreshRate: Double
    public var isBuiltIn: Bool

    public init(width: Int, height: Int, refreshRate: Double, isBuiltIn: Bool) {
        self.width = width
        self.height = height
        self.refreshRate = refreshRate
        self.isBuiltIn = isBuiltIn
    }

    /// Whether macOS is known to miss refreshes on one like it: external, 5K or more (5120 x 2160
    /// ultrawides included, 4K not), and fast. Rounded, as a 100 Hz mode can say 99.98.
    public var needsPilotLight: Bool {
        !isBuiltIn && width * height >= 10_000_000 && refreshRate.rounded() >= 100
    }

    public static func connected() -> [Display] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).compactMap { id in
            guard let mode = CGDisplayCopyDisplayMode(id) else { return nil }
            return Display(
                width: mode.pixelWidth, height: mode.pixelHeight,
                refreshRate: mode.refreshRate > 0 ? mode.refreshRate : fastestRate(of: id, like: mode),
                isBuiltIn: CGDisplayIsBuiltin(id) != 0
            )
        }
    }

    /// For a mode that says 0 Hz, as an adaptive one can: the most the display does at that size.
    private static func fastestRate(of id: CGDirectDisplayID, like mode: CGDisplayMode) -> Double {
        let modes = CGDisplayCopyAllDisplayModes(id, nil) as? [CGDisplayMode] ?? []
        return modes.filter { $0.pixelWidth == mode.pixelWidth && $0.pixelHeight == mode.pixelHeight }
            .map(\.refreshRate).max() ?? 0
    }
}
