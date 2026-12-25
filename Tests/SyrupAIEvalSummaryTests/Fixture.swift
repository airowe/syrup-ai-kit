import Foundation
@testable import SyrupAIEvalSummary

enum Fixture: String, CaseIterable {
    case cartAllPass = "cart-all-pass"
    case cartNegativeControl = "cart-negative-control"
    case cartWithIncomplete = "cart-with-incomplete"
    case orderOneIncomplete = "order-one-incomplete"
    case noToolExpected = "no-tool-expected"
    case cartAfterSayingYes = "cart-after-saying-yes"
    /// Five rows written by hand in the shape of a real run whose app crashed at launch: each has a null
    /// `Response` and a `SubjectInferenceError`.
    case cartDidNotStart = "cart-did-not-start"
    /// Four rows that passed and, fourth of the five, one that did not start. Written by hand in the same shape.
    case cartOneDidNotStart = "cart-one-did-not-start"

    var url: URL {
        Bundle.module.url(forResource: rawValue, withExtension: "xcevalresult", subdirectory: "Fixtures")!
    }

    func report() throws -> EvalReport { try EvalResultParser.parse(contentsOf: url) }
}

func makeTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "syrup-ai-eval-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
