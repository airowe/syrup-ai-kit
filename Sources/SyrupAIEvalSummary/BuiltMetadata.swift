import Foundation

/// An intent of a built app, as its App Intents metadata records it.
package struct BuiltIntent: Equatable, Sendable {
    package struct Parameter: Equatable, Sendable {
        package let name: String
        package let hasDescription: Bool

        package init(name: String, hasDescription: Bool) {
            self.name = name
            self.hasDescription = hasDescription
        }
    }

    package let identifier: String
    /// nil for an intent that declares none, such as one that conforms to a schema of the system.
    package let title: String?
    package let description: String?
    package let parameters: [Parameter]
    /// Siri can call it.
    package let isTool: Bool
    /// It answers with a dialog, which ends Siri's turn, so Siri will not chain it with another tool.
    package let speaks: Bool
    package let returnsValue: Bool

    package init(
        identifier: String, title: String?, description: String?, parameters: [Parameter], isTool: Bool, speaks: Bool,
        returnsValue: Bool
    ) {
        self.identifier = identifier
        self.title = title
        self.description = description
        self.parameters = parameters
        self.isTool = isTool
        self.speaks = speaks
        self.returnsValue = returnsValue
    }
}

/// Reads `Metadata.appintents/extract.actionsdata`, the file a build writes for the system: only the keys named
/// here, whatever else it holds. The file is undocumented, so a key that is there in another shape than the one
/// known here stops the reading; guessing would print a tool list that is wrong.
package enum BuiltMetadataParser {
    /// The system protocol of an intent Siri can call as a tool.
    static let toolProtocol = "com.apple.link.systemProtocol.ToolIntent"
    /// The bit of `outputFlags` a build sets for an intent that answers with a dialog. The other bits are not read.
    static let dialogFlag = 4

    /// The intents of a build, in the order of their identifiers; nil when `data` is not in the layout the kit knows.
    package static func intents(in data: Data) -> [BuiltIntent]? {
        try? read(data)
    }

    private struct UnknownLayout: Error {}

    private static func read(_ data: Data) throws -> [BuiltIntent] {
        let metadata = try object(JSONSerialization.jsonObject(with: data))
        let actions = try object(required("actions", in: metadata))
        return try actions
            .map { name, action in try intent(filedUnder: name, object(action)) }
            .sorted { $0.identifier < $1.identifier }
    }

    private static func intent(filedUnder name: String, _ action: [String: Any]) throws -> BuiltIntent {
        let systemProtocols: [Any] = try cast(required("systemProtocols", in: action))
        let outputFlags: Int = try cast(required("outputFlags", in: action))
        let parameters: [Any] = try cast(required("parameters", in: action))
        let description = try present("descriptionMetadata", in: action)
            .flatMap { try present("descriptionText", in: object($0)) }
            .map(text)
        return BuiltIntent(
            identifier: try present("identifier", in: action).map(cast) ?? name,
            title: try present("title", in: action).map(text),
            description: description.flatMap(notBlank),
            parameters: try parameters.map(parameter),
            isTool: systemProtocols.contains { $0 as? String == toolProtocol },
            speaks: outputFlags & dialogFlag != 0,
            returnsValue: present("outputType", in: action) != nil
        )
    }

    private static func parameter(_ value: Any) throws -> BuiltIntent.Parameter {
        let parameter = try object(value)
        let description = try present("parameterDescription", in: parameter).map(text)
        return BuiltIntent.Parameter(
            name: try cast(required("name", in: parameter)), hasDescription: description.flatMap(notBlank) != nil
        )
    }

    /// The text of a localized string: its default value, or else its `key`, which is the text itself when the code
    /// gives no key of its own. A text that only a string catalog holds is not in the file.
    private static func text(_ value: Any) throws -> String {
        let string = try object(value)
        return try cast(present("defaultValue", in: string) ?? required("key", in: string))
    }

    private static func notBlank(_ text: String) -> String? {
        text.allSatisfy(\.isWhitespace) ? nil : text
    }

    /// What `key` holds; nil when the key is missing or holds null, which a build writes for "none".
    private static func present(_ key: String, in object: [String: Any]) -> Any? {
        object[key].flatMap { $0 is NSNull ? nil : $0 }
    }

    private static func required(_ key: String, in object: [String: Any]) throws -> Any {
        guard let value = present(key, in: object) else { throw UnknownLayout() }
        return value
    }

    private static func object(_ value: Any) throws -> [String: Any] {
        try cast(value)
    }

    private static func cast<Value>(_ value: Any) throws -> Value {
        guard let value = value as? Value else { throw UnknownLayout() }
        return value
    }
}
