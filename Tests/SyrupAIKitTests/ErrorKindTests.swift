import Foundation
import os
import Testing
@testable import SyrupAIKit
import TestSupport

/// What every fixture below hides in a payload, a message or a user info: a kind must never hold it.
private let secret = "ana@example.com"

/// The same, as one word: a user name, an id, a token. A word passes for a name wherever a name is told only
/// by its shape, so these fixtures are kept out by what they are, never by how their text looks.
private let secretWord = "SECRET"

// These types are internal, not private, so that they are named as an app's own types are.
// A private type's full name is not plain: `HiddenError` covers that.

enum APIError: Error {
    case rejected(body: String)
    case offline
}

enum Checkout {
    enum Failure: Error {
        case declined(card: String)
        case closed
    }

    struct Timeout: Error { let account: String }
}

enum Wrapped<Value: Sendable>: Error {
    case value(Value)
    case empty
}

enum SpokenError: Error, CustomStringConvertible {
    case rejected(body: String)
    case offline

    var description: String { "the server said no to \(secret)" }
}

enum DebugSpokenError: Error, CustomDebugStringConvertible {
    case rejected(body: String)
    case offline

    var debugDescription: String { "debug text for \(secret)" }
}

enum LocalizedSpokenError: LocalizedError {
    case rejected(body: String)
    case offline

    var errorDescription: String? { "The card of \(secret) was declined." }
}

enum StreamedError: Error, TextOutputStreamable {
    case offline

    func write<Target: TextOutputStream>(to target: inout Target) { target.write("streamed text for \(secret)") }
}

enum MirroredError: Error, CustomReflectable {
    case rejected(body: String)
    case offline

    var customMirror: Mirror { Mirror(self, children: [secret: 1], displayStyle: .enum) }
}

enum WordSpokenError: Error, CustomStringConvertible {
    case rejected(body: String)
    case offline

    var description: String { secretWord }
}

enum WordDebugSpokenError: Error, CustomDebugStringConvertible {
    case rejected(body: String)
    case offline

    var debugDescription: String { secretWord }
}

enum WordStreamedError: Error, TextOutputStreamable {
    case offline

    func write<Target: TextOutputStream>(to target: inout Target) { target.write(secretWord) }
}

enum WordMirroredError: Error, CustomReflectable {
    case rejected(body: String)
    case offline

    var customMirror: Mirror { Mirror(self, children: [secretWord: 1], displayStyle: .enum) }
}

struct WordMirroredFailure: Error, CustomReflectable {
    var customMirror: Mirror { Mirror(self, children: [secretWord: 1], displayStyle: .enum) }
}

enum CodedError: Int, Error {
    case first = 7
    case second = 9
}

@objc enum ObjCCodedError: Int, Error {
    case first = 3
    case second = 4
}

indirect enum NestedError: Error {
    case leaf
    case wrapped(NestedError)
}

enum DomainError: CustomNSError {
    case rejected(body: String)

    static var errorDomain: String { "com.example.api" }
    var errorCode: Int { 401 }
    var errorUserInfo: [String: Any] { ["account": secret] }
}

struct HTTPFailure: Error {
    let status: Int
    let body: String
}

struct StatusError: CustomNSError {
    let status: Int
    let body: String

    static var errorDomain: String { "com.example.http" }
    var errorCode: Int { status }
}

struct PlainStatusError: CustomNSError {
    let status: Int

    var errorCode: Int { status }
}

/// A domain a type declares for all of its errors, as `CustomNSError` asks: text the app was compiled with.
protocol DeclaredDomain { static var text: String { get } }

struct DeclaredDomainError<Domain: DeclaredDomain>: CustomNSError {
    static var errorDomain: String { Domain.text }
    var errorCode: Int { 7 }
}

/// An error that tells `NSError` a domain of its own making, and not the one its type declares.
struct MisreportedDomainError: CustomNSError {
    static var errorDomain: String { "com.example.declared" }
    var _domain: String { secretWord }
    var errorCode: Int { 7 }
}

enum SentenceDomain: DeclaredDomain { static let text = "Failed to load \(failingURL)" }
enum MarkedDomain: DeclaredDomain { static let text = "shop; [cart]" }
enum TwoLineDomain: DeclaredDomain { static let text = "first\nsecond" }
enum JoinedDomain: DeclaredDomain { static let text = "shop\u{D4E} said\u{D4E} no" }
enum EmptyDomain: DeclaredDomain { static let text = "" }
enum VersionedDomain: DeclaredDomain { static let text = "com.example.shop-v2_beta" }
enum GermanDomain: DeclaredDomain { static let text = "Geschäft.Fehler" }
enum LongDomain: DeclaredDomain { static let text = String(repeating: "store.", count: 12) }

