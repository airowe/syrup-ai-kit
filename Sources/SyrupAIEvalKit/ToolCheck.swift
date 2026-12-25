#if (os(iOS) || os(macOS)) && canImport(AppIntentsTesting) && canImport(XCTest)
import AppIntentsTesting
import Foundation
import SyrupAIEvalCore
import SyrupAIKit
import XCTest

/// What one direct run of a tool gave back.
@available(iOS 27.3, macOS 27.3, *)
public struct ToolRun: Sendable {
    public let result: ResolvedIntentResult
    /// nil when the tool returns no value, or one that isn't a `String`. A direct run exposes no dialog.
    public let value: String?
    /// The calls this run added to the app's outcome log, each as the log wrote it, separated by "; ".
    /// "none" when it added none within three seconds, and nil when the app doesn't show its outcome label.
    public let outcome: String?
}

public enum ToolCheckError: Error, Equatable {
    /// On the Simulator, this test process launched the app with other switches than the check asks for.
    case switchesDiffer(launched: [EvalSwitch], requested: [EvalSwitch])
}

extension ToolCheckError: LocalizedError, CustomStringConvertible {
    public var errorDescription: String? { description }

    public var description: String {
        switch self {
        case .switchesDiffer(let launched, let requested):
            HarnessErrorText.switchesDiffer(launched: launched.map(\.name), requested: requested.map(\.name))
        }
    }
}

@available(iOS 27.3, macOS 27.3, *)
extension SiriAppHarness {
    /// Runs one of the app's tools directly, with no Siri, so it works on the Simulator. This checks that the tool
    /// answers; whether Siri picks the tool still takes a Siri evaluation on a phone.
    ///
    /// A direct run really performs the tool, and it accepts `requestConfirmation` by itself: nobody is asked,
    /// so a tool that writes really writes. Never write a tool check for a tool that changes something, unless
    /// it runs against test data.
    ///
    /// The first check in a test process launches the app, and later checks with the same switches use that
    /// launch. On the Simulator a check with other switches throws `ToolCheckError.switchesDiffer`, because
    /// launching the app again in the same process often fails there: run its suite in its own
    /// `xcodebuild test -only-testing:` call. On a device it launches the app again.
    ///
    /// Checks for one app run one at a time, in the order they were asked for.
    ///
    /// - Parameters:
    ///   - identifier: the tool's type name, such as "GetCartIntent".
    ///   - parameters: the tool's parameters by name, such as `["query": "milk", "limit": 3]`.
    @MainActor public func runTool(
        _ identifier: String,
        _ parameters: KeyValuePairs<String, (any IntentValueExpressing)?> = [:]
    ) async throws -> ToolRun {
        try await AppLaunches.toolChecks.run(bundleIdentifier) {
            try launchForToolCheck()
            let baseline = outcomeLabel()
            let asked = ContinuousClock.now
            let result = try await DirectRun.untilTheAppIsIndexed(
                { try await directRun(identifier, parameters) },
                elapsed: { ContinuousClock.now - asked }, wait: { try await Task.sleep(for: $0) }
            )
            let returned = ContinuousClock.now
            let outcome = try await ToolCheckOutcome.read(
                since: baseline, label: { outcomeLabel() }, elapsed: { ContinuousClock.now - returned },
                wait: { try await Task.sleep(for: $0) }
            )
            let value: String? = try? result.value
            return ToolRun(result: result, value: value, outcome: outcome)
        }
    }

    @MainActor private func directRun(
        _ identifier: String, _ parameters: KeyValuePairs<String, (any IntentValueExpressing)?>
    ) async throws -> ResolvedIntentResult {
        let intent = IntentDefinitions(bundleIdentifier: bundleIdentifier).intents[identifier]
            .makeIntent.dynamicallyCall(withKeywordArguments: parameters)
        return try await intent.run()
    }

    @MainActor private func launchForToolCheck() throws {
        let launched = AppLaunches.last[bundleIdentifier]?.switches
        switch ToolCheckLaunch.decide(launched: launched, requested: switches, onSimulator: AppLaunches.onSimulator) {
        case .launch: try launchAndWaitUntilReady()
        case .reuse: break
        case .switchesDiffer: throw ToolCheckError.switchesDiffer(launched: launched ?? [], requested: switches)
        }
    }

    /// The outcome label as the app wrote it, or nil when the app doesn't show one. The first reading after a
    /// launch waits for the label, as `lastToolOutcome()` does, and settles whether the app shows it.
    @MainActor private func outcomeLabel() -> String? {
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        let element = app.staticTexts[ToolOutcomeLog.accessibilityIdentifier]
        let shows: Bool
        if let settled = AppLaunches.last[bundleIdentifier]?.showsOutcomeLabel {
            shows = settled
        } else {
            app.activate()
            shows = element.waitForExistence(timeout: 10)
            AppLaunches.last[bundleIdentifier]?.showsOutcomeLabel = shows
        }
        guard shows, element.exists else { return nil }
        return Self.text(of: element)
    }
}
#endif
