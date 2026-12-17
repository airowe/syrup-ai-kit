import AppIntents

/// A query that lets Siri find one of your records by what the person said.
/// Write `search` and `records(ids:)`; SiriAIKit writes the methods Siri calls.
public protocol SiriRecordQuery: EntityStringQuery where Result == [Entity] {
    /// Gives the lookup its time budget and failure handling, like a tool.
    static var tool: SiriTool { get }
    /// How many matches Siri gets for one search. Default 5.
    static var maxMatches: Int { get }
    /// Your records whose names match what the person said, best match first.
    func search(_ text: String) async throws -> [Entity]
    /// Your records with these ids, in any order. Leave out ids that no longer exist.
    func records(ids: [Entity.ID]) async throws -> [Entity]
}

extension SiriRecordQuery {
    public static var maxMatches: Int { 5 }

    public func entities(matching string: String) async throws -> [Entity] {
        try await search(string)
    }

    public func entities(for identifiers: [Entity.ID]) async throws -> [Entity] {
        try await records(ids: identifiers)
    }

    public func suggestedEntities() async throws -> [Entity] { [] }
}
