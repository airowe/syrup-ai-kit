import Foundation

/// One finding of Apple's `sirimetadataanalyzer`.
package struct AnalyzerFinding: Equatable, Sendable {
    package let rule: String
    package let subject: String?
    package let message: String
    package let fix: String?

    package init(rule: String, subject: String?, message: String, fix: String?) {
        self.rule = rule
        self.subject = subject
        self.message = message
        self.fix = fix
    }
}

/// Reads what `sirimetadataanalyzer --format json` prints: only the keys named here, whatever else it holds.
package enum AnalyzerFindingsParser {
    /// The findings, in the tool's order; nil when `data` is not that output.
    package static func findings(in data: Data) -> [AnalyzerFinding]? {
        guard let output = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let findings = output["findings"] as? [Any]
        else { return nil }
        let fixes = output["ruleFixes"] as? [String: Any] ?? [:]
        let read = findings.compactMap { finding(from: $0, fixes: fixes) }
        return read.count == findings.count ? read : nil
    }

    private static func finding(from value: Any, fixes: [String: Any]) -> AnalyzerFinding? {
        guard let finding = value as? [String: Any],
              let rule = finding["rule"] as? String, let message = finding["message"] as? String
        else { return nil }
        return AnalyzerFinding(
            rule: rule, subject: finding["subject"] as? String, message: message, fix: fixes[rule] as? String
        )
    }
}