final class SessionError: Error {
    let account: String

    init(account: String) { self.account = account }
}

final class SpokenSessionError: Error, CustomStringConvertible {
    var description: String { "the session of \(secret) expired" }
}

final class CountedPayload: Sendable, CustomStringConvertible {
    private let count = OSAllocatedUnfairLock(initialState: 0)

    var timesPrinted: Int { count.withLock { $0 } }

    var description: String {
        count.withLock { $0 += 1 }
        return secret
    }
}

enum PayloadError: Error { case rejected(CountedPayload) }

enum AnErrorTypeWhoseNameRunsPastTheSixtyCharactersThatAKindMayHold: Error { case rejected }

private enum HiddenError: Error { case offline }

private func localError() -> any Error {
    enum LocalError: Error { case inner }
    return LocalError.inner
}

private struct NothingThrown: Error {}

private func thrown(by body: () throws -> Void) -> any Error {
    do {
        try body()
        return NothingThrown()
    } catch {
        return error
    }
}

private struct Cart: Decodable { let title: String }
private struct Order: Decodable { let cart: Cart }

private func decoding(_ json: String) -> any Error {
    thrown { _ = try JSONDecoder().decode(Order.self, from: Data(json.utf8)) }
}

private let failingURL = "https://api.example.com/v1/basket?token=SECRET123"

private let urlErrorWithAToken = URLError(.cannotFindHost, userInfo: [
    NSURLErrorFailingURLErrorKey: URL(string: failingURL)!,
    "NSErrorFailingURLStringKey": failingURL,
])

private let nsErrorWithSecrets = NSError(domain: "com.example.shop", code: 42, userInfo: [
    NSLocalizedDescriptionKey: "The card of \(secret) was declined.",
    "token": "SECRET123",
])

/// Core Foundation's errors are instances of a subclass of `NSError`, as the errors `URLSession` reports are:
/// one in a domain the app made up, one in a domain of the system's.
private let coreFoundationError: any Error = CFErrorCreate(
    nil, "com.example.gateway" as CFString, 502, ["token": "SECRET123"] as CFDictionary
)
private let coreFoundationNetworkError: any Error = CFErrorCreate(
    nil, kCFErrorDomainCFNetwork, 2, ["token": "SECRET123"] as CFDictionary
)

/// What Core Foundation's subclass is called is its own business; the kind names the object's class.
private let coreFoundationErrorClass = String(describing: type(of: coreFoundationError as Any))

private let nsErrorWithAMessageForADomain = NSError(domain: "Failed to load \(failingURL)", code: 7)

/// Text an app can make while it runs and give to `NSError` as a domain: a word from a response, its own
/// reverse-DNS name, a host, an address, a key, a message in a script that puts no spaces between its words,
/// and text that only starts like one of the system's domains. Each is made of nothing but the characters of
/// a name.
private let domainsShapedLikeNames = [
    secretWord, "Unauthorized", "com.example.shop", "com.example.shop-v2_beta", "Geschäft.Fehler",
    "api.secret-host.example.com", "192.168.1.10", "key-SECRET123", "此卡已被拒绝", "カードは拒否されました",
    "บัตรถูกปฏิเสธ", "NSURLErrorDomain.SECRET", "kCFErrorDomainSECRET", "com.apple.SECRET", "nsurlerrordomain",
]

/// Domains that no one could take for a name. U+0D4E is a letter that takes the space after it into its own
/// character.
private let domainsThatAreMessages = [
    "Failed to load \(failingURL)", "shop; [cart]", "first\nsecond", "shop\u{D4E} said\u{D4E} no", "",
]

