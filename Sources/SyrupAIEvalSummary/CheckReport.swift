/// What a check found in a built app that has App Intents metadata, and how it reads.
struct CheckReport {
    enum AppleFindings: Equatable {
        case findings([AnalyzerFinding])
        case skipped(reason: String)
    }

    static let previewHint = "This build was probably made without SIRI_AI_PREVIEW=1."

    let appName: String
    let intents: [BuiltIntent]
    /// The intents the caller asked for by name.
    let expected: [String]
    /// The intents of the tools declaration.
    let declared: [String]
    let apple: AppleFindings

    var tools: [BuiltIntent] { intents.filter(\.isTool) }

    var problems: [String] {
        let missing = (declared + expected).reduce(into: [String]()) { distinct, name in
            if !distinct.contains(name) { distinct.append(name) }
        }.compactMap(problem)
        return (tools.isEmpty ? ["No intent of this app is a tool. Mark the ones Siri should call with @AppIntent(.tool)."] : [])
            + missing
    }

    private func problem(with name: String) -> String? {
        guard let intent = intents.first(where: { $0.identifier == name }) else { return "\(name) is not in the build." }
        return intent.isTool ? nil : "\(name) is in the build but is not a tool. Mark it with @AppIntent(.tool)."
    }

    private var hasNoDeclaredTool: Bool {
        !declared.isEmpty && !tools.contains { declared.contains($0.identifier) }
    }

    var text: String {
        let count = tools.isEmpty ? "No tools" : tools.count == 1 ? "1 tool" : "\(tools.count) tools"
        let hint = hasNoDeclaredTool ? ["  \(Self.previewHint)"] : []
        let sections = [["\(count) for Siri in \(appName)"]]
            + tools.map(lines)
            + [section("Problems", problems) + hint, appleSection, [Self.closing]]
        return sections.map { $0.joined(separator: "\n") }.joined(separator: "\n\n") + "\n"
    }

    private func lines(for tool: BuiltIntent) -> [String] {
        let parameters = tool.parameters.map { $0.hasDescription ? $0.name : "\($0.name) (no description)" }
        return [
            "\(tool.identifier): \(tool.title?.onOneLine ?? "no title")",
            "  Description: \(tool.description?.onOneLine ?? "none")",
            "  Parameters: \(parameters.isEmpty ? "none" : parameters.joined(separator: ", "))",
            "  Speaks its answer: \(tool.speaks ? "yes, so Siri will not chain it" : "no")",
            "  Returns a value: \(tool.returnsValue ? "yes" : "no")",
        ]
    }

    private var appleSection: [String] {
        switch apple {
        case .findings(let findings):
            section("Apple's findings", findings.map { finding in
                let subject = finding.subject.map { " \($0)" } ?? ""
                let fix = finding.fix.map { "\n    Fix: \($0.onOneLine)" } ?? ""
                return "\(finding.rule)\(subject): \(finding.message.onOneLine)\(fix)"
            })
        case .skipped(let reason):
            ["Apple's findings: skipped, because sirimetadataanalyzer gave none: \(reason)"]
        }
    }

    private func section(_ title: String, _ items: [String]) -> [String] {
        items.isEmpty ? ["\(title): none"] : ["\(title):"] + items.map { "  - \($0)" }
    }

    private static let closing = "A build can't show whether Siri will use these tools. That also depends on the Siri"
        + " settings, language and region of the device and on Siri's usage limit. The kit's own rules don't read"
        + " extensions, App Clips or watch apps."
}
