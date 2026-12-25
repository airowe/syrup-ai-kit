/// One run of a Siri evaluation scenario.
public struct EvalRun: Sendable, Equatable, Codable {
    /// Intent name → whether Siri called it.
    public let toolCalls: [String: Bool]
    public let reply: String?
    public let intentsPassed: Bool
    public let replyPassed: Bool
    /// The harness scored the run before its results arrived; the tool may well have run.
    public let incomplete: Bool
    /// What the app's tool did in this run ("succeeded (served from cache) at …"), when the harness recorded it:
    /// the attachment's text as it was read, with any white space around it.
    public var outcome: String?
    /// The harness's error when the run did not start: Siri was never asked, so the run is neither complete nor
    /// cut short and none of its checks counts.
    public let error: String?

    public init(
        toolCalls: [String: Bool], reply: String?, intentsPassed: Bool, replyPassed: Bool, incomplete: Bool,
        outcome: String? = nil, error: String? = nil
    ) {
        self.toolCalls = toolCalls
        self.reply = reply
        self.intentsPassed = intentsPassed
        self.replyPassed = replyPassed
        self.incomplete = incomplete
        self.outcome = outcome
        self.error = error
    }

    /// A run that did not start.
    public static func didNotStart(error: String) -> EvalRun {
        EvalRun(toolCalls: [:], reply: nil, intentsPassed: false, replyPassed: false, incomplete: false, error: error)
    }

    public var started: Bool { error == nil }

    /// Siri was asked and every result arrived.
    public var complete: Bool { started && !incomplete }

    public var passed: Bool { started && intentsPassed && replyPassed }

    /// A complete run whose reply was right although an expected tool wasn't called: Siri most likely
    /// answered from what the app indexed in Spotlight, so the tool's code never ran.
    public var answeredWithoutTool: Bool {
        complete && replyPassed && !intentsPassed && toolCalls.values.contains(false)
    }
}

public struct EvalReport: Sendable, Equatable, Codable {
    public let name: String
    public var runs: [EvalRun]
    /// Outcomes recorded during this evaluation that couldn't be matched one-to-one with its runs.
    public var unmatchedOutcomes: [String]
    /// What the test failed with, when the report cannot say it: no evaluation result shows why (`runs` is
    /// empty and `name` is the test's identifier), or some of its runs did not start.
    public var failure: String?

    public init(name: String, runs: [EvalRun], unmatchedOutcomes: [String] = [], failure: String? = nil) {
        self.name = name
        self.runs = runs
        self.unmatchedOutcomes = unmatchedOutcomes
        self.failure = failure
    }

    /// Passing runs over all runs, as Xcode reports it.
    public var applePassRate: Double {
        runs.isEmpty ? 0 : Double(runs.count(where: \.passed)) / Double(runs.count)
    }

    /// Passing runs over complete runs; `nil` when no run completed.
    public var realPassRate: Double? {
        let complete = runs.filter(\.complete)
        return complete.isEmpty ? nil : Double(complete.count(where: \.passed)) / Double(complete.count)
    }

    /// Read from the tag at the end of the name. A test without a result is always required.
    public var kind: EvaluationKind { isTestWithoutResult ? .required : EvaluationKind(evaluationName: name) }

    /// A failed test whose failure no evaluation result shows: `name` is the test's identifier and `failure` what it failed with.
    var isTestWithoutResult: Bool { runs.isEmpty && failure != nil }

    public var completeRunCount: Int { runs.count(where: \.complete) }

    public var didNotStartCount: Int { runs.count { !$0.started } }

    public var answeredWithoutToolCount: Int { runs.count(where: \.answeredWithoutTool) }

    /// Complete runs whose reply check failed: in a negative control, every complete run should be one.
    public var replyFailedCompleteCount: Int { runs.count { $0.complete && !$0.replyPassed } }
}

extension EvalReport {
    enum CodingKeys: String, CodingKey {
        case name, kind, runs, unmatchedOutcomes, failure, controlProof
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try container.decode(String.self, forKey: .name),
            runs: try container.decode([EvalRun].self, forKey: .runs),
            unmatchedOutcomes: try container.decode([String].self, forKey: .unmatchedOutcomes),
            failure: try container.decodeIfPresent(String.self, forKey: .failure)
        )
    }

    /// Writes `kind` and `controlProof` too, derived from the name and the runs, so JSON readers needn't parse
    /// the tag or the outcomes.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(kind, forKey: .kind)
        try container.encode(runs, forKey: .runs)
        try container.encode(unmatchedOutcomes, forKey: .unmatchedOutcomes)
        try container.encodeIfPresent(failure, forKey: .failure)
        try container.encodeIfPresent(controlProof, forKey: .controlProof)
    }
}

public enum EvalSummaryError: Error, Equatable {
    case malformed(file: String)
    case noEvaluations(path: String)
}
