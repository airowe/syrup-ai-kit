import Foundation

/// A test that `xcresulttool get test-results tests` reports as failed, or one argument it failed with.
package struct FailedTest: Equatable, Sendable {
    package let identifier: String
    package let identifierURL: String?
    /// The arguments it failed with, as the tool prints them; nil when the tool names none.
    package let arguments: String?
    /// Its distinct failure messages, in the order the tool lists them.
    package let messages: [String]

    package init(identifier: String, identifierURL: String? = nil, arguments: String? = nil, messages: [String] = []) {
        self.identifier = identifier
        self.identifierURL = identifierURL
        self.arguments = arguments
        self.messages = messages
    }

    var name: String { arguments.map { "\(identifier) [\($0.onOneLine)]" } ?? identifier }

    /// The messages on one line, each without its line breaks and its closing full stop, so that they read as
    /// part of a sentence; nil when the test recorded none.
    package var failureText: String? {
        var lines: [String] = []
        for message in messages {
            var line = message.onOneLine
            while line.hasSuffix(".") { line.removeLast() }
            line = line.trimmingCharacters(in: .whitespaces)
            if !line.isEmpty, !lines.contains(line) { lines.append(line) }
        }
        return lines.isEmpty ? nil : lines.joined(separator: "; ")
    }
}

/// Reads the output of `xcresulttool get test-results tests`: only the keys named here, whatever else it holds.
package enum TestResultsParser {
    /// The failed tests, in the tool's order; nil when `data` is not that output.
    package static func failedTests(in data: Data) -> [FailedTest]? {
        guard let output = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nodes = output["testNodes"] as? [Any]
        else { return nil }
        return failedTests(among: nodes)
    }

    private static func failedTests(among nodes: [Any]) -> [FailedTest] {
        nodes.compactMap { $0 as? [String: Any] }.flatMap { node -> [FailedTest] in
            let children = node["children"] as? [Any] ?? []
            guard node["nodeType"] as? String == "Test Case" else { return failedTests(among: children) }
            guard node["result"] as? String == "Failed",
                  let identifier = node["nodeIdentifier"] as? String ?? node["name"] as? String
            else { return [] }
            let url = node["nodeIdentifierURL"] as? String
            let failures = failedArguments(among: children)
            guard !failures.isEmpty else {
                let messages = distinct(failureMessages(among: children))
                return [FailedTest(identifier: identifier, identifierURL: url, messages: messages)]
            }
            let shared = failureMessages(among: children, inArguments: false)
            return distinct(failures.map(\.arguments)).map { arguments in
                let own = failures.filter { $0.arguments == arguments }.flatMap(\.messages)
                return FailedTest(
                    identifier: identifier, identifierURL: url, arguments: arguments, messages: distinct(shared + own)
                )
            }
        }
    }

    private static func distinct(_ texts: [String]) -> [String] {
        texts.reduce(into: []) { distinct, text in
            if !distinct.contains(text) { distinct.append(text) }
        }
    }

    /// The arguments a test failed with. They sit under the test itself or under the device it ran on.
    private static func failedArguments(among nodes: [Any]) -> [(arguments: String, messages: [String])] {
        nodes.compactMap { $0 as? [String: Any] }.flatMap { node -> [(arguments: String, messages: [String])] in
            let children = node["children"] as? [Any] ?? []
            guard node["nodeType"] as? String == "Arguments" else { return failedArguments(among: children) }
            guard node["result"] as? String == "Failed", let arguments = node["name"] as? String else { return [] }
            return [(arguments, failureMessages(among: children))]
        }
    }

    /// A failure sits under the test itself, or under the argument, the repetition or the device it failed with.
    private static func failureMessages(among nodes: [Any], inArguments: Bool = true) -> [String] {
        nodes.compactMap { $0 as? [String: Any] }.flatMap { node -> [String] in
            guard inArguments || node["nodeType"] as? String != "Arguments" else { return [] }
            let nested = failureMessages(among: node["children"] as? [Any] ?? [], inArguments: inArguments)
            guard node["nodeType"] as? String == "Failure Message", let message = node["name"] as? String else { return nested }
            return [message] + nested
        }
    }
}

extension String {
    /// The text with each line break, and the white space around it, turned into one space.
    var onOneLine: String {
        split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
