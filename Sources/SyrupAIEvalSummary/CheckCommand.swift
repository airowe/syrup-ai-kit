import Foundation

/// What a run of `sirimetadataanalyzer` printed.
package struct AnalyzerOutput: Equatable, Sendable {
    package var output: Data
    package var errors: String

    package init(output: Data, errors: String = "") {
        self.output = output
        self.errors = errors
    }
}

/// `syrup-ai-eval check`.
package struct CheckCommand: Equatable, Sendable {
    package static let name = "check"
    package static let usage = "\(name) <App.app> [--expect A,B] [--tools siri-tools.json] [--strict]"

    package var path: String
    package var expected: [String] = []
    package var declaration: String?
    package var strict = false

    /// nil when `arguments`, which follow the command's name, are not this command's.
    package init?(arguments: [String]) {
        guard let path = arguments.first, !path.hasPrefix("--") else { return nil }
        self.path = path
        var rest = arguments.dropFirst()
        func value() -> String? { rest.popFirst().flatMap { $0.hasPrefix("--") ? nil : $0 } }
        while let argument = rest.popFirst() {
            switch argument {
            case "--strict":
                strict = true
            case "--expect":
                let names = value()?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
                let given = names.filter { !$0.isEmpty }
                guard !given.isEmpty else { return nil }
                expected += given
            case "--tools":
                guard declaration == nil, let file = value() else { return nil }
                declaration = file
            default:
                return nil
            }
        }
    }

    /// Reads the app's metadata, then what `analyze`, which runs Apple's analyzer on the app, printed. It is nil
    /// when the analyzer couldn't be started.
    package func run(analyze: (_ app: String) -> AnalyzerOutput?) -> CommandResult {
        do throws(CheckError) {
            let declared = try declaration.map { path throws(CheckError) in try ToolDeclarationNames.intents(at: path) } ?? []
            let app = try BuiltApp(path: path)
            guard let intents = app.intents else {
                let line = "This build has no App Intents metadata: Siri will see no tools."
                return CommandResult(output: line + (declared.isEmpty ? "" : " \(CheckReport.previewHint)") + "\n", status: 1)
            }
            return result(for: CheckReport(
                appName: app.name, intents: intents, expected: expected, declared: declared,
                apple: Self.appleFindings(in: analyze(path))
            ))
        } catch {
            return CommandResult(errors: [error.message], status: 2)
        }
    }

    /// A problem the kit found counts even when Apple's findings are missing.
    private func result(for report: CheckReport) -> CommandResult {
        guard report.problems.isEmpty else { return CommandResult(output: report.text, status: 1) }
        guard strict else { return CommandResult(output: report.text, status: 0) }
        switch report.apple {
        case .findings(let findings):
            return CommandResult(output: report.text, status: findings.isEmpty ? 0 : 1)
        case .skipped:
            let error = "--strict needs Apple's findings, and they were skipped"
            return CommandResult(output: report.text, errors: [error], status: 2)
        }
    }

    /// Decided by what the analyzer printed, never by its exit status, which is 0 for a build with findings.
    private static func appleFindings(in analysis: AnalyzerOutput?) -> CheckReport.AppleFindings {
        guard let analysis else { return .skipped(reason: "it couldn't be started") }
        if let findings = AnalyzerFindingsParser.findings(in: analysis.output) { return .findings(findings) }
        let error = analysis.errors.split(whereSeparator: \.isNewline).last { !$0.allSatisfy(\.isWhitespace) }
        return .skipped(reason: error.map(String.init) ?? "its output couldn't be read")
    }
}
