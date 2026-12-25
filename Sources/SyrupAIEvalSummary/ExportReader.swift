import Foundation

/// Reads a folder written by `xcresulttool export attachments`.
public enum ExportReader {
    /// Name prefix of the text attachments SyrupAIEvalKit records after each run.
    public static let outcomeAttachmentPrefix = "siri-ai-eval-outcome"
    static let manifestName = "manifest.json"

    static let noFailureMessage = "No failure message was recorded"

    /// Reports for every evaluation in `folder`, with each run's recorded outcome when the counts line up.
    public static func reports(in folder: URL) throws(EvalSummaryError) -> [EvalReport] {
        let reports = try summary(in: folder, failedTests: []).reports
        guard !reports.isEmpty else { throw .noEvaluations(path: folder.path) }
        return reports
    }

    /// The evaluations in `folder`, then each of `failedTests` whose failure no evaluation result there explains. A folder
    /// without a manifest cannot say which test a result belongs to, so no test is reported for it.
    package static func summary(in folder: URL, failedTests: [FailedTest]) throws(EvalSummaryError) -> ExportSummary {
        let manifestURL = folder.appending(path: manifestName)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            do {
                return ExportSummary(reports: try EvalResultParser.parseDirectory(folder), hasRepetitions: false)
            } catch {
                guard case .noEvaluations = error else { throw error }
                return ExportSummary(reports: [], hasRepetitions: false)
            }
        }
        let tests: [ManifestTest]
        do {
            tests = try JSONDecoder().decode([ManifestTest].self, from: Data(contentsOf: manifestURL))
        } catch {
            throw .malformed(file: manifestName)
        }

        var reports: [EvalReport] = []
        var unexplained = failedTests
        for test in tests {
            let attachments = test.attachments.sorted { $0.timestamp < $1.timestamp }
            let outcomes = attachments
                .filter { $0.suggestedHumanReadableName.hasPrefix(outcomeAttachmentPrefix) }
                .map { (try? String(contentsOf: folder.appending(path: $0.exportedFileName), encoding: .utf8)) ?? "" }
            var testReports: [EvalReport] = []
            let results = attachments.filter(\.isEvaluationResult)
            for attachment in results {
                testReports.append(try EvalResultParser.parse(contentsOf: folder.appending(path: attachment.exportedFileName)))
            }
            for (var report, result) in zip(paired(testReports, with: outcomes), results) {
                let failed = failedTests.filter { $0.matches(test) && $0.matches(result) }
                if report.didNotStartCount > 0 { report.failure = failed.first?.failureText }
                if report.explainsAFailedTest { unexplained.removeAll(where: failed.contains) }
                reports.append(report)
            }
        }
        reports += unexplained
            .map { EvalReport(name: $0.name, runs: [], failure: $0.failureText ?? noFailureMessage) }
        let hasRepetitions = tests.contains { $0.attachments.contains { ($0.repetitionNumber ?? 1) > 1 } }
        return ExportSummary(reports: reports, hasRepetitions: hasRepetitions)
    }

    /// Gives each run that started its outcome, in order. A run that did not start recorded none. When the counts
    /// differ nothing says which run an outcome belongs to, so they all stay with the first report, unmatched.
    static func paired(_ reports: [EvalReport], with outcomes: [String]) -> [EvalReport] {
        guard !outcomes.isEmpty, var first = reports.first else { return reports }
        guard outcomes.count == reports.reduce(0, { $0 + $1.runs.count(where: \.started) }) else {
            first.unmatchedOutcomes = outcomes
            return [first] + reports.dropFirst()
        }
        var remaining = outcomes[...]
        return reports.map { report in
            var report = report
            for index in report.runs.indices where report.runs[index].started {
                report.runs[index].outcome = remaining.popFirst()
            }
            return report
        }
    }

    struct ManifestTest: Decodable {
        let testIdentifier: String?
        let testIdentifierURL: String?
        let attachments: [Attachment]
    }

    struct Attachment: Decodable {
        let exportedFileName: String
        let suggestedHumanReadableName: String
        let timestamp: Double
        let repetitionNumber: Int?
        let arguments: [String]?

        var isEvaluationResult: Bool { exportedFileName.hasSuffix(".\(EvalResultParser.resultExtension)") }
    }
}

private extension FailedTest {
    /// By URL when both have one, because two test targets can each hold a test of the same name.
    func matches(_ test: ExportReader.ManifestTest) -> Bool {
        if let identifierURL, let testURL = test.testIdentifierURL { return identifierURL == testURL }
        return identifier == test.testIdentifier
    }

    /// The test results print a test's arguments as one text, the manifest as a list. One that names none can't
    /// tell the arguments apart, so it matches them all.
    func matches(_ result: ExportReader.Attachment) -> Bool {
        guard let arguments, let recorded = result.arguments else { return true }
        return arguments == recorded.joined(separator: ", ")
    }
}

private extension EvalReport {
    /// Its test failed because of what this evaluation measured. When every run did what it should, something else
    /// in the test failed.
    var explainsAFailedTest: Bool {
        kind == .informational ? !runs.allSatisfy(\.passed) : !ExitPolicy.passes(self, failOn: .any)
    }
}

/// What an export folder and the bundle's test results say together.
package struct ExportSummary: Equatable, Sendable {
    /// Every evaluation, then every failed test whose failure none of them explains.
    package var reports: [EvalReport]
    /// A test ran more than once. Repetitions are not told apart.
    package var hasRepetitions: Bool
}
