import Foundation

/// Reads a folder written by `xcresulttool export attachments`.
public enum ExportReader {
    /// Name prefix of the text attachments SyrupAIEvalKit records after each run.
    public static let outcomeAttachmentPrefix = "siri-ai-eval-outcome"
    /// Name prefix of the text attachments saying whether the app came forward, recorded when Siri is asked from
    /// the home screen.
    public static let foregroundAttachmentPrefix = "siri-ai-eval-foreground"
    static let manifestName = "manifest.json"

    /// Reports for every evaluation in `folder`, with each run's recorded outcome when the counts line up.
    public static func reports(in folder: URL) throws(EvalSummaryError) -> [EvalReport] {
        let manifestURL = folder.appending(path: manifestName)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            return try EvalResultParser.parseDirectory(folder)
        }
        let tests: [ManifestTest]
        do {
            tests = try JSONDecoder().decode([ManifestTest].self, from: Data(contentsOf: manifestURL))
        } catch {
            throw .malformed(file: manifestName)
        }

        var reports: [EvalReport] = []
        for test in tests {
            let attachments = test.attachments.sorted { $0.timestamp < $1.timestamp }
            let outcomes = texts(of: attachments, named: outcomeAttachmentPrefix, in: folder)
            let foreground = texts(of: attachments, named: foregroundAttachmentPrefix, in: folder)
            var testReports: [EvalReport] = []
            for attachment in attachments where attachment.exportedFileName.hasSuffix(".\(EvalResultParser.resultExtension)") {
                testReports.append(try EvalResultParser.parse(contentsOf: folder.appending(path: attachment.exportedFileName)))
            }
            reports += paired(testReports, with: outcomes, foreground: foreground)
        }
        guard !reports.isEmpty else { throw .noEvaluations(path: folder.path) }
        return reports
    }

    static func paired(_ reports: [EvalReport], with outcomes: [String], foreground: [String] = []) -> [EvalReport] {
        guard var first = reports.first else { return reports }
        if !outcomes.isEmpty {
            if reports.count == 1, first.runs.count == outcomes.count {
                for index in first.runs.indices {
                    first.runs[index].outcome = outcomes[index]
                }
            } else {
                first.unmatchedOutcomes = outcomes
            }
        }
        if reports.count == 1, !foreground.isEmpty, first.runs.count == foreground.count {
            for index in first.runs.indices {
                first.runs[index].cameForward = foreground[index] == ForegroundCheck.cameForward
            }
        }
        return [first] + reports.dropFirst()
    }

    private static func texts(of attachments: [Attachment], named prefix: String, in folder: URL) -> [String] {
        attachments
            .filter { $0.suggestedHumanReadableName.hasPrefix(prefix) }
            .map { (try? String(contentsOf: folder.appending(path: $0.exportedFileName), encoding: .utf8)) ?? "" }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    struct ManifestTest: Decodable {
        let attachments: [Attachment]
    }

    struct Attachment: Decodable {
        let exportedFileName: String
        let suggestedHumanReadableName: String
        let timestamp: Double
    }
}

/// What SyrupAIEvalKit records about the app after Siri is asked from the home screen. Reported only: whether
/// Siri brings the app forward is Apple's behavior, so it never changes a run's verdict.
public enum ForegroundCheck {
    public static let cameForward = "came forward"
    public static let stayedBehind = "stayed in the background"
}
