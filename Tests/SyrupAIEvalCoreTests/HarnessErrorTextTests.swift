import Testing
@testable import SyrupAIEvalCore

struct HarnessErrorTextTests {
    @Test(arguments: [
        ("missing", "The app never showed its ready signal; the element showed missing."),
        ("Signing in", "The app never showed its ready signal; the element showed Signing in."),
    ])
    func notReadySaysWhatTheElementShowed(label: String, sentence: String) {
        #expect(HarnessErrorText.notReady(label: label) == sentence)
    }

    static let whatToDo = "On the Simulator a test process launches the app with one set of switches only, "
        + "so run this check's suite in its own \"xcodebuild test -only-testing:\" call."

    /// Each set reads in name order with repeats left out, however the switches were listed.
    @Test(arguments: [
        ([], ["bad-host"], "The app was launched with no switches; this check asks for the switch bad-host."),
        (["bad-host"], [], "The app was launched with the switch bad-host; this check asks for no switches."),
        (
            ["empty-cart", "bad-host"], ["bad-host"],
            "The app was launched with the switches bad-host and empty-cart; this check asks for the switch bad-host."
        ),
        (
            ["bad-host", "bad-host"], ["slow-host", "empty-cart", "bad-host"],
            "The app was launched with the switch bad-host; "
                + "this check asks for the switches bad-host, empty-cart and slow-host."
        ),
    ] as [([String], [String], String)])
    func switchesDifferNamesBothSetsAndSaysWhatToDo(launched: [String], requested: [String], sets: String) {
        #expect(HarnessErrorText.switchesDiffer(launched: launched, requested: requested) == "\(sets) \(Self.whatToDo)")
    }
}
