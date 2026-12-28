import Foundation

/// The errors inside an error. Networking libraries wrap what `URLSession` threw in a type of their own, such as
/// Alamofire's `AFError.sessionTaskFailed(error:)`, so the outer error alone doesn't say the network failed.
enum WrappedErrors {
    /// Libraries wrap one another (Moya wraps Alamofire), but not deeply. The limit also ends a cycle.
    static let depthLimit = 5

    /// The first failure `classify` finds in the errors `error` wraps, nearest first.
    static func failure(
        in error: any Error, depth: Int = 1, classify: (any Error) -> ToolFailure?
    ) -> ToolFailure? {
        guard depth <= depthLimit else { return nil }
        let wrapped = direct(in: error)
        for inner in wrapped {
            if let failure = classify(inner) { return failure }
        }
        for inner in wrapped {
            if let failure = failure(in: inner, depth: depth + 1, classify: classify) { return failure }
        }
        return nil
    }

    /// The errors `error` declares as its cause, then those it stores: a property, or an enum case's payload.
    private static func direct(in error: any Error) -> [any Error] {
        (error as NSError).underlyingErrors + Mirror(reflecting: error).children.flatMap { child in
            if let inner = child.value as? any Error { return [inner] }
            let payload = Mirror(reflecting: child.value)
            guard payload.displayStyle == .tuple else { return [] }
            return payload.children.compactMap { $0.value as? any Error }
        }
    }
}
