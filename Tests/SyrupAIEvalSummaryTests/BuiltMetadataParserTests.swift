import Foundation
import Testing
@testable import SyrupAIEvalSummary

private let toolProtocol = "com.apple.link.systemProtocol.ToolIntent"

/// The keys the parser reads in one action, each with the JSON a build writes for it.
private let actionKeys: [String: String] = [
    "identifier": #""GetCartIntent""#,
    "title": #"{"alternatives":[],"key":"Get Cart"}"#,
    "descriptionMetadata": #"{"descriptionText":{"alternatives":[],"key":"Says what is in the cart."},"searchKeywords":[]}"#,
    "systemProtocols": #"["\#(toolProtocol)"]"#,
    "outputFlags": "4",
    "outputType": #"{"primitive":{"wrapper":{"typeIdentifier":0}}}"#,
    "parameters": "[]",
]

/// Metadata with one action, filed under `GetCartIntent`: `actionKeys` with `key` holding `json`, or without `key`
/// when `json` is nil.
private func metadata(_ key: String, _ json: String?) -> Data {
    var keys = actionKeys
    keys[key] = json
    let action = keys.sorted { $0.key < $1.key }.map { #""\#($0.key)":\#($0.value)"# }.joined(separator: ",")
    return Data(#"{"actions":{"GetCartIntent":{\#(action)}}}"#.utf8)
}

private func intent(_ key: String, _ json: String?) throws -> BuiltIntent {
    let intents = try #require(BuiltMetadataParser.intents(in: metadata(key, json)))
    #expect(intents.count == 1)
    return try #require(intents.first)
}

struct BuiltMetadataParserTests {
    @Test func readsTheExampleAppsWholeFile() throws {
        #expect(BuiltMetadataParser.intents(in: try BuildFixture.exampleApp.data) == [BuiltIntents.cart])
    }

    @Test func readsEveryIntentOfABuildInTheOrderOfItsIdentifiers() throws {
        #expect(BuiltMetadataParser.intents(in: try BuildFixture.probeTools.data) == BuiltIntents.probe)
    }

    @Test func readsABuildWhoseIntentIsNotATool() throws {
        let intents = BuiltMetadataParser.intents(in: try BuildFixture.exampleWithoutTheToolMarking.data)
        #expect(intents == [BuiltIntents.cartWithoutTheToolMarking])
    }

    @Test func readsTheKeysOfOneAction() throws {
        #expect(BuiltMetadataParser.intents(in: metadata("identifier", actionKeys["identifier"])) == [
            BuiltIntent(
                identifier: "GetCartIntent", title: "Get Cart", description: "Says what is in the cart.", parameters: [],
                isTool: true, speaks: true, returnsValue: true
            ),
        ])
    }

    @Test(arguments: [
        ("[]", false),
        (#"["\#(toolProtocol)"]"#, true),
        (#"["com.apple.link.systemProtocol.Cancellable","\#(toolProtocol)"]"#, true),
        (#"[{"empty":{}},"\#(toolProtocol)"]"#, true),
        (#"["com.apple.link.systemProtocol.OpenEntity"]"#, false),
        (#"["com.apple.link.systemProtocol.toolintent"]"#, false),
        (#"["\#(toolProtocol).Other"]"#, false),
    ])
    func aToolIsAnActionWhoseSystemProtocolsHoldTheToolProtocol(systemProtocols: String, isTool: Bool) throws {
        #expect(try intent("systemProtocols", systemProtocols).isTool == isTool)
    }

    @Test(arguments: [
        (0, false), (1, false), (2, false), (3, false), (4, true), (5, true), (6, true), (7, true), (8, false),
        (12, true), (251, false), (255, true), (1024, false), (1028, true),
    ])
    func aToolSpeaksWhenTheFourBitOfItsOutputFlagsIsSet(outputFlags: Int, speaks: Bool) throws {
        #expect(try intent("outputFlags", String(outputFlags)).speaks == speaks)
    }

    @Test(arguments: [
        (nil, false),
        ("null", false),
        (#"{"primitive":{"wrapper":{"typeIdentifier":0}}}"#, true),
        (#"{"entity":{"wrapper":{"typeName":"OrderEntity"}}}"#, true),
        ("{}", true),
        (#""String""#, true),
    ] as [(String?, Bool)])
    func aToolReturnsAValueWhenItsOutputTypeIsNotNull(outputType: String?, returnsValue: Bool) throws {
        #expect(try intent("outputType", outputType).returnsValue == returnsValue)
    }

    @Test(arguments: [(0, nil), (0, "null"), (4, nil), (4, "null")] as [(Int, String?)])
    func speakingAndReturningAValueAreReadApart(outputFlags: Int, outputType: String?) throws {
        var keys = actionKeys
        keys["outputFlags"] = String(outputFlags)
        keys["outputType"] = outputType
        let action = keys.map { #""\#($0.key)":\#($0.value)"# }.joined(separator: ",")
        let intents = try #require(BuiltMetadataParser.intents(in: Data(#"{"actions":{"GetCartIntent":{\#(action)}}}"#.utf8)))
        #expect(intents.map(\.speaks) == [outputFlags == 4])
        #expect(intents.map(\.returnsValue) == [false])
    }

    @Test(arguments: [
        (nil, nil),
        ("null", nil),
        (#"{"searchKeywords":[]}"#, nil),
        (#"{"descriptionText":null}"#, nil),
        (#"{"descriptionText":{"key":""}}"#, nil),
        (#"{"descriptionText":{"key":" \n\t"}}"#, nil),
        (#"{"descriptionText":{"key":"Says pong."}}"#, "Says pong."),
        (#"{"descriptionText":{"key":"Lists the orders.\nNewest first."}}"#, "Lists the orders.\nNewest first."),
    ] as [(String?, String?)])
    func theDescriptionIsItsTextOrNone(descriptionMetadata: String?, description: String?) throws {
        #expect(try intent("descriptionMetadata", descriptionMetadata).description == description)
    }

    @Test(arguments: [
        (#"{"name":"limit"}"#, false),
        (#"{"name":"limit","parameterDescription":null}"#, false),
        (#"{"name":"limit","parameterDescription":{"key":""}}"#, false),
        (#"{"name":"limit","parameterDescription":{"key":"  "}}"#, false),
        (#"{"name":"limit","parameterDescription":{"alternatives":[],"key":"How many to list, like 5."}}"#, true),
    ])
    func aParameterHasADescriptionWhenItsTextIsNotBlank(parameter: String, hasDescription: Bool) throws {
        #expect(try intent("parameters", "[\(parameter)]").parameters == [.init(name: "limit", hasDescription: hasDescription)])
    }

    /// An intent that conforms to a schema of the system declares no title, and the build then writes none.
    @Test(arguments: [nil, "null"] as [String?])
    func anIntentWithoutATitleIsStillRead(title: String?) throws {
        let intent = try intent("title", title)
        #expect(intent.title == nil)
        #expect(intent.identifier == "GetCartIntent")
    }

    @Test(arguments: [
        (#"{"key":"Get Cart"}"#, "Get Cart"),
        (#"{"key":"Get Cart","defaultValue":null}"#, "Get Cart"),
        (#"{"key":"cart.title","defaultValue":"Get Cart Total"}"#, "Get Cart Total"),
    ])
    func aTextIsItsDefaultValueOrElseItsKey(json: String, expected: String) throws {
        #expect(try intent("title", json).title == expected)
        #expect(try intent("descriptionMetadata", #"{"descriptionText":\#(json)}"#).description == expected)
    }

    @Test func aBlankDefaultValueIsNoDescription() throws {
        let blank = #"{"key":"cart.description","defaultValue":" "}"#
        #expect(try intent("descriptionMetadata", #"{"descriptionText":\#(blank)}"#).description == nil)
        #expect(try intent("parameters", #"[{"name":"limit","parameterDescription":\#(blank)}]"#).parameters
            == [.init(name: "limit", hasDescription: false)])
    }

    @Test func parametersKeepTheOrderOfTheBuild() throws {
        let parameters = #"[{"name":"query","title":{"key":"Search Text"}},{"name":"limit"},{"name":"category"}]"#
        #expect(try intent("parameters", parameters).parameters.map(\.name) == ["query", "limit", "category"])
    }

    @Test(arguments: [(nil, "GetCartIntent"), ("null", "GetCartIntent"), (#""CartIntent""#, "CartIntent")] as [(String?, String)])
    func anIntentGoesByItsIdentifierOrByTheNameItIsFiledUnder(identifier: String?, expected: String) throws {
        #expect(try intent("identifier", identifier).identifier == expected)
    }

    @Test func intentsComeInTheOrderOfTheirIdentifiers() throws {
        let action = actionKeys.filter { $0.key != "identifier" }.map { #""\#($0.key)":\#($0.value)"# }.joined(separator: ",")
        let names = ["SearchIntent", "AddIntent", "addIntent", "GetCartIntent"]
        let actions = names.map { #""\#($0)":{\#(action)}"# }.joined(separator: ",")
        let intents = try #require(BuiltMetadataParser.intents(in: Data(#"{"actions":{\#(actions)}}"#.utf8)))
        #expect(intents.map(\.identifier) == ["AddIntent", "GetCartIntent", "SearchIntent", "addIntent"])
    }

    @Test func readsOnlyTheKeysItNeeds() throws {
        let action = actionKeys.map { #""\#($0.key)":\#($0.value)"# }.joined(separator: ",")
        let text = #"{"version":"two","entities":"not read","generator":7,"actions":{"GetCartIntent":{"#
            + #""mangledTypeName":7,"visibilityMetadata":"not read","presentationStyle":[],\#(action)}}}"#
        #expect(BuiltMetadataParser.intents(in: Data(text.utf8)) == BuiltMetadataParser.intents(in: metadata("outputFlags", "4")))
        #expect(BuiltMetadataParser.intents(in: Data(text.utf8))?.count == 1)
    }

    @Test func aBuildThatDeclaresNoIntentHasNone() {
        #expect(BuiltMetadataParser.intents(in: Data(#"{"actions":{},"entities":{}}"#.utf8)) == [])
    }

    @Test(arguments: [
        "", "not json", "[]", "{}", "7", #"{"actions":null}"#, #"{"actions":[]}"#, #"{"actions":"none"}"#,
        #"{"actions":{"GetCartIntent":"not an action"}}"#, #"{"actions":{"GetCartIntent":[]}}"#,
        #"{"actions":{"GetCartIntent":null}}"#,
    ])
    func aFileThatIsNotMetadataIsNotRead(text: String) {
        #expect(BuiltMetadataParser.intents(in: Data(text.utf8)) == nil)
    }

    static let unknownLayouts: [(String, String?)] = [
        ("identifier", "7"),
        ("identifier", #"{"key":"GetCartIntent"}"#),
        ("title", #""Get Cart""#),
        ("title", "{}"),
        ("title", #"{"key":7}"#),
        ("title", #"{"key":"cart.title","defaultValue":7}"#),
        ("descriptionMetadata", #""Says what is in the cart.""#),
        ("descriptionMetadata", #"{"descriptionText":"Says what is in the cart."}"#),
        ("descriptionMetadata", #"{"descriptionText":{}}"#),
        ("descriptionMetadata", #"{"descriptionText":{"key":7}}"#),
        ("systemProtocols", nil),
        ("systemProtocols", "null"),
        ("systemProtocols", #""\#(toolProtocol)""#),
        ("systemProtocols", "{}"),
        ("outputFlags", nil),
        ("outputFlags", "null"),
        ("outputFlags", #""4""#),
        ("outputFlags", "4.5"),
        ("outputFlags", "[4]"),
        ("parameters", nil),
        ("parameters", "null"),
        ("parameters", "{}"),
        ("parameters", #"["limit"]"#),
        ("parameters", "[{}]"),
        ("parameters", #"[{"name":7}]"#),
        ("parameters", #"[{"name":"limit","parameterDescription":"How many to list."}]"#),
        ("parameters", #"[{"name":"limit","parameterDescription":{}}]"#),
        ("parameters", #"[{"name":"limit","parameterDescription":{"key":7}}]"#),
    ]

    @Test(arguments: unknownLayouts)
    func aKeyInALayoutItDoesNotKnowStopsTheReading(key: String, json: String?) {
        #expect(BuiltMetadataParser.intents(in: metadata(key, json)) == nil)
    }
}
