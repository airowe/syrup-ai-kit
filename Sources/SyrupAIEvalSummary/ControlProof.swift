import SyrupAIEvalCore

/// What the calls recorded in a negative control's complete runs show about the tool.
public enum ControlProof: String, Sendable, Codable, CaseIterable {
    /// A call failed in at least one run: the switch broke the tool, as it was meant to.
    case toolFailed
    /// A call was recorded, by Siri or by the tool, and none failed.
    case toolRan
    /// No call was recorded by Siri or by the tool, so the reply check failed for some other reason.
    case toolNeverRan
}

extension EvalRun {
    /// The calls the app's tools logged during the run, from its outcome as it was recorded: trimming it first
    /// would turn a line that was cut off into one that reads. nil when no outcome was recorded or it is not in
    /// the kit's format.
    var recordedCalls: [ToolOutcomeLine.Call]? {
        outcome.flatMap(ToolOutcomeLine.parse)?.calls
    }

    var loggedACall: Bool { recordedCalls?.isEmpty == false }

    /// Whether Siri's trace shows a call of any tool the evaluation expects.
    var siriCalledATool: Bool { toolCalls.values.contains(true) }
}

extension ToolOutcomeLine.Call {
    var failed: Bool { outcome != "succeeded" }
}

extension EvalReport {
    /// The calls of each complete run whose outcome could be read. The other runs say nothing about the tool.
    var callsOfReadableCompleteRuns: [(run: EvalRun, calls: [ToolOutcomeLine.Call])] {
        runs.compactMap { run in
            guard run.complete, let calls = run.recordedCalls else { return nil }
            return (run, calls)
        }
    }

    /// nil unless this is a negative control with a complete run whose recorded outcome could be read.
    public var controlProof: ControlProof? {
        guard kind == .negativeControl else { return nil }
        let readable = callsOfReadableCompleteRuns
        guard !readable.isEmpty else { return nil }
        if readable.contains(where: { $0.calls.contains(where: \.failed) }) { return .toolFailed }
        return readable.allSatisfy { $0.calls.isEmpty && !$0.run.siriCalledATool } ? .toolNeverRan : .toolRan
    }

    /// The readable complete runs logged at least one call and every call they logged succeeded.
    var everyRecordedCallSucceeded: Bool {
        let calls = callsOfReadableCompleteRuns.flatMap(\.calls)
        return !calls.isEmpty && !calls.contains(where: \.failed)
    }

    /// Runs of a required evaluation whose reply was right without the expected call while the app logged a
    /// call: Spotlight is not the likely source of that reply.
    var expectedCallNotRecordedCount: Int {
        kind == .required ? runs.count { $0.answeredWithoutTool && $0.loggedACall } : 0
    }
}
