/// What the app's outcome label gained during one tool check.
package enum ToolCheckOutcome {
    /// The app redraws its label once a second, so the call of a run shows up some time after the run returns.
    package static let interval: Duration = .milliseconds(250)
    package static let limit: Duration = .seconds(3)
    package static let nothingGained = "none"

    /// The calls the label has gained since `baseline`, each as the app wrote it, separated by "; ".
    ///
    /// Reads the label every `interval` until it has gained a call. Returns `nothingGained` when the next reading
    /// would begin after `limit`, and nil without a reading when `baseline` is nil: the app shows no label.
    ///
    /// - Parameters:
    ///   - baseline: the label's text just before the run, as the app wrote it.
    ///   - label: reads the label now, or returns nil when it isn't on screen.
    ///   - elapsed: the time since the run returned.
    @MainActor package static func read(
        since baseline: String?, label: () -> String?, elapsed: () -> Duration,
        wait: (Duration) async throws -> Void
    ) async rethrows -> String? {
        guard let baseline else { return nil }
        while true {
            if let now = label(), let gained = ToolOutcomeLine.gained(from: baseline, to: now), !gained.isEmpty {
                return gained.map(\.text).joined(separator: "; ")
            }
            guard elapsed() + interval <= limit else { return nothingGained }
            try await wait(interval)
        }
    }
}
