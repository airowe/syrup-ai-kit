import Foundation
import Testing
@testable import SyrupAIEvalSummary

private let metadataPath = "Metadata.appintents/extract.actionsdata"
private let macMetadataPath = "Contents/Resources/\(metadataPath)"
private let closing = """

    A build can't show whether Siri will use these tools. That also depends on the Siri settings, language and region of \
    the device and on Siri's usage limit. The kit's own rules don't read extensions, App Clips or watch apps.

    """
private let exampleTools = """
    1 tool for Siri in Shop.app

    GetCartIntent: Get Cart
      Description: Tells the person what is in their shopping cart and what it costs.
      Parameters: none
      Speaks its answer: yes, so Siri will not chain it
      Returns a value: yes

    """
private let noProblems = "\nProblems: none\n"
private let noFindings = "\nApple's findings: none\n"
private let previewHint = "This build was probably made without SIRI_AI_PREVIEW=1."

/// A folder with an app in it, removed when the test is done with it.
private final class BuildFolder {
    let url: URL

    init() throws { url = try makeTemporaryDirectory() }

    deinit { try? FileManager.default.removeItem(at: url) }

    func write(_ data: Data, to path: String) throws -> String {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        return file.path
    }

    func app(_ name: String = "Shop.app", holding data: Data?, at path: String = metadataPath) throws -> String {
        let app = url.appending(path: name)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        if let data { _ = try write(data, to: "\(name)/\(path)") }
        return app.path
    }

    func declaration(_ text: String) throws -> String { try write(Data(text.utf8), to: "siri-tools.json") }
}

private func check(
    _ path: String, _ options: String..., findings: BuildFixture = .exampleAppFindings
) throws -> CommandResult {
    let output = AnalyzerOutput(output: try findings.data)
    return try #require(CheckCommand(arguments: [path] + options)).run { app in
        #expect(app == path)
        return output
    }
}

struct CheckCommandUntitledIntentTests {
    /// The example's metadata with its title taken out and, unless `isTool`, its tool marking too.
    private func metadata(isTool: Bool) throws -> Data {
        let fixture: BuildFixture = isTool ? .exampleApp : .exampleWithoutTheToolMarking
        var file = try #require(try JSONSerialization.jsonObject(with: fixture.data) as? [String: Any])
        var actions = try #require(file["actions"] as? [String: [String: Any]])
        actions["GetCartIntent"]?["title"] = nil
        file["actions"] = actions
        return try JSONSerialization.data(withJSONObject: file)
    }

    @Test func aToolWithoutATitleSaysSo() throws {
        let folder = try BuildFolder()
        let result = try check(try folder.app(holding: metadata(isTool: true)), "--expect", "GetCartIntent")
        #expect(result.status == 0)
        #expect(result.output.contains("\nGetCartIntent: no title\n"))
    }

    @Test func anIntentWithoutATitleThatIsNotAToolDoesNotStopTheCheck() throws {
        let folder = try BuildFolder()
        let result = try check(try folder.app(holding: metadata(isTool: false)))
        #expect(result.status == 1)
        #expect(result.output.contains("No intent of this app is a tool."))
    }
}

struct CheckCommandArgumentsTests {
    @Test func theAppAloneIsEnough() throws {
        let command = try #require(CheckCommand(arguments: ["Shop.app"]))
        #expect(command.path == "Shop.app")
        #expect(command.expected == [])
        #expect(command.declaration == nil)
        #expect(!command.strict)
    }

    @Test func aRepeatedExpectAddsItsNames() throws {
        let command = try #require(CheckCommand(arguments: ["Shop.app", "--expect", "PayIntent", "--expect", "GetCartIntent,SearchIntent"]))
        #expect(command.expected == ["PayIntent", "GetCartIntent", "SearchIntent"])
    }

    @Test(arguments: [
        ["Shop.app", "--tools", "a.json", "--tools", "b.json"], ["Shop.app", "--expect", "PayIntent", "--expect", ","],
    ])
    func aRepeatedOptionThatWouldDropSomethingIsRefused(arguments: [String]) {
        #expect(CheckCommand(arguments: arguments) == nil)
    }

