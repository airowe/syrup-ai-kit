import Foundation

public enum EvalResultParser {
    static let incompleteMarker = "the run ended before all of its results arrived"
    static let noErrorRecorded = "no error was recorded"
    static let resultExtension = "xcevalresult"

    public static func parse(contentsOf url: URL) throws(EvalSummaryError) -> EvalReport {
        let malformed = EvalSummaryError.malformed(file: url.lastPathComponent)
        do {
            let file = try JSONDecoder().decode(ResultFile.self, from: Data(contentsOf: url))
            return EvalReport(name: file.evaluationID, runs: try file.results.map(run(from:)))
        } catch {
            throw malformed
        }
    }

    /// Every `.xcevalresult` under `url`, at any depth, in path order.
    public static func parseDirectory(_ url: URL) throws(EvalSummaryError) -> [EvalReport] {
        let files = (FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?.allObjects ?? [])
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == resultExtension }
            .sorted { $0.path < $1.path }
        guard !files.isEmpty else { throw .noEvaluations(path: url.path) }
        var reports: [EvalReport] = []
        for file in files {
            reports.append(try parse(contentsOf: file))
        }
        return reports
    }

    static func run(from result: ResultFile.Result) throws -> EvalRun {
        guard case .started(let intents, let siriResponse, let response) = result else {
            return .didNotStart(error: result.error ?? noErrorRecorded)
        }
        let turns = self.turns(in: try JSONSerialization.jsonObject(with: Data(response.value.utf8)) as? [String: Any] ?? [:])

        var outcomes: [String: [String]] = [:]
        for turn in turns {
            for (key, value) in turn where key.hasSuffix("Intent Call") {
                for (intent, outcome) in value as? [String: String] ?? [:] {
                    outcomes[intent.replacing(/^·\s*/, with: ""), default: []].append(outcome)
                }
            }
        }
        let replies = turns.compactMap { turn in
            turn.first { $0.key.hasSuffix("Siri Response") }.flatMap { $0.value as? String }.map(unquote)
        }

        let incomplete = outcomes.values.joined().contains { $0.contains(incompleteMarker) }
            || replies.contains { $0.contains(incompleteMarker) }
        return EvalRun(
            toolCalls: outcomes.mapValues { $0.contains("Yes") },
            reply: replies.last,
            intentsPassed: passed(intents.kind),
            replyPassed: passed(siriResponse.kind),
            incomplete: incomplete
        )
    }

    /// The `Turn N` entries of a run's response, in turn order.
    static func turns(in response: [String: Any]) -> [[String: Any]] {
        response
            .compactMap { key, value -> (Int, [String: Any])? in
                guard let match = key.wholeMatch(of: /Turn (\d+)/), let number = Int(match.1),
                      let turn = value as? [String: Any] else { return nil }
                return (number, turn)
            }
            .sorted { $0.0 < $1.0 }
            .map(\.1)
    }

    static func passed(_ kind: String) -> Bool { kind == "pass" || kind == "ignore" }

    static func unquote(_ text: String) -> String {
        guard text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") else { return text }
        return String(text.dropFirst().dropLast())
    }
}

struct ResultFile: Decodable {
    let evaluationID: String
    let results: [Result]

    enum Result: Decodable {
        case started(intents: Score, siriResponse: Score, response: Value)
        /// The harness threw before Siri was asked, so the row has no response and its scores mean nothing.
        case didNotStart(error: String?)

        enum CodingKeys: String, CodingKey {
            case intents = "Intents"
            case siriResponse = "Siri Response"
            case response = "Response"
            case subjectInferenceError = "SubjectInferenceError"
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let error = try container.decodeIfPresent(ErrorText.self, forKey: .subjectInferenceError) {
                self = .didNotStart(error: error.text)
            } else if container.contains(.response), try container.decodeNil(forKey: .response) {
                self = .didNotStart(error: nil)
            } else {
                self = .started(
                    intents: try container.decode(Score.self, forKey: .intents),
                    siriResponse: try container.decode(Score.self, forKey: .siriResponse),
                    response: try container.decode(Value.self, forKey: .response)
                )
            }
        }

        var error: String? {
            guard case .didNotStart(let error) = self else { return nil }
            return error
        }
    }

    struct Score: Decodable { let kind: String }
    struct Value: Decodable { let value: String }

    /// The text of a `SubjectInferenceError`; nil when it holds anything but text, or none.
    struct ErrorText: Decodable {
        let text: String?

        init(from decoder: any Decoder) throws {
            let text = try? decoder.singleValueContainer().decode(String.self)
            self.text = text.flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
        }
    }
}