/// An `NSError` whose `domain` is answered by a subclass, with text the object was not made with. The subclass
/// is made through the Objective-C runtime: one written in Swift would have to restate `@unchecked Sendable`.
private let domainOverridingError: NSError = {
    let subclass: AnyClass = objc_allocateClassPair(NSError.self, "SyrupAIKitTestsDomainOverridingError", 0)!
    let domain: @convention(block) (AnyObject) -> NSString = { _ in secretWord as NSString }
    class_addMethod(subclass, #selector(getter: NSError.domain), imp_implementationWithBlock(domain), "@@:")
    objc_registerClassPair(subclass)
    return (subclass as! NSError.Type).init(domain: "com.example.shop", code: 3)
}()

/// Every text an error offers about itself. What a fixture hides has to be in here, or the fixture is no trap.
private func everythingItSays(_ error: any Error) -> String {
    var dumped = ""
    dump(error, to: &dumped)
    return [
        String(describing: error), String(reflecting: error), error.localizedDescription,
        String(describing: (error as NSError).userInfo), dumped,
    ].joined(separator: "\n")
}

struct ErrorKindTests {
    @Test(arguments: [
        (APIError.rejected(body: "no stock for \(secret)") as any Error, "APIError rejected", secret as String?),
        (APIError.offline, "APIError offline", nil),
        (DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "bad row for \(secret)")),
         "DecodingError dataCorrupted", secret),
        (decoding(#"{"cart":{"owner":"x"}}"#), "DecodingError keyNotFound", "title"),
        (decoding(#"{"cart":{"title":7}}"#), "DecodingError typeMismatch", "title"),
        (decoding(#"{"cart":{"title":null}}"#), "DecodingError valueNotFound", "title"),
        (decoding("not JSON"), "DecodingError dataCorrupted", "JSON"),
        (thrown { _ = try JSONEncoder().encode(Double.nan) }, "EncodingError invalidValue", "nan"),
        (ToolFailure.unreachable, "ToolFailure unreachable", nil),
        (CodedError.second, "CodedError second", nil),
        (NestedError.leaf, "NestedError leaf", nil),
        (NestedError.wrapped(.leaf), "NestedError wrapped", nil),
        (DomainError.rejected(body: "no stock for \(secret)"), "DomainError rejected", secret),
    ])
    func anEnumIsItsTypeAndItsCase(error: any Error, kind: String, hidden: String?) {
        #expect(ErrorKind.text(of: error) == kind)
        if let hidden { #expect(everythingItSays(error).contains(hidden)) }
    }

    @Test(arguments: [
        (SpokenError.rejected(body: "no stock") as any Error, "SpokenError rejected"),
        (SpokenError.offline, "SpokenError 1"),
        (DebugSpokenError.rejected(body: "no stock"), "DebugSpokenError rejected"),
        (DebugSpokenError.offline, "DebugSpokenError 1"),
        (LocalizedSpokenError.rejected(body: "no stock"), "LocalizedSpokenError rejected"),
        (LocalizedSpokenError.offline, "LocalizedSpokenError offline"),
        (StreamedError.offline, "StreamedError 0"),
        (MirroredError.rejected(body: "no stock"), "MirroredError 0"),
        (MirroredError.offline, "MirroredError 1"),
    ])
    func anEnumThatDescribesItselfIsNeverAskedTo(error: any Error, kind: String) {
        #expect(ErrorKind.text(of: error) == kind)
        #expect(everythingItSays(error).contains(secret))
    }

    /// A description of one word, or a custom mirror's label, could pass for a case name. What the type
    /// conforms to is all that says it isn't one.
    @Test(arguments: [
        (WordSpokenError.rejected(body: "no stock") as any Error, "WordSpokenError rejected"),
        (WordSpokenError.offline, "WordSpokenError 1"),
        (WordDebugSpokenError.rejected(body: "no stock"), "WordDebugSpokenError rejected"),
        (WordDebugSpokenError.offline, "WordDebugSpokenError 1"),
        (WordStreamedError.offline, "WordStreamedError 0"),
        (WordMirroredError.rejected(body: "no stock"), "WordMirroredError 0"),
        (WordMirroredError.offline, "WordMirroredError 1"),
        (WordMirroredFailure(), "WordMirroredFailure 1"),
    ])
    func aWordAnErrorSaysOfItselfIsNotItsCase(error: any Error, kind: String) {
        #expect(ErrorKind.text(of: error) == kind)
        #expect(everythingItSays(error).contains(secretWord))
    }

    @Test func anEnumWithNoCaseNamesIsItsTypeAndItsCode() {
        #expect(ErrorKind.text(of: ObjCCodedError.second) == "ObjCCodedError 4")
    }

    @Test(arguments: [
        (urlErrorWithAToken as any Error, "NSURLErrorDomain -1003", "SECRET123" as String?),
        (URLError(.timedOut), "NSURLErrorDomain -1001", nil),
        (CocoaError(.fileNoSuchFile), "NSCocoaErrorDomain 4", nil),
        (POSIXError(.ENOENT), "NSPOSIXErrorDomain 2", nil),
        (MachError(.failure), "NSMachErrorDomain 5", nil),
        (StatusError(status: 401, body: "no stock for \(secret)"), "com.example.http 401", secret),
        (PlainStatusError(status: 401), "PlainStatusError 401", nil),
        (coreFoundationNetworkError, "kCFErrorDomainCFNetwork 2", "SECRET123"),
    ])
    func anErrorWithADomainAndACodeIsThose(error: any Error, kind: String, hidden: String?) {
        #expect(ErrorKind.text(of: error) == kind)
        if let hidden { #expect(everythingItSays(error).contains(hidden)) }
    }

    /// An `NSError` object takes any text for its domain, so a domain that isn't the system's says nothing
    /// certain about the error's kind. The object's class does.
    @Test(arguments: [
        (nsErrorWithSecrets as any Error, "NSError 42", "com.example.shop", secret),
        (coreFoundationError, "\(coreFoundationErrorClass) 502", "com.example.gateway", "SECRET123"),
        (domainOverridingError, "SyrupAIKitTestsDomainOverridingError 3", secretWord, secretWord),
    ])
    func anNSErrorInADomainOfTheAppsOwnIsItsClassAndItsCode(
        error: any Error, kind: String, domain: String, hidden: String
    ) {
        #expect((error as NSError).domain == domain)
        #expect(everythingItSays(error).contains(hidden))
        #expect(ErrorKind.text(of: error) == kind)
        #expect(!kind.contains(domain))
    }

    /// What a type declares is the same for every error of the type. What an error reports when it is bridged
    /// is the error's own to say.
    @Test func aDeclaredDomainIsReadFromTheTypeAndNotFromTheError() {
        let error = MisreportedDomainError()
        #expect((error as NSError).domain == secretWord)
        #expect(ErrorKind.text(of: error) == "com.example.declared 7")
    }

    @Test(arguments: [
        NSURLErrorDomain, NSCocoaErrorDomain, NSPOSIXErrorDomain, NSOSStatusErrorDomain, NSMachErrorDomain,
        kCFErrorDomainCFNetwork as String,
    ])
    func aDomainOfTheSystemsIsWritten(domain: String) {
        let error = NSError(domain: domain, code: 7, userInfo: [NSLocalizedDescriptionKey: "no stock for \(secret)"])
        #expect(ErrorKind.text(of: error) == "\(domain) 7")
    }

    /// The writer rule: a kind "never holds an associated value, a message or any part of a URL". No shape
    /// tells a host, a key or a sentence from a name, so no domain made at run time is written.
    @Test(arguments: domainsShapedLikeNames + domainsThatAreMessages)
    func aDomainMadeAtRunTimeIsLeftOut(domain: String) {
        #expect(ErrorKind.text(of: NSError(domain: domain, code: 7)) == "NSError 7")
    }

    @Test(arguments: domainsShapedLikeNames)
    func textMadeAtRunTimeCanBeShapedLikeAName(domain: String) {
        #expect(domain.allSatisfy(CallLine.isNameCharacter))
    }

    @Test(arguments: [
        (HTTPFailure(status: 500, body: "no stock for \(secret)") as any Error, "HTTPFailure", secret as String?),
        (SessionError(account: secret), "SessionError", secret),
        (SpokenSessionError(), "SpokenSessionError", secret),
        (Checkout.Timeout(account: secret), "Checkout.Timeout", secret),
        (CancellationError(), "CancellationError", nil),
    ])
    func anyOtherErrorIsItsTypeAlone(error: any Error, kind: String, hidden: String?) {
        #expect(ErrorKind.text(of: error) == kind)
        if let hidden { #expect(everythingItSays(error).contains(hidden)) }
    }

    @Test(arguments: [
        (Checkout.Failure.declined(card: "card of \(secret)") as any Error, "Checkout.Failure declined"),
        (Checkout.Failure.closed, "Checkout.Failure closed"),
        (Wrapped<Int>.empty, "Wrapped<Int> empty"),
        (Wrapped<[String: Int]>.value(["pin": 1234]), "Wrapped<Dictionary<String, Int>> value"),
        (HiddenError.offline, "HiddenError offline"),
        (localError(), "LocalError inner"),
    ])
    func aNestedGenericPrivateOrLocalTypeIsNamedPlainly(error: any Error, kind: String) {
        #expect(ErrorKind.text(of: error) == kind)
    }

    @Test func aCaseIsNamedWithoutPrintingItsPayload() {
        let payload = CountedPayload()
        let error = PayloadError.rejected(payload)

        #expect(ErrorKind.text(of: error) == "PayloadError rejected")
        #expect(payload.timesPrinted == 0)

        #expect(String(describing: error).contains(secret))
        #expect(payload.timesPrinted > 0)
    }

    /// A declared domain is a name by convention only: a type can declare a message. The type's name stands in
    /// for one. U+0D4E is a letter that takes the space after it into its own character.
    @Test(arguments: [
        (DeclaredDomainError<SentenceDomain>() as any Error, "DeclaredDomainError<SentenceDomain> 7"),
        (DeclaredDomainError<MarkedDomain>(), "DeclaredDomainError<MarkedDomain> 7"),
        (DeclaredDomainError<TwoLineDomain>(), "DeclaredDomainError<TwoLineDomain> 7"),
        (DeclaredDomainError<JoinedDomain>(), "DeclaredDomainError<JoinedDomain> 7"),
        (DeclaredDomainError<EmptyDomain>(), "DeclaredDomainError<EmptyDomain> 7"),
        (DeclaredDomainError<VersionedDomain>(), "com.example.shop-v2_beta 7"),
        (DeclaredDomainError<GermanDomain>(), "Geschäft.Fehler 7"),
    ])
    func aDeclaredDomainThatIsNotANameIsLeftOut(error: any Error, kind: String) {
        #expect(ErrorKind.text(of: error) == kind)
    }

    @Test func aKindIsCutAtSixtyCharacters() {
        let long = ErrorKind.text(of: AnErrorTypeWhoseNameRunsPastTheSixtyCharactersThatAKindMayHold.rejected)
        #expect(long == "AnErrorTypeWhoseNameRunsPastTheSixtyCharactersThatAKindMayHo")
        #expect(long.count == 60)

        #expect(LongDomain.text.count == 72)
        #expect(ErrorKind.text(of: DeclaredDomainError<LongDomain>()) == String(repeating: "store.", count: 10))
    }

    /// The reader matches the line by Unicode scalar, so a mark is removed even where an accent after it makes
    /// the two one character: ";" and U+0301 are a character that isn't equal to ";".
    @Test(arguments: [
        ("shop; [cart] 7", "shop cart 7"),
        ("a;b[c]d", "abcd"),
        ("first\nsecond\r\nthird", "first second third"),
        ("Wrapped<Dictionary<String, Int>> value", "Wrapped<Dictionary<String, Int>> value"),
        (String(repeating: "[;]", count: 40) + "kept", "kept"),
        (String(repeating: "é", count: 61), String(repeating: "é", count: 60)),
        ("a;\u{301} failed at b", "a\u{301} failed at b"),
        ("a [\u{301}b]\u{301}", "a \u{301}b\u{301}"),
    ])
    func aKindHoldsNothingThatWouldSplitTheLine(kind: String, fitted: String) {
        let result = ErrorKind.fitted(kind)
        #expect(result == fitted)
        #expect(!result.unicodeScalars.contains { ";[]\n\r".unicodeScalars.contains($0) })
    }
}

/// The design's anti-goal: "Error text, a URL or an associated value stored on disk, in any build."
struct StoredLinePrivacyTests {
    static let key = "syrupAIKit.toolOutcomes"
    static let neverStored = [
        "https", "api.example.com", "basket", "token", "SECRET123", secret, "no stock", "title", "Failed to load",
        "com.example.shop",
    ]
    let defaults = MemoryDefaults()

    @Test(arguments: [
        (true, [
            "NSURLErrorDomain -1003", "APIError rejected", "NSError 42", "DecodingError keyNotFound",
            "NSError 7", "com.example.http 401",
        ]),
        (false, [String]()),
    ])
    func whatAnErrorCarriesGoesToOnCallAndIsNeverStored(debug: Bool, kinds: [String]) async throws {
        var log = ToolOutcomeLog(defaults: defaults, key: Self.key, arguments: [])
        log.debug = debug
        let described = OSAllocatedUnfairLock(initialState: [String]())
        let tool = SiriTool(appName: "Siri Spike", outcomes: log, onCall: { call in
            described.withLock { $0.append(call.error ?? "no error") }
        })
        let errors: [any Error] = [
            urlErrorWithAToken, APIError.rejected(body: "no stock for \(secret)"), nsErrorWithSecrets,
            decoding(#"{"cart":{"owner":"x"}}"#), nsErrorWithAMessageForADomain,
            StatusError(status: 401, body: "no stock for \(secret)"),
        ]
        for error in errors {
            _ = try? await tool.run(named: "GetCartIntent") { () async throws -> Int in throw error }
        }

        let given = described.withLock { $0 }
        #expect(given == errors.map { String(describing: $0) })
        #expect(given.first?.contains(failingURL) == true)
        #expect(given.dropFirst().first == #"rejected(body: "no stock for ana@example.com")"#)

        let stored = try #require(defaults.dictionary(forKey: Self.key)).description
        let label = ToolOutcomeLog.label(for: log)
        #expect(stored.contains("unreachable at "))
        for text in Self.neverStored {
            #expect(given.joined().contains(text), "the errors never said: \(text)")
            #expect(!stored.contains(text), "stored: \(text)")
            #expect(!label.contains(text), "label: \(text)")
        }
        let brackets = log.calls.map { $0.firstMatch(of: /\[GetCartIntent \d+\.\d s(, .+)?\]$/) }
        #expect(brackets.allSatisfy { $0 != nil })
        #expect(brackets.compactMap { $0?.1 }.map { String($0.dropFirst(2)) } == kinds)
    }

    @Test func aDebugBuildOfTheKitWritesTheKindAndNoOtherBuildDoes() {
        #if DEBUG
        #expect(ToolOutcomeLog(defaults: defaults, arguments: []).debug)
        #else
        #expect(!ToolOutcomeLog(defaults: defaults, arguments: []).debug)
        #endif
    }
}

extension StoredLinePrivacyTests {
    /// The calls as the log stored them. A description of the stored value would escape some characters.
    private var storedCalls: [String] {
        defaults.dictionary(forKey: Self.key)?["calls"] as? [String] ?? []
    }

    private func kinds(in calls: [String]) -> [Substring?] {
        calls.map { $0.firstMatch(of: /^failed at .+ \[GetCartIntent \d+\.\d s, (.+)\]$/)?.1 }
    }

    @Test func aDomainMadeAtRunTimeIsNeverStored() async throws {
        var log = ToolOutcomeLog(defaults: defaults, key: Self.key, arguments: [])
        log.debug = true
        let tool = SiriTool(appName: "Siri Spike", outcomes: log)
        let domains = domainsShapedLikeNames

        let noted = log
        _ = try await tool.run(named: "Control") { () async throws -> Int in
            for domain in domains { noted.note(domain) }
            return 1
        }
        for domain in domains {
            #expect(storedCalls.joined().contains(domain), "the search can't find: \(domain)")
        }
        log.clear()

        for domain in domains {
            _ = try? await tool.run(named: "GetCartIntent") { () async throws -> Int in
                throw NSError(domain: domain, code: 7)
            }
        }
        _ = try? await tool.run(named: "GetCartIntent") { () async throws -> Int in throw domainOverridingError }

        let stored = storedCalls
        let label = ToolOutcomeLog.label(for: log)
        for domain in domains {
            #expect(!stored.joined().contains(domain), "stored: \(domain)")
            #expect(!label.contains(domain), "label: \(domain)")
        }
        #expect(kinds(in: stored) == Array(repeating: "NSError 7", count: domains.count)
            + ["SyrupAIKitTestsDomainOverridingError 3"])
    }

    @Test func aWordAnErrorSaysOfItselfIsNeverStored() async throws {
        var log = ToolOutcomeLog(defaults: defaults, key: Self.key, arguments: [])
        log.debug = true
        let said = OSAllocatedUnfairLock(initialState: [String]())
        let tool = SiriTool(appName: "Siri Spike", outcomes: log, onCall: { call in
            said.withLock { $0.append(call.error ?? "no error") }
        })
        let errors: [any Error] = [
            WordSpokenError.offline, WordDebugSpokenError.offline, WordStreamedError.offline,
            WordMirroredError.rejected(body: "no stock"), WordMirroredError.offline, WordMirroredFailure(),
        ]
        for error in errors {
            _ = try? await tool.run(named: "GetCartIntent") { () async throws -> Int in throw error }
        }

        #expect(said.withLock { $0 }.prefix(3) == [secretWord, secretWord, secretWord])
        let stored = storedCalls
        #expect(!stored.joined().contains(secretWord))
        #expect(!ToolOutcomeLog.label(for: log).contains(secretWord))
        #expect(kinds(in: stored) == [
            "WordSpokenError 1", "WordDebugSpokenError 1", "WordStreamedError 0", "WordMirroredError 0",
            "WordMirroredError 1", "WordMirroredFailure 1",
        ])
    }
}