    @Test func takesEveryOptionInAnyOrder() throws {
        let command = try #require(CheckCommand(
            arguments: ["Shop.app", "--strict", "--tools", "siri-tools.json", "--expect", "GetCartIntent, SearchIntent"]
        ))
        #expect(command.expected == ["GetCartIntent", "SearchIntent"])
        #expect(command.declaration == "siri-tools.json")
        #expect(command.strict)
    }

    @Test(arguments: [
        [], ["--strict"], ["Shop.app", "--expect"], ["Shop.app", "--expect", ""], ["Shop.app", "--expect", " , "],
        ["Shop.app", "--expect", "--strict"], ["Shop.app", "--tools"], ["Shop.app", "--tools", "--strict"],
        ["Shop.app", "--json"], ["Shop.app", "Other.app"],
    ])
    func anythingElseIsAUsageError(arguments: [String]) {
        #expect(CheckCommand(arguments: arguments) == nil)
    }
}

struct CheckCommandTests {
    private let folder: BuildFolder

    init() throws { folder = try BuildFolder() }

    @Test(arguments: [metadataPath, macMetadataPath])
    func anAppWithOneGoodToolPasses(metadata: String) throws {
        let app = try folder.app(holding: try BuildFixture.exampleApp.data, at: metadata)
        #expect(try check(app, "--strict", "--expect", "GetCartIntent") == CommandResult(
            output: exampleTools + noProblems + noFindings + closing, status: 0
        ))
    }

    @Test func listsEachToolAndAppleFindings() throws {
        let app = try folder.app(holding: try BuildFixture.probeTools.data)
        let result = try check(app, findings: .probeToolsFindings)
        #expect(result.status == 0)
        #expect(result.output.hasPrefix("6 tools for Siri in Shop.app\n\nGetBalanceIntent: Get Balance\n"))
        #expect(!result.output.contains("GetQuoteIntent"))
        #expect(result.output.contains("""

            RefreshCartIntent: Refresh Cart
              Description: none
              Parameters: cartId (no description)
              Speaks its answer: no
              Returns a value: no

            SearchProductsIntent: Search Products
              Description: Searches the store's catalog and says how many products match.
              Parameters: query, limit (no description)
              Speaks its answer: yes, so Siri will not chain it
              Returns a value: yes

            """))
        #expect(result.output.contains("""

            Apple's findings:
              - SMA201 RefreshCartIntent: 'RefreshCartIntent' has no description, so Siri only has its title to decide when to \
            use it. Add a 'description' that says what it does and when to use it.
                Fix: Add a 'description' that says what the tool does and when to use it.
              - SMA202 RefreshCartIntent.cartId: Parameter 'cartId'
            """))
        #expect(result.output.contains(noProblems))
    }

    @Test func strictFailsOnAnAppleFinding() throws {
        let app = try folder.app(holding: try BuildFixture.probeTools.data)
        #expect(try check(app, "--strict", findings: .probeToolsFindings).status == 1)
    }

    @Test func aBuildWithoutAToolFails() throws {
        let app = try folder.app(holding: try BuildFixture.exampleWithoutTheToolMarking.data)
        let result = try check(app)
        #expect(result.status == 1)
        #expect(result.output == """
            No tools for Siri in Shop.app

            Problems:
              - No intent of this app is a tool. Mark the ones Siri should call with @AppIntent(.tool).

            """ + noFindings + closing)
    }

    @Test func reportsExpectedIntentsThatAreMissingOrNotTools() throws {
        let app = try folder.app(holding: try BuildFixture.probeTools.data)
        let result = try check(app, "--expect", "GetCartIntent,GetQuoteIntent,PayIntent")
        #expect(result.status == 1)
        #expect(result.output.contains("""

            Problems:
              - GetQuoteIntent is in the build but is not a tool. Mark it with @AppIntent(.tool).
              - PayIntent is not in the build.

            """))
        #expect(!result.output.contains(previewHint))
    }

    @Test func aDeclarationExpectsTheIntentOfEveryEntry() throws {
        let app = try folder.app(holding: try BuildFixture.probeTools.data)
        let declaration = try folder.declaration(#"{"tools":[{"name":"GetCart"},{"name":"Pay","handWritten":true}]}"#)
        let result = try check(app, "--tools", declaration, "--expect", "PayIntent")
        #expect(result.status == 1)
        #expect(result.output.contains("\nProblems:\n  - PayIntent is not in the build.\n\n"))
        #expect(!result.output.contains(previewHint))
    }

    @Test func aBuildWithNoneOfTheDeclaredToolsWasProbablyMadeWithoutThePreview() throws {
        let app = try folder.app(holding: try BuildFixture.probeTools.data)
        let declaration = try folder.declaration(#"{"tools":[{"name":"Pay"},{"name":"Refund"}]}"#)
        let result = try check(app, "--tools", declaration)
        #expect(result.status == 1)
        #expect(result.output.contains("  - RefundIntent is not in the build.\n  \(previewHint)\n"))
    }

    @Test func aBuildWithoutMetadataFailsAndAppleIsNotAsked() throws {
        let app = try folder.app(holding: nil)
        let declaration = try folder.declaration(#"{"tools":[{"name":"GetCart"}]}"#)
        let line = "This build has no App Intents metadata: Siri will see no tools."
        for (options, output) in [([], "\(line)\n"), (["--tools", declaration], "\(line) \(previewHint)\n")] {
            let command = try #require(CheckCommand(arguments: [app, "--strict"] + options))
            let result = command.run { _ in
                Issue.record("Apple's analyzer was run")
                return nil
            }
            #expect(result == CommandResult(output: output, status: 1))
        }
    }

    static let skipped: [(AnalyzerOutput?, String)] = [
        (nil, "it couldn't be started"),
        (
            AnalyzerOutput(output: Data(), errors: "xcrun: noise\nxcrun: error: unable to find utility \"sirimetadataanalyzer\"\n\n"),
            "xcrun: error: unable to find utility \"sirimetadataanalyzer\""
        ),
        (AnalyzerOutput(output: Data("{}".utf8)), "its output couldn't be read"),
        (AnalyzerOutput(output: Data()), "its output couldn't be read"),
    ]

    @Test(arguments: skipped)
    func withoutAppleTheKitsOwnRulesStillRun(analysis: AnalyzerOutput?, reason: String) throws {
        let app = try folder.app(holding: try BuildFixture.exampleApp.data)
        let output = exampleTools + noProblems + "\nApple's findings: skipped, because sirimetadataanalyzer gave none: \(reason)\n" + closing
        let lenient = try #require(CheckCommand(arguments: [app]))
        #expect(lenient.run { _ in analysis } == CommandResult(output: output, status: 0))
        let strict = try #require(CheckCommand(arguments: [app, "--strict"]))
        #expect(strict.run { _ in analysis } == CommandResult(
            output: output, errors: ["--strict needs Apple's findings, and they were skipped"], status: 2
        ))
        let failing = try #require(CheckCommand(arguments: [app, "--strict", "--expect", "PayIntent"]))
        #expect(failing.run { _ in analysis }.status == 1)
    }

    /// The analyzer ends with 0 for a build with findings, and what it printed is what counts.
    @Test func whatTheAnalyzerSaysOnStandardErrorDoesNotHideItsFindings() throws {
        let app = try folder.app(holding: try BuildFixture.exampleApp.data)
        let analysis = AnalyzerOutput(output: try BuildFixture.exampleAppFindings.data, errors: "warning: old catalog")
        #expect(try #require(CheckCommand(arguments: [app, "--strict"])).run { _ in analysis }.status == 0)
    }

    @Test func whatCannotBeCheckedEndsWithTwo() throws {
        let missing = folder.url.path + "/Missing.app"
        let file = try folder.write(Data(), to: "File.app")
        let other = try folder.app("Shop.framework", holding: nil)
        let unreadable = try folder.app("Odd.app", holding: Data("{}".utf8))
        let archived = try folder.app("Shop.xcarchive/Products/Applications/Shop.app", holding: try BuildFixture.exampleApp.data)
        let archive = folder.url.path + "/Shop.xcarchive"
        let empty = try folder.app("Empty.xcarchive", holding: nil)
        for (path, message) in [
            (missing, "No app at \(missing)"),
            (file, "\(file) is not an app"),
            (other, "\(other) is not an app"),
            (archive, "\(archive) is an archive; check the app inside it: \(archived)"),
            (empty, "\(empty) is an archive with no app in Products/Applications"),
            (unreadable, "Couldn't read \(unreadable)/\(metadataPath): the kit doesn't know its layout"),
        ] {
            #expect(try check(path) == CommandResult(errors: [message], status: 2))
        }
    }

    @Test(arguments: [nil, "not json", "[]", "{}", #"{"tools":[{}]}"#, #"{"tools":[{"name":7}]}"#, #"{"tools":[]}"#])
    func aDeclarationThatCannotBeReadEndsWithTwo(text: String?) throws {
        let app = try folder.app(holding: try BuildFixture.exampleApp.data)
        let declaration = try text.map(folder.declaration) ?? folder.url.path + "/none.json"
        #expect(try check(app, "--tools", declaration) == CommandResult(
            errors: ["Couldn't read the tool names in \(declaration)"], status: 2
        ))
    }
}
