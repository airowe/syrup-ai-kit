import Foundation
import Testing
@testable import SyrupAIEvalSummary

/// A folder shaped like `xcresulttool export attachments` output, holding the attachments of any number of tests.
struct Export {
    enum Attachment {
        case result(Fixture)
        /// The fixture's result as another evaluation would have written it.
        case resultNamed(Fixture, evaluation: String)
        /// A file with the result extension that is not an evaluation result.
        case unreadableResult
        case outcome(String)
        /// Any other file a test attaches, such as a crash log.
        case other(name: String)
    }

    static let unreadableResultName = "unreadable.xcevalresult"

    let url: URL
    private var tests: [[String: Any]] = []
    private var timestamp = 100.0

    init() throws {
        url = try makeTemporaryDirectory()
    }

    /// Adds a manifest entry whose attachments were recorded in the order given.
    mutating func addTest(
        _ identifier: String, url testURL: String? = nil, repetition: Int? = nil, arguments: [String]? = nil, _ attachments: [Attachment]
    ) throws {
        var entries: [[String: Any]] = []
        for attachment in attachments {
            timestamp += 1
            var entry: [String: Any] = ["timestamp": timestamp, "deviceName": "Test iPhone"]
            entry["repetitionNumber"] = repetition
            entry["arguments"] = arguments
            switch attachment {
            case .result(let fixture):
                let name = "\(UUID().uuidString).xcevalresult"
                try FileManager.default.copyItem(at: fixture.url, to: url.appending(path: name))
                entry["exportedFileName"] = name
                entry["suggestedHumanReadableName"] = "\(fixture.rawValue)_0_\(UUID().uuidString).xcevalresult"
            case .resultNamed(let fixture, let evaluation):
                let name = "\(UUID().uuidString).xcevalresult"
                var result = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: fixture.url)) as? [String: Any])
                result["evaluationID"] = evaluation
                try JSONSerialization.data(withJSONObject: result).write(to: url.appending(path: name))
                entry["exportedFileName"] = name
                entry["suggestedHumanReadableName"] = "\(fixture.rawValue)_0_\(UUID().uuidString).xcevalresult"
            case .unreadableResult:
                try Data("not a result".utf8).write(to: url.appending(path: Self.unreadableResultName))
                entry["exportedFileName"] = Self.unreadableResultName
                entry["suggestedHumanReadableName"] = "unreadable_0_\(UUID().uuidString).xcevalresult"
            case .outcome(let text):
                let name = "\(UUID().uuidString).txt"
                try Data(text.utf8).write(to: url.appending(path: name))
                entry["exportedFileName"] = name
                entry["suggestedHumanReadableName"] = "siri-ai-eval-outcome_0_\(UUID().uuidString).txt"
            case .other(let name):
                let exported = "\(UUID().uuidString).\(URL(filePath: name).pathExtension)"
                try Data("attached".utf8).write(to: url.appending(path: exported))
                entry["exportedFileName"] = exported
                entry["suggestedHumanReadableName"] = name
            }
            entries.append(entry)
        }
        var test: [String: Any] = ["testIdentifier": identifier, "attachments": entries]
        test["testIdentifierURL"] = testURL
        tests.append(test)
    }

    func writeManifest() throws {
        try JSONSerialization.data(withJSONObject: tests).write(to: url.appending(path: "manifest.json"))
    }

    func remove() { try? FileManager.default.removeItem(at: url) }
}

/// Output of `xcresulttool get test-results tests`, cut down by hand to the keys the summary reads plus one it
/// does not. Both come from the same Swift Testing suite, built for this purpose and run on a Mac.
enum TestResultsFixture: String, CaseIterable {
    /// One run: tests that pass, fail, are skipped and hold a known issue, two of them parameterized.
    case suite = "test-results"
    /// Four of those tests run with `-test-iterations 2`, so every failure message sits under a `Repetition`.
    case repeated = "test-results-repeated"

    var data: Data {
        get throws {
            try Data(contentsOf: Bundle.module.url(forResource: rawValue, withExtension: "json", subdirectory: "Fixtures")!)
        }
    }
}
