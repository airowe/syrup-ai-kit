#if (os(iOS) || os(macOS)) && canImport(XCTest)
import Foundation
import SyrupAIEvalCore
import SyrupAIKit
import XCTest

public enum ReadySignal: Sendable {
    /// Ready once the element's label contains the text.
    case label(_ identifier: String, contains: String)
    /// Ready once the element's label begins with the text.
    case labelBegins(_ identifier: String, with: String)

    var identifier: String {
        switch self {
        case .label(let identifier, _), .labelBegins(let identifier, _): identifier
        }
    }

    /// On macOS a static text's string is in its value rather than its label, so the signal checks both there.
    var predicate: NSPredicate {
        #if os(macOS)
        switch self {
        case .label(_, let text): NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)
        case .labelBegins(_, let text): NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", text, text)
        }
        #else
        switch self {
        case .label(_, let text): NSPredicate(format: "label CONTAINS %@", text)
        case .labelBegins(_, let text): NSPredicate(format: "label BEGINSWITH %@", text)
        }
        #endif
    }
}

public enum HarnessError: Error, Equatable {
    /// The ready signal never appeared; `label` is what the element showed, or "missing".
    case notReady(label: String)
}

/// A test runner reports an error it catches with `description`; `localizedDescription` reads `errorDescription`.
extension HarnessError: LocalizedError, CustomStringConvertible {
    public var errorDescription: String? { description }

    public var description: String {
        switch self {
        case .notReady(let label): HarnessErrorText.notReady(label: label)
        }
    }
}

/// What this test process knows about the apps it launched, by bundle identifier. A harness is a value, and
/// `turningOn` makes another one, so what every harness for an app must agree on is kept here.
@MainActor enum AppLaunches {
    struct Launch {
        /// The switches of the app's last launch.
        let switches: [EvalSwitch]
        /// Whether the app shows its outcome label. nil until a tool check has looked for it.
        var showsOutcomeLabel: Bool?
    }

    static var last: [String: Launch] = [:]
    /// Tool checks for one app take turns: each reads the outcome label before and after its own run.
    static let toolChecks = OneAtATime()

    /// On the iOS 27.3 Simulator, launching the app again after a tool has run in the same test process often
    /// fails: the app exits as it starts.
    static var onSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }
}

/// Launches your app before each Siri run and reads back what its tool did.
@available(iOS 27.3, macOS 27.3, *)
public struct SiriAppHarness: Sendable {
    public let bundleIdentifier: String
    public let readyWhen: ReadySignal
    public let timeout: Duration
    /// Switches the app is launched with, read in the app with `EvalSwitch.isOn()`.
    public let switches: [EvalSwitch]

    public init(
        bundleIdentifier: String, readyWhen: ReadySignal, timeout: Duration = .seconds(90), switches: [EvalSwitch] = []
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.readyWhen = readyWhen
        self.timeout = timeout
        self.switches = switches
    }

    /// The same harness, launching the app with `switches` turned on as well.
    public func turningOn(_ switches: [EvalSwitch]) -> SiriAppHarness {
        SiriAppHarness(
            bundleIdentifier: bundleIdentifier, readyWhen: readyWhen, timeout: timeout, switches: self.switches + switches
        )
    }

    /// Relaunches the app with an empty tool outcome log, so switches and tool calls from an earlier run never
    /// carry over.
    @MainActor public func launchAndWaitUntilReady() throws {
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        app.launchArguments = switches.map(\.launchArgument) + [ToolOutcomeLog.clearArgument]
        app.launch()
        AppLaunches.last[bundleIdentifier] = AppLaunches.Launch(switches: switches)
        let element = app.staticTexts[readyWhen.identifier]
        let expectation = XCTNSPredicateExpectation(predicate: readyWhen.predicate, object: element)
        let seconds = TimeInterval(timeout.components.seconds)
        guard XCTWaiter().wait(for: [expectation], timeout: seconds) == .completed else {
            throw HarnessError.notReady(label: element.exists ? Self.text(of: element) : "missing")
        }
    }

    /// Brings the app forward without relaunching it and reads every tool call since the launch, oldest first.
    @MainActor public func lastToolOutcome() -> String? {
        let app = XCUIApplication(bundleIdentifier: bundleIdentifier)
        app.activate()
        let element = app.staticTexts[ToolOutcomeLog.accessibilityIdentifier]
        guard element.waitForExistence(timeout: 10) else { return nil }
        return ToolOutcomeLog.outcome(fromLabel: Self.text(of: element))
    }

    @MainActor static func text(of element: XCUIElement) -> String {
        StaticTextContent.text(label: element.label, value: element.value)
    }
}
#endif
