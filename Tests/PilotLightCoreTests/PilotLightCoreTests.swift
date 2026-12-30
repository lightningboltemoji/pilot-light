import Foundation
import PilotLightCore
import Testing

private let studio = Display(width: 5120, height: 2880, refreshRate: 120, isBuiltIn: false)
private let laptop = Display(width: 3600, height: 2338, refreshRate: 120, isBuiltIn: true)

@Suite struct DisplayTests {
    private func external(_ width: Int, _ height: Int, _ rate: Double) -> Bool {
        Display(width: width, height: height, refreshRate: rate, isBuiltIn: false).needsPilotLight
    }

    @Test func needsItWhenBigAndFast() {
        #expect(external(5120, 2880, 120))
        // Adaptive, on a Studio Display XDR.
        #expect(external(5120, 2880, 120.04))
        #expect(external(5120, 2160, 165))
        #expect(external(5120, 2160, 99.98))
        #expect(external(7680, 3240, 120))
    }

    @Test func doesNotWhenSmallOrSlow() {
        #expect(!external(5120, 2880, 60))
        #expect(!external(5120, 2160, 99))
        #expect(!external(3840, 2160, 144))
        #expect(!external(5120, 2880, 0))
    }

    @Test func neverForTheBuiltInOne() {
        #expect(!Display(width: 5120, height: 2880, refreshRate: 120, isBuiltIn: true).needsPilotLight)
    }
}

@Suite struct PolicyTests {
    private func decide(_ displays: [Display] = [laptop, studio], ac: Bool = true, away: Bool = false) -> Decision {
        Policy.decide(Conditions(displays: displays, onACPower: ac, isAway: away))
    }

    @Test func isLitForTheDisplayThatNeedsIt() {
        #expect(decide() == .lit(studio))
        #expect(decide([laptop]) == .out(.noDisplay))
        #expect(decide([]) == .out(.noDisplay))
    }

    @Test func goesOutWhenItWouldBeAWaste() {
        #expect(decide(ac: false) == .out(.battery))
        #expect(decide(away: true) == .out(.away))
    }

    @Test func saysFirstThatThereIsNoDisplay() {
        #expect(decide([laptop], ac: false, away: true) == .out(.noDisplay))
    }

    @Test(arguments: [("Apple M5 Pro", true), ("Apple M5 Max", true), ("Apple M5 Ultra", true), ("Apple M5", false), ("Apple M4 Pro", false), ("Apple M6", false)])
    func knowsTheChips(chip: String, expected: Bool) {
        #expect(Chip.isAffected(chip) == expected)
    }
}

@Suite struct ReportTests {
    @Test(arguments: [Decision.lit(studio), .out(.battery)])
    func survivesBeingSaved(decision: Decision) throws {
        let report = AgentReport(pid: 1, decision: decision, problem: nil)
        #expect(try JSONDecoder().decode(AgentReport.self, from: JSONEncoder().encode(report)) == report)
    }
}

/// These need a hardware video encoder, which a virtual machine may not have.
@Suite(.enabled(if: (try? Flame().light()) != nil)) struct FlameTests {
    @Test func canBeLitAgainAndAgain() throws {
        let flame = Flame()
        for _ in 0..<3 { try flame.light() }
        flame.putOut()
        flame.putOut()
        try flame.light()
    }
}
