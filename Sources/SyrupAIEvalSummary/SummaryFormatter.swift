import Foundation

public enum SummaryFormatter {
    public static func text(_ reports: [EvalReport]) -> String {
        reports.map(text(for:)).joined(separator: "\n\n") + "\n"
    }

    public static func json(_ reports: [EvalReport]) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try encoder.encode(reports), as: UTF8.self)
    }

    static func text(for report: EvalReport) -> String {
        if report.isTestWithoutResult, let failure = report.failure {
            return "\(report.name): failed, and no evaluation result shows why (a tool check, an evaluation that stopped"
                + " before Siri answered, or another check in the test). \(failure). Counts as a failure."
        }
        var lines = [report.name]
        if let kindLine = kindLine(for: report) { lines.append(kindLine) }
        for (index, run) in report.runs.enumerated() {
            let text = run.error.map(didNotStart) ?? fields(of: run, in: report.kind).joined(separator: " | ")
            lines.append("  Run \(index + 1): \(text)")
        }
        if report.didNotStartCount > 0, let failure = report.failure {
            lines.append("  Test failures: \(failure)")
        }
        if !report.unmatchedOutcomes.isEmpty {
            let outcomes = report.unmatchedOutcomes.map(\.withoutWhitespaceAround)
            lines.append("  Outcomes not matched to runs: " + outcomes.joined(separator: "; "))
        }
        let answeredFromTheIndex = report.answeredWithoutToolCount - report.expectedCallNotRecordedCount
        if answeredFromTheIndex > 0 {
            lines.append(
                "  Answered without calling the tool: \(answeredFromTheIndex) of \(report.completeRunCount) complete runs."
                    + " Siri likely answered from the Spotlight index; index only what identifies a record."
            )
        }
        if report.expectedCallNotRecordedCount > 0 {
            lines.append(
                "  Expected call not recorded, but a tool of the app ran: another tool may have answered, or the call came"
                    + " in another turn."
            )
        }
        lines.append("  Apple pass rate: \(percent(report.applePassRate))")
        let passedComplete = report.runs.count { $0.complete && $0.passed }
        let completeRuns = report.realPassRate.map {
            "\(percent($0)) (\(passedComplete) of \(report.completeRunCount) complete runs"
        } ?? "n/a (no complete runs"
        let didNotStart = report.didNotStartCount > 0 ? "; \(report.didNotStartCount) did not start" : ""
        lines.append("  Real pass rate: \(completeRuns)\(didNotStart))")
        return lines.joined(separator: "\n")
    }

    static func didNotStart(error: String) -> String { "did not start: \(error.onOneLine)" }

    static func kindLine(for report: EvalReport) -> String? {
        switch report.kind {
        case .required:
            return nil
        case .informational:
            return "  Informational: not counted toward the exit status."
        case .negativeControl:
            return "  Negative control: passes when the reply check fails. \(negativeControlVerdict(for: report))"
                + runsThatOverrideTheVerdict(in: report)
        }
    }

    /// A control with complete runs can read "as expected" and still fail, because some of its runs did not start.
    private static func runsThatOverrideTheVerdict(in report: EvalReport) -> String {
        guard report.completeRunCount > 0, report.didNotStartCount > 0 else { return "" }
        return " \(report.didNotStartCount) of \(report.runs.count) runs did not start, which counts as a failure."
    }

    static func negativeControlVerdict(for report: EvalReport) -> String {
        guard report.completeRunCount > 0 else {
            let didNotStart = report.didNotStartCount
            return (didNotStart > 0 ? "\(didNotStart) of \(report.runs.count) runs did not start" : "No complete runs")
                + ", so it proves nothing."
        }
        let failed = report.replyFailedCompleteCount
        let counts = "Reply check failed in \(failed) of \(report.completeRunCount) complete runs"
        guard failed == report.completeRunCount else {
            return counts + ": the checks can't be trusted." + (report.everyRecordedCallSucceeded
                ? " The switch didn't break the tool; check that the app reads it and that the build compiles it in." : "")
        }
        let readable = report.callsOfReadableCompleteRuns
        switch report.controlProof {
        case nil:
            return counts + ": as expected."
        case .toolFailed:
            let failures = readable.map { $0.calls.filter(\.failed).map(\.outcome) }.filter { !$0.isEmpty }
            let words = failures.joined().reduce(into: [String]()) { words, word in
                if !words.contains(word) { words.append(word) }
            }
            return counts + ", and the tool ran and failed (\(words.joined(separator: ", "))) in \(failures.count) of them:"
                + " as expected."
        case .toolNeverRan:
            return counts + ", but no call was recorded by Siri or by SiriTool in \(readable.count) of \(readable.count)"
                + " complete runs, so it proves nothing."
        case .toolRan:
            return counts + ": as expected, but no tool call failed. If the switch was meant to make the tool fail, it didn't;"
                + " if it only changes the answer, this is what it should show."
        }
    }

    static func fields(of run: EvalRun, in kind: EvaluationKind) -> [String] {
        let calls = run.toolCalls.isEmpty
            ? "no tool calls"
            : run.toolCalls.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value ? "yes" : "no")" }.joined(separator: ", ")
        var fields = [
            calls,
            run.reply.map { "reply: \"\($0)\"" } ?? "no reply",
            "intents check: \(run.intentsPassed ? "pass" : "fail")",
            "reply check: \(run.replyPassed ? "pass" : "fail")",
        ]
        if let outcome = run.outcome { fields.append("outcome: \(outcome.withoutWhitespaceAround)") }
        if run.incomplete { fields.append("incomplete") }
        if run.answeredWithoutTool {
            fields.append(
                kind == .required && run.loggedACall
                    ? "expected call not recorded, but a tool of the app ran" : "answered without calling the tool"
            )
        }
        return fields
    }

    static func percent(_ rate: Double) -> String { "\(Int((rate * 100).rounded()))%" }
}

private extension String {
    var withoutWhitespaceAround: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
