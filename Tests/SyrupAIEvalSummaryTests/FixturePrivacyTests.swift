import Foundation
import Testing
@testable import SyrupAIEvalSummary

/// What a fixture must not hold: where a result bundle came from and which device ran it.
enum FixturePrivacy {
    static let deviceName = "Test iPhone"

    /// Each thing in `text` that names a home folder, a device's storage or a device, in the order checked.
    static func problems(in text: String) -> [String] {
        // A result holds JSON inside JSON strings, where every quote has backslashes in front of it.
        let unescaped = text.replacing(/\\+"/, with: "\"")
        // A simulator's UDID has the shape of any other UUID, so only the key it is stored under gives it away.
        let deviceIdentifier =
            /"(?:deviceId|deviceIdentifier|\w*(?i:udid))"\s*:\s*"([0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12})"/
        let paths = ["/Users/", "/private/var/"].filter(text.contains).map { "a path under \($0)" }
        let identifiers = unescaped.matches(of: deviceIdentifier).map { "a device identifier (\($0.1))" }
        let names = unescaped.matches(of: /"deviceName"\s*:\s*"([^"]*)"/).map(\.1).filter { $0 != deviceName }
        return paths + udids(in: text).map { "a UDID-shaped string (\($0))" } + identifiers + names.map { "a device named \($0)" }
    }

    /// A device's UDID is 40 hexadecimal digits, or 8 of them, a hyphen and 16 more. A longer run of digits,
    /// such as the hash of a test's arguments, is not one, and neither is a UUID.
    private static func udids(in text: String) -> [String] {
        text.matches(of: /[0-9A-Fa-f]+(?:-[0-9A-Fa-f]+)*/).flatMap { match -> [String] in
            let runs = match.output.split(separator: "-")
            let older = runs.filter { $0.count == 40 }.map(String.init)
            let newer = zip(runs, runs.dropFirst()).filter { $0.count == 8 && $1.count == 16 }.map { "\($0)-\($1)" }
            return older + newer
        }
    }
}

private let uuid = "6F9619FF-8B86-D011-B42D-00C04FC964FF"
private let deviceUDID = "00008110-001A2B3C4D5E6F78"
private let olderDeviceUDID = "0123456789abcdef0123456789ABCDEF01234567"
private let argumentsHash = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"

struct FixturePrivacyTests {
    @Test func noFixtureSaysWhereItCameFromOrWhichDeviceRanIt() throws {
        let folder = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let enumerator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: nil, options: .producesRelativePathURLs
        )
        let files = (enumerator?.allObjects ?? [])
            .compactMap { $0 as? URL }
            .filter { !$0.hasDirectoryPath }
            .sorted { $0.relativePath < $1.relativePath }
        let expected = Fixture.allCases.map { "\($0.rawValue).xcevalresult" } + TestResultsFixture.allCases.map { "\($0.rawValue).json" }
        #expect(Set(files.map(\.relativePath)).isSuperset(of: expected), "the fixtures were not found, so nothing was checked")

        let problems = try files.flatMap { file in
            let contents = String(decoding: try Data(contentsOf: file), as: UTF8.self)
            return FixturePrivacy.problems(in: "\(file.relativePath)\n\(contents)").map { "\(file.relativePath) holds \($0)" }
        }
        #expect(problems == [])
    }

    static let texts: [(String, [String])] = [
        (#"{"path":"/Users/someone/Library/Developer/Xcode"}"#, ["a path under /Users/"]),
        ("file:///private/var/mobile/Containers/Data/Application", ["a path under /private/var/"]),
        (#"{"id":"\#(deviceUDID)"}"#, ["a UDID-shaped string (\(deviceUDID))"]),
        ("run-\(deviceUDID)-1.log", ["a UDID-shaped string (\(deviceUDID))"]),
        ("device \(olderDeviceUDID) ran it", ["a UDID-shaped string (\(olderDeviceUDID))"]),
        (#"{"deviceId" : "\#(uuid)"}"#, ["a device identifier (\(uuid))"]),
        (#"{"value":"{\"simulatorUDID\":\"\#(uuid)\"}"}"#, ["a device identifier (\(uuid))"]),
        (#"{"deviceName" : "Someone's iPhone"}"#, ["a device named Someone's iPhone"]),
        (#"{"deviceName":"Test iPhone 2"}"#, ["a device named Test iPhone 2"]),
        (#"{"deviceName":"test iphone"}"#, ["a device named test iphone"]),
        (#"{"value":"{\"deviceName\":\"iPhone 17 Pro\"}"}"#, ["a device named iPhone 17 Pro"]),
        (#"{"value":"{\\\"deviceName\\\": \\\"My Mac\\\"}"}"#, ["a device named My Mac"]),
        (#"{"deviceName":"Test iPhone\u2019s twin"}"#, [#"a device named Test iPhone\u2019s twin"#]),
        (
            #"{"deviceName":"My Mac","deviceId":"\#(deviceUDID)","log":"/Users/someone/run.log","tmp":"/private/var/folders/x"}"#,
            ["a path under /Users/", "a path under /private/var/", "a UDID-shaped string (\(deviceUDID))", "a device named My Mac"]
        ),
    ]

    @Test(arguments: texts)
    func namesWhatAFixtureMustNotHold(text: String, problems: [String]) {
        #expect(FixturePrivacy.problems(in: text) == problems)
    }

    @Test(arguments: [
        #"{"deviceName" : "Test iPhone"}"#,
        #"{"value":"{\"deviceName\":\"Test iPhone\"}"}"#,
        #"{"deviceName":null,"devices":[]}"#,
        #"{"id":"\#(uuid)","rows":["\#(uuid.lowercased())"]}"#,
        "test://com.apple.xcode/Synth/SynthTests/SynthEvals/check(tool:)?args=\(argumentsHash)",
        "/usr/bin/xcrun reads Users and private/var and /private/tmp",
        String(deviceUDID.dropLast()),
        String(deviceUDID.dropFirst()),
        "\(deviceUDID)0",
        String(olderDeviceUDID.dropLast()),
        "\(olderDeviceUDID)0",
        "",
    ])
    func acceptsWhatAFixtureMayHold(text: String) {
        #expect(FixturePrivacy.problems(in: text) == [])
    }
}
