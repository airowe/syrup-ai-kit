/// What one call to a tool did. `SiriTool` gives one to `onCall` when the call ends.
public struct ToolCall: Sendable {
    /// The tool's name: the one the call was given, or the name of the file that made it ("GetCartIntent").
    public let tool: String
    /// "succeeded", "timed out", "unreachable" or "failed": the word the call starts with in the outcome log.
    public let outcome: String
    /// Why the call failed, or `nil` when it succeeded.
    public let failure: ToolFailure?
    /// How long the call took. When it ran past the tool's timeout, this is about the timeout.
    public let seconds: Double
    /// What the operation passed to `ToolOutcomeLog.note(_:)`, as written.
    public let notes: [String]
    /// The error the operation threw, as `String(describing:)` prints it. `nil` when the call succeeded, and
    /// when it ran out of time or Siri cancelled it, because then nothing was thrown.
    ///
    /// This is the whole error, so it may hold private data: a response body, or a URL with a token in it.
    /// The outcome log never stores it. Before you log it or send it anywhere, treat it as you would the
    /// error itself.
    public let error: String?

    public init(
        tool: String, outcome: String, failure: ToolFailure?, seconds: Double, notes: [String], error: String?
    ) {
        self.tool = tool
        self.outcome = outcome
        self.failure = failure
        self.seconds = seconds
        self.notes = notes
        self.error = error
    }
}
