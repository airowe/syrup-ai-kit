/// Lets one caller at a time through for each key, in the order they asked.
@MainActor package final class OneAtATime {
    /// The callers waiting behind the one that is running, for each key that has one running.
    private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]

    package init() {}

    /// Runs `body` once every earlier caller with the same key is done, whether it returned or threw.
    package func run<Value>(_ key: String, _ body: @MainActor () async throws -> Value) async rethrows -> Value {
        if waiting[key] == nil {
            waiting[key] = []
        } else {
            await withCheckedContinuation { waiting[key]?.append($0) }
        }
        defer {
            if waiting[key]?.isEmpty == false {
                waiting[key]?.removeFirst().resume()
            } else {
                waiting[key] = nil
            }
        }
        return try await body()
    }
}
