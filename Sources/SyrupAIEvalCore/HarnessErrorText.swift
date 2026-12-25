/// The sentences of the errors a harness throws.
package enum HarnessErrorText {
    package static func notReady(label: String) -> String {
        "The app never showed its ready signal; the element showed \(label)."
    }

    package static func switchesDiffer(launched: [String], requested: [String]) -> String {
        "The app was launched with \(list(launched)); this check asks for \(list(requested)). "
            + "On the Simulator a test process launches the app with one set of switches only, "
            + "so run this check's suite in its own \"xcodebuild test -only-testing:\" call."
    }

    /// The switches in name order, with repeats left out.
    private static func list(_ switches: [String]) -> String {
        let names = Set(switches).sorted()
        guard let last = names.last else { return "no switches" }
        if names.count == 1 { return "the switch \(last)" }
        return "the switches \(names.dropLast().joined(separator: ", ")) and \(last)"
    }
}
