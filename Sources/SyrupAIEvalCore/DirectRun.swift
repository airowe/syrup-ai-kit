import Foundation

/// A direct run of a tool, asked for again while the system has no record of the app.
///
/// After every install the system indexes the app's tools again: it drops its record of the app and writes a new
/// one. On the iOS 27.3 Simulator that gap lasted up to 1.1 s and closed up to seven seconds after the tests
/// began. A run asked for in the gap fails before it reaches the app, so asking again runs the tool once.
package enum DirectRun {
    package static let interval: Duration = .milliseconds(250)
    package static let limit: Duration = .seconds(10)

    /// Whether the error is the one a run gets in that gap: "<bundle identifier> is not present".
    package static func appIsNotIndexed(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == "AppIntentsServicesMetadataErrorDomain" && error.code == 400
    }

    /// Asks for the run every `interval` until it gets another answer than a missing record. Throws that error
    /// when the next run would be asked for after `limit`, and any other error at once.
    ///
    /// - Parameter elapsed: the time since the first run was asked for.
    @MainActor package static func untilTheAppIsIndexed<Value>(
        _ run: @MainActor () async throws -> Value, elapsed: () -> Duration,
        wait: @MainActor (Duration) async throws -> Void
    ) async throws -> Value {
        while true {
            do {
                return try await run()
            } catch where appIsNotIndexed(error) && elapsed() + interval <= limit {
                try await wait(interval)
            }
        }
    }
}
