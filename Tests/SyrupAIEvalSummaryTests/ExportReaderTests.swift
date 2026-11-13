import Foundation
import Testing
@testable import SyrupAIEvalSummary

/// Builds a folder shaped like `xcresulttool export attachments` output.
struct ExportFolder {
    let url: URL
    private var entries: [[String: Any]] = []
    private var testIdentifier: String

    init(testIdentifier: String = "callsCartToolEveryTime()") throws {
        url = try makeTemporaryDirectory()
        self.testIdentifier = testIdentifier
    }

    mutating func add(_ fixture: Fixture, at timestamp: Double) throws {
        let name = "\(UUID().uuidString).xcevalresult"
        try FileManager.default.copyItem(at: fixture.url, to: url.appending(path: name))
        entries.append(["exportedFileName": name, "suggestedHumanReadableName": "\(fixture.rawValue)_0_X.xcevalresult", "timestamp": timestamp])
    }

    mutating func addOutcome(_ text: String, at timestamp: Double) throws {
        let name = "\(UUID().uuidString).txt"
        try Data(text.utf8).write(to: url.appending(path: name))
        entries.append(["exportedFileName": name, "suggestedHumanReadableName": "siri-ai-eval-outcome_\(UUID().uuidString).txt", "timestamp": timestamp])
    }

    mutating func addForeground(_ text: String, at timestamp: Double) throws {
        let name = "\(UUID().uuidString).txt"
        try Data(text.utf8).write(to: url.appending(path: name))
        entries.append(["exportedFileName": name, "suggestedHumanReadableName": "siri-ai-eval-foreground_\(UUID().uuidString).txt", "timestamp": timestamp])
    }

    func writeManifest() throws {
        let manifest: [[String: Any]] = [["testIdentifier": testIdentifier, "attachments": entries]]
        try JSONSerialization.data(withJSONObject: manifest).write(to: url.appending(path: "manifest.json"))
    }

    func remove() { try? FileManager.default.removeItem(at: url) }
}

struct ExportReaderTests {
    static let outcomes = (1...5).map { "served from cache at 11:3\($0):00 AM" }

    @Test func pairsOutcomesWithRunsInTimeOrder() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        for (index, outcome) in Self.outcomes.enumerated().reversed() {
            try folder.addOutcome(outcome, at: Double(100 + index))
        }
        try folder.add(.cartWithIncomplete, at: 200)
        try folder.writeManifest()

        let reports = try ExportReader.reports(in: folder.url)
        #expect(reports.count == 1)
        #expect(reports[0].runs.map(\.outcome) == Self.outcomes)
    }

    @Test func leavesOutcomesEmptyWhenCountsDiffer() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        try folder.addOutcome(Self.outcomes[0], at: 100)
        try folder.add(.cartWithIncomplete, at: 200)
        try folder.writeManifest()

        let report = try #require(try ExportReader.reports(in: folder.url).first)
        #expect(report.runs.allSatisfy { $0.outcome == nil })
        #expect(report.unmatchedOutcomes == [Self.outcomes[0]])
    }

    @Test func worksWithoutAManifest() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.copyItem(at: Fixture.cartAllPass.url, to: directory.appending(path: "a.xcevalresult"))
        let reports = try ExportReader.reports(in: directory)
        #expect(reports.map(\.runs.count) == [5])
        #expect(reports[0].runs.allSatisfy { $0.outcome == nil })
    }

    static func run(passed: Bool = true) -> EvalRun {
        EvalRun(toolCalls: ["FindInArticleIntent": passed], reply: "r", intentsPassed: passed, replyPassed: passed, incomplete: false)
    }

    @Test func pairsForegroundChecksWithRuns() {
        let report = EvalReport(name: "From home", runs: [Self.run(), Self.run()])
        let paired = ExportReader.paired(
            [report], with: ["succeeded", "succeeded"],
            foreground: [ForegroundCheck.cameForward, ForegroundCheck.stayedBehind]
        )
        #expect(paired[0].runs.map(\.cameForward) == [true, false])
    }

    @Test(arguments: [[], [ForegroundCheck.cameForward]])
    func ignoresForegroundChecksThatDontLineUp(foreground: [String]) {
        let report = EvalReport(name: "In app", runs: [Self.run(), Self.run()])
        let paired = ExportReader.paired([report], with: [], foreground: foreground)
        #expect(paired[0].runs.allSatisfy { $0.cameForward == nil })
        #expect(paired[0].unmatchedOutcomes.isEmpty)
    }

    @Test func readsForegroundAttachmentsFromTheExport() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        let checks = [ForegroundCheck.cameForward, ForegroundCheck.cameForward, ForegroundCheck.stayedBehind,
                      ForegroundCheck.cameForward, ForegroundCheck.cameForward]
        for (index, check) in checks.enumerated() {
            try folder.addForeground(check, at: Double(100 + index))
        }
        try folder.add(.cartWithIncomplete, at: 200)
        try folder.writeManifest()

        let report = try #require(try ExportReader.reports(in: folder.url).first)
        #expect(report.runs.map(\.cameForward) == [true, true, false, true, true])
    }

    @Test func stayingBehindChangesNoVerdict() {
        var stayed = Self.run()
        stayed.cameForward = false
        let report = EvalReport(name: "From home", runs: [stayed])
        #expect(stayed.passed)
        #expect(report.realPassRate == 1)
        #expect(ExitPolicy.status(for: [report], failOn: .real) == 0)
        #expect(ExitPolicy.status(for: [report], failOn: .any) == 0)
    }

    @Test(arguments: [(false, true), (true, true), (nil, false)] as [(Bool?, Bool)])
    func cameForwardIsPrintedOnlyWhenChecked(cameForward: Bool?, printed: Bool) {
        var run = Self.run()
        run.outcome = "succeeded at 9:00:00 AM"
        run.cameForward = cameForward
        let fields = SummaryFormatter.fields(of: run)
        #expect(fields.contains { $0.hasPrefix("came forward:") } == printed)
        if let cameForward {
            let outcomeIndex = try? #require(fields.firstIndex(of: "outcome: succeeded at 9:00:00 AM"))
            #expect(fields[(outcomeIndex ?? 0) + 1] == "came forward: \(cameForward ? "yes" : "no")")
        }
    }

    @Test func outcomeIsPrinted() throws {
        var folder = try ExportFolder()
        defer { folder.remove() }
        for (index, outcome) in Self.outcomes.enumerated() {
            try folder.addOutcome(outcome, at: Double(100 + index))
        }
        try folder.add(.cartWithIncomplete, at: 200)
        try folder.writeManifest()

        let text = SummaryFormatter.text(try ExportReader.reports(in: folder.url))
        #expect(text.contains("reply check: pass | outcome: served from cache at 11:31:00 AM"))
        #expect(text.contains("outcome: served from cache at 11:32:00 AM | incomplete"))
    }

    @Test func runWithChainedCallsKeepsEveryCall() throws {
        let chained = "failed (productId 99999) at 3:01:40 PM; succeeded at 3:01:50 PM"
        let outcomes = [chained] + Self.outcomes.dropFirst()
        var folder = try ExportFolder()
        defer { folder.remove() }
        for (index, outcome) in outcomes.enumerated() {
            try folder.addOutcome(outcome, at: Double(100 + index))
        }
        try folder.add(.cartWithIncomplete, at: 200)
        try folder.writeManifest()

        let reports = try ExportReader.reports(in: folder.url)
        #expect(reports[0].runs.map(\.outcome) == outcomes)
        #expect(SummaryFormatter.text(reports).contains("outcome: \(chained)"))
    }
}
