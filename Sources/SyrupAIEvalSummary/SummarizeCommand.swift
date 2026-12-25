import Foundation

/// What a command wrote and the status it ends with.
package struct CommandResult: Equatable, Sendable {
    /// For standard output, as it is.
    package var output: String
    /// For standard error, one line each.
    package var errors: [String]
    package var status: Int32

    package init(output: String = "", errors: [String] = [], status: Int32) {
        self.output = output
        self.errors = errors
        self.status = status
    }
}

/// The two things the summary asks `xcresulttool` for, so that a test can stand in for the tool.
package struct ResultBundleTool: Sendable {
    /// Exports the attachments of a result bundle into a folder and returns the tool's exit status.
    package var exportAttachments: @Sendable (_ bundle: String, _ folder: URL) -> Int32
    /// What `get test-results tests` prints for a result bundle; nil when the tool fails.
    package var testResults: @Sendable (_ bundle: String) -> Data?

    package init(
        exportAttachments: @escaping @Sendable (_ bundle: String, _ folder: URL) -> Int32,
        testResults: @escaping @Sendable (_ bundle: String) -> Data?
    ) {
        self.exportAttachments = exportAttachments
        self.testResults = testResults
    }
}

/// `syrup-ai-eval summarize`.
package struct SummarizeCommand: Equatable, Sendable {
    package static let name = "summarize"
    package static let usage = "\(name) <path.xcresult> [--json] [--fail-on any|real]"

    static let repetitionNote = "Repetitions are not told apart: this bundle ran tests more than once, so a test's results"
        + " and failure messages cover all of its repetitions, and a repetition that failed for another reason"
        + " is not listed when an evaluation of the test failed too."

    package var path: String
    package var json = false
    package var failOn = FailOn.any

    /// nil when `arguments`, which follow the command's name, are not this command's.
    package init?(arguments: [String]) {
        guard let path = arguments.first else { return nil }
        self.path = path
        var rest = arguments.dropFirst()
        while let argument = rest.popFirst() {
            switch argument {
            case "--json":
                json = true
            case "--fail-on":
                guard let value = rest.popFirst(), let failOn = FailOn(rawValue: value) else { return nil }
                self.failOn = failOn
            default:
                return nil
            }
        }
    }

    /// Exports the bundle's attachments into a folder of its own under `temporaryDirectory`, reads them and the
    /// bundle's test results, and removes the folder.
    package func run(
        with tool: ResultBundleTool, temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) -> CommandResult {
        guard FileManager.default.fileExists(atPath: path) else {
            return CommandResult(errors: ["No result bundle at \(path)"], status: 2)
        }
        let folder = temporaryDirectory.appending(path: "syrup-ai-eval-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return CommandResult(errors: ["Couldn't create \(folder.path)"], status: 2)
        }
        defer { try? FileManager.default.removeItem(at: folder) }

        let exportStatus = tool.exportAttachments(path, folder)
        guard exportStatus == 0 else {
            let message = "xcresulttool couldn't export attachments from \(path) (exit \(exportStatus))"
            return CommandResult(errors: [message], status: 2)
        }
        var errors: [String] = []
        let failedTests = tool.testResults(path).flatMap(TestResultsParser.failedTests)
        if failedTests == nil {
            errors.append(
                "Couldn't read the test results of \(path), so tests whose failure no evaluation result shows are not"
                    + " listed and failure messages are not shown"
            )
        }
        do {
            let summary = try ExportReader.summary(in: folder, failedTests: failedTests ?? [])
            let status = ExitPolicy.status(for: summary.reports, failOn: failOn)
            var output = try self.output(for: summary.reports)
            if summary.hasRepetitions, !output.isEmpty {
                if json { errors.append(Self.repetitionNote) } else { output += "\n\(Self.repetitionNote)\n" }
            }
            if summary.reports.allSatisfy(\.isTestWithoutResult) {
                errors.append("No Siri evaluation results found in \(path)")
            } else if status == 2 {
                errors.append("No evaluation run in \(path) started")
            }
            return CommandResult(output: output, errors: errors, status: status)
        } catch EvalSummaryError.malformed(let file) {
            return CommandResult(errors: errors + ["Couldn't read evaluation result \(file)"], status: 2)
        } catch {
            return CommandResult(errors: errors + ["Couldn't write the summary: \(error)"], status: 2)
        }
    }

    /// Nothing when there is nothing to report, so that a bundle without results prints what it always did.
    private func output(for reports: [EvalReport]) throws -> String {
        guard !reports.isEmpty else { return "" }
        return json ? try SummaryFormatter.json(reports) + "\n" : SummaryFormatter.text(reports)
    }
}
