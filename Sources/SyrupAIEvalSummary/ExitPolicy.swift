/// Which runs count. Whatever the mode, a run that did not start, a failed test whose failure no evaluation shows
/// and a negative control in which no call was recorded fail.
public enum FailOn: String, Sendable, CaseIterable {
    /// Fail when any run fails, incomplete runs included (Xcode's view).
    case any
    /// Fail only when a complete run fails, or no run completed.
    case real
}

public enum ExitPolicy {
    /// 0 when every counted report passes, 1 when one fails, and 2 when the reports can't say either way: none of
    /// them is an evaluation, or no run of any evaluation started.
    public static func status(for reports: [EvalReport], failOn: FailOn) -> Int32 {
        guard reports.contains(where: { !$0.isTestWithoutResult }) else { return 2 }
        guard reports.allSatisfy({ passes($0, failOn: failOn) }) else { return 1 }
        return reports.contains { $0.runs.contains(where: \.started) } ? 0 : 2
    }

    static func passes(_ report: EvalReport, failOn: FailOn) -> Bool {
        switch (report.kind, failOn) {
        case (.informational, _): true
        case _ where report.didNotStartCount > 0: false
        case (.required, .any): report.applePassRate == 1
        case (.required, .real): report.realPassRate == 1
        case (.negativeControl, _) where report.controlProof == .toolNeverRan: false
        case (.negativeControl, .any): !report.runs.isEmpty && report.runs.allSatisfy { !$0.replyPassed }
        case (.negativeControl, .real): report.completeRunCount > 0 && report.replyFailedCompleteCount == report.completeRunCount
        }
    }
}
