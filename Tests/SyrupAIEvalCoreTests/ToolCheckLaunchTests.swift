import Testing
@testable import SyrupAIEvalCore

/// The switches a test process launched the app with, and the switches a tool check asks for.
struct SwitchSets: Sendable, CustomTestStringConvertible {
    let launched: [String]
    let requested: [String]

    init(launched: [String], requested: [String]) {
        self.launched = launched
        self.requested = requested
    }

    var testDescription: String { "launched with \(launched), asked for \(requested)" }
}

struct ToolCheckLaunchTests {
    static let simulatorAndDevice = [true, false]

    @Test(arguments: [[], ["bad-host"]], simulatorAndDevice)
    func launchesAnAppTheProcessHasNotLaunched(requested: [String], onSimulator: Bool) {
        #expect(ToolCheckLaunch.decide(launched: nil, requested: requested, onSimulator: onSimulator) == .launch)
    }

    /// Compared as a set: neither the order of the switches nor a repeated one makes it another launch.
    static let sameSwitches = [
        SwitchSets(launched: [], requested: []),
        SwitchSets(launched: ["bad-host"], requested: ["bad-host"]),
        SwitchSets(launched: ["bad-host", "empty-cart"], requested: ["empty-cart", "bad-host"]),
        SwitchSets(launched: ["bad-host"], requested: ["bad-host", "bad-host"]),
    ]

    @Test(arguments: sameSwitches, simulatorAndDevice)
    func reusesTheLaunchWhenTheSwitchesAreTheSame(switches: SwitchSets, onSimulator: Bool) {
        #expect(
            ToolCheckLaunch.decide(
                launched: switches.launched, requested: switches.requested, onSimulator: onSimulator
            ) == .reuse
        )
    }

    static let otherSwitches = [
        SwitchSets(launched: [], requested: ["bad-host"]),
        SwitchSets(launched: ["bad-host"], requested: []),
        SwitchSets(launched: ["bad-host"], requested: ["empty-cart"]),
        SwitchSets(launched: ["bad-host"], requested: ["bad-host", "empty-cart"]),
        SwitchSets(launched: ["bad-host", "empty-cart"], requested: ["bad-host"]),
    ]

    /// Launching the app again after a tool has run often fails on the iOS 27.3 Simulator, so the check is refused
    /// there.
    @Test(arguments: otherSwitches)
    func refusesOtherSwitchesOnTheSimulator(switches: SwitchSets) {
        #expect(
            ToolCheckLaunch.decide(launched: switches.launched, requested: switches.requested, onSimulator: true)
                == .switchesDiffer
        )
    }

    @Test(arguments: otherSwitches)
    func relaunchesForOtherSwitchesOnADevice(switches: SwitchSets) {
        #expect(
            ToolCheckLaunch.decide(launched: switches.launched, requested: switches.requested, onSimulator: false)
                == .launch
        )
    }
}
