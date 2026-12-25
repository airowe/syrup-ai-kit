import Foundation
import Testing
@testable import SyrupAIKit
import TestSupport

private func freshLog(debug: Bool = true) -> ToolOutcomeLog {
    var log = ToolOutcomeLog(defaults: MemoryDefaults(), arguments: [])
    log.debug = debug
    return log
}

private func call(
    _ tool: String, _ outcome: String = "succeeded", failure: ToolFailure? = nil, seconds: Double,
    notes: [String] = []
) -> ToolCall {
    ToolCall(tool: tool, outcome: outcome, failure: failure, seconds: seconds, notes: notes, error: nil)
}

/// The lines in the design's table of test vectors ("Shared contract: the outcome line"), written by the log
/// itself with the time fixed. `ToolOutcomeLine` in SyrupAIEvalCore reads the same lines.
struct OutcomeLineVectorTests {
    let log = freshLog()

    @Test func noCalls() {
        #expect(log.summary == "none")
    }

    @Test func aCallAs04WroteIt() {
        log.record("succeeded", at: "11:48:12 AM")
        #expect(log.summary == "succeeded at 11:48:12 AM")
    }

    @Test func twoCallsTheFirstWithANote() {
        log.record("failed", notes: ["productId 99999"], at: "3:01:40 PM")
        log.record("succeeded", at: "3:01:50 PM")
        #expect(log.summary == "failed (productId 99999) at 3:01:40 PM; succeeded at 3:01:50 PM")
    }

    @Test func droppedCallsThenACallWithTwoNotesItsToolAndItsSeconds() {
        for _ in 0...ToolOutcomeLog.callLimit { log.record("succeeded", at: "3:01:00 PM") }
        log.record(
            call("GetCartIntent", seconds: 0.4, notes: ["served from cache", "retried once"]), at: "3:01:22 PM"
        )
        let kept = Array(repeating: "succeeded at 3:01:00 PM", count: ToolOutcomeLog.callLimit - 1)
            + ["succeeded (served from cache; retried once) at 3:01:22 PM [GetCartIntent 0.4 s]"]
        #expect(log.calls == kept)
        #expect(log.summary == (["2 earlier calls not shown"] + kept).joined(separator: "; "))
    }

    @Test func aSecondNoteThatReadsLikeACall() {
        log.record("failed", notes: ["retried once", "timed out at gateway"], at: "3:01:22 PM")
        #expect(log.summary == "failed (retried once; timed out at gateway) at 3:01:22 PM")
    }

    @Test func aNoteWithParenthesesBeforeTheBracket() {
        log.record(call("A", seconds: 0.1, notes: ["attempt 1", "failed (401)"]), at: "3:01:22 PM")
        #expect(log.summary == "succeeded (attempt 1; failed (401)) at 3:01:22 PM [A 0.1 s]")
    }

    @Test(arguments: [
        (true, "unreachable at 9:50:45 PM [GetCartIntent 0.0 s, NSURLErrorDomain -1003]; "
            + "succeeded at 9:50:47 PM [GetCartIntent 0.3 s]"),
        (false, "unreachable at 9:50:45 PM [GetCartIntent 0.0 s]; succeeded at 9:50:47 PM [GetCartIntent 0.3 s]"),
    ])
    func aURLErrorThenASuccess(debug: Bool, expected: String) {
        let log = freshLog(debug: debug)
        log.record(
            call("GetCartIntent", "unreachable", failure: .unreachable, seconds: 0.04),
            thrown: URLError(.cannotFindHost), at: "9:50:45 PM"
        )
        log.record(call("GetCartIntent", seconds: 0.3), at: "9:50:47 PM")
        #expect(log.summary == expected)
    }

    /// German writes 0.4 as "0,4" and the time on a 24-hour clock. The time follows the locale; the seconds
    /// keep their point, because the reader splits the bracket on text and not by a locale's rules.
    ///
    /// A test can't change the locale of its own process, which is what a formatter given no locale reads.
    /// Running this bundle with `-AppleLocale de_DE` does, and then every exact line in this file is checked
    /// in German.
    @Test func aTimeoutUnderALocaleThatUsesAComma() throws {
        let german = Locale(identifier: "de_DE")
        #expect(0.4.formatted(.number.precision(.fractionLength(1)).locale(german)) == "0,4")

        let time = CallLine.time(
            try Date("2026-12-25T21:50:45Z", strategy: .iso8601), locale: german, timeZone: .gmt
        )
        log.record(call("Slow", "timed out", failure: .timedOut, seconds: 10), at: time)
        #expect(log.summary == "timed out at 21:50:45 [Slow 10.0 s]")

        let quick = call("Quick", seconds: 0.44)
        #expect(CallLine.text(for: quick, time: time, debug: true) == "succeeded at 21:50:45 [Quick 0.4 s]")
    }

    /// A parenthesis with no partner would hide where the notes end, so it is written as a square bracket.
    @Test func aNoteWhoseParenthesisNeverCloses() {
        log.record("failed", notes: ["status :("], at: "3:01:22 PM")
        log.record("succeeded", at: "3:01:30 PM")
        #expect(log.summary == "failed (status :[) at 3:01:22 PM; succeeded at 3:01:30 PM")
    }

    @Test func anOutcomeThatIsNotOneOfTheFourWords() {
        log.record("read from disk", at: "9:00:05 AM")
        #expect(log.summary == "read from disk at 9:00:05 AM")
    }
}

struct CallLineTests {
    @Test func theOutcomeWordStaysFirstAndTheBracketFollowsTheTime() {
        let line = CallLine.text(for: call("GetCartIntent", seconds: 0.4), time: "3:01:22 PM", debug: true)
        #expect(line == "succeeded at 3:01:22 PM [GetCartIntent 0.4 s]")
        #expect(line.hasPrefix("succeeded"))
    }

    @Test(arguments: [
        (0.0, "0.0"), (0.04, "0.0"), (0.06, "0.1"), (0.3, "0.3"), (0.44, "0.4"), (0.96, "1.0"), (3.0, "3.0"),
        (10.0, "10.0"), (1234.56, "1234.6"),
    ])
    func secondsHaveOneFractionDigit(seconds: Double, expected: String) {
        #expect(CallLine.secondsText(seconds) == expected)
    }

    @Test(arguments: [
        ("GetCartIntent", "GetCartIntent"),
        ("cart.v2-beta_1", "cart.v2-beta_1"),
        ("Get Cart", "Get_Cart"),
        ("Cart+Tools", "Cart_Tools"),
        ("Cart; failed at checkout", "Cart__failed_at_checkout"),
        ("Tool [x], y", "Tool__x___y"),
        ("first\nsecond", "first_second"),
        ("Café", "Café"),
        ("Cafe\u{301}", "Cafe\u{301}"),
        ("カート取得", "カート取得"),
        ("हिन्दी", "हिन्दी"),
        ("🛒", "_"),
        ("", "_"),
        ("Cart;\u{301} failed", "Cart__failed"),
        ("Get\u{D4E} Cart", "Get_Cart"),
        ("Cart\u{D4E}; failed at checkout", "Cart__failed_at_checkout"),
        ("Tool\u{D4E}[x\u{D4E}]", "Tool_x_"),
    ])
    func aToolNameKeepsItsLettersDigitsAndThreeMarks(name: String, expected: String) {
        #expect(CallLine.toolToken(name) == expected)
    }

    /// The reader splits the line by Unicode scalar. A character can start with a letter and end with a space:
    /// U+0D4E, a Malayalam letter, takes whatever follows it into its own character.
    @Test(arguments: [
        "Get Cart", "Cart; failed at checkout", "Tool [x], (y)", "Cart;\u{301} failed", "Get\u{D4E} Cart",
        "Cart\u{D4E}; failed at checkout", "Tool\u{D4E}[x\u{D4E}]\u{D4E}(y\u{D4E})\u{D4E},",
    ])
    func aToolNameReadScalarByScalarHoldsNoneOfTheLinesMarks(name: String) {
        let marks = " ;[](),".unicodeScalars
        #expect(name.unicodeScalars.contains { marks.contains($0) })
        #expect(!CallLine.toolToken(name).unicodeScalars.contains { marks.contains($0) })
    }

    /// The reader takes the bracket's first word as the tool only when each character of it is a letter, a
    /// digit, "_", "." or "-". The "_" written for one character can make another: U+0E33, a Thai letter, is a
    /// character of its own after a line break, and one character with the "_" written for that line break.
    @Test func whateverTheNameTheReaderFindsTheTool() {
        let pieces = [
            "a", "1", "_", ".", "-", " ", ";", "[", "]", "(", ")", ",", "\n", "\r\n", "é", "🛒",
            "\u{301}", "\u{903}", "\u{E33}", "\u{FF9E}", "\u{D4E}", "\u{200D}",
        ]
        let marks = " ;[](),".unicodeScalars
        let names = pieces.flatMap { first in pieces.flatMap { second in pieces.map { first + second + $0 } } }
        let unreadable = names.filter { name in
            let token = CallLine.toolToken(name)
            let isAName = token.allSatisfy { $0.isLetter || $0.isNumber || "_.-".contains($0) }
            return token.isEmpty || !isAName || token.unicodeScalars.contains { marks.contains($0) }
        }
        #expect(names.count == 10_648)
        #expect(unreadable.map { Array($0.unicodeScalars) } == [])
        #expect(CallLine.toolToken("\n\u{E33}Cart") == "_Cart")
    }

    /// From the design review: `[Cart; failed at checkout 0.1 s]` read as a second call.
    @Test func aNameCannotStartAnotherCall() {
        let line = CallLine.text(for: call("Cart; failed at checkout", seconds: 0.1), time: "3:01:22 PM", debug: true)
        #expect(line == "succeeded at 3:01:22 PM [Cart__failed_at_checkout 0.1 s]")
    }

    @Test(arguments: ["\n", "\r\n", "\r", "\u{2028}", "\u{2029}", "\u{85}"])
    func aLineBreakInANoteBecomesASpace(lineBreak: String) {
        let line = CallLine.text(outcome: "succeeded", notes: ["first\(lineBreak)second"], time: "3:01:22 PM")
        #expect(line == "succeeded (first second) at 3:01:22 PM")
    }

    @Test(arguments: [
        ("status :)", "status :]"),
        ("status :(", "status :["),
        ("a (b) c", "a (b) c"),
        ("a (b (c)) d", "a (b (c)) d"),
        ("a) (b", "a] [b"),
        ("(a (b)", "[a (b)"),
        ("(a) b)", "(a) b]"),
        ("x) at 1:00 PM; failed (y", "x] at 1:00 PM; failed [y"),
        ("(\u{301}a", "[\u{301}a"),
    ])
    func aParenthesisWithNoPartnerInItsNoteIsWrittenAsASquareBracket(note: String, expected: String) {
        #expect(CallLine.text(outcome: "failed", notes: [note], time: "9:00:00 AM") == "failed (\(expected)) at 9:00:00 AM")
    }

    @Test func aParenthesisHasNoPartnerInAnotherNote() {
        let line = CallLine.text(outcome: "failed", notes: ["a (b", "c) d"], time: "9:00:00 AM")
        #expect(line == "failed (a [b; c] d) at 9:00:00 AM")
    }

    @Test func notesAreOtherwiseUnchanged() {
        let notes = ["a; b", "(c) [d]", " padded ", "tab\there", "x, y"]
        let line = CallLine.text(outcome: "failed", notes: notes, time: "3:01:22 PM")
        #expect(line == "failed (a; b; (c) [d];  padded ; tab\there; x, y) at 3:01:22 PM")
    }

    @Test(arguments: [
        (true, "failed (retried once) at 3:01:22 PM [GetCartIntent 0.4 s, APIError rejected]"),
        (false, "failed (retried once) at 3:01:22 PM [GetCartIntent 0.4 s]"),
    ])
    func theKindIsWrittenOnlyWhenDebugIsTrue(debug: Bool, expected: String) {
        let failed = call("GetCartIntent", "failed", failure: .failed, seconds: 0.4, notes: ["retried once"])
        let thrown = APIError.rejected(body: "no stock for ana@example.com")
        #expect(CallLine.text(for: failed, thrown: thrown, time: "3:01:22 PM", debug: debug) == expected)
    }

    @Test(arguments: [true, false])
    func aCallThatThrewNothingHasNoKind(debug: Bool) {
        let timedOut = call("Slow", "timed out", failure: .timedOut, seconds: 10)
        let succeeded = call("GetCartIntent", seconds: 0.4)
        let time = "3:01:22 PM"
        #expect(CallLine.text(for: timedOut, time: time, debug: debug) == "timed out at 3:01:22 PM [Slow 10.0 s]")
        #expect(
            CallLine.text(for: succeeded, time: time, debug: debug) == "succeeded at 3:01:22 PM [GetCartIntent 0.4 s]"
        )
    }

    @Test func theTimeIsTheLocalesOwn() throws {
        let date = try Date("2026-12-25T21:50:45Z", strategy: .iso8601)
        #expect(CallLine.time(date) == date.formatted(date: .omitted, time: .standard))
        let english = Locale(identifier: "en_US")
        #expect(CallLine.time(date, locale: english, timeZone: .gmt) == "9:50:45\u{202F}PM")
        #expect(CallLine.time(date, locale: Locale(identifier: "de_DE"), timeZone: .gmt) == "21:50:45")
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        #expect(CallLine.time(date, locale: english, timeZone: tokyo) == "6:50:45\u{202F}AM")
    }
}

/// What a real `SiriTool` leaves in the log. The time is the clock's, so these match around it.
struct RecordedCallTests {
    let log = freshLog()

    private func tool(timeout: Duration = .seconds(10), debug: Bool = true) -> SiriTool {
        var log = log
        log.debug = debug
        return SiriTool(appName: "Siri Spike", timeout: timeout, outcomes: log)
    }

    @Test func aSuccessNamesTheFileAndTheSeconds() async throws {
        _ = try await tool().run { 1 }
        #expect(log.last.hasPrefix("succeeded at "))
        #expect(log.last.wholeMatch(of: /succeeded at .+ \[CallLineTests \d+\.\d s\]/) != nil)
    }

    @Test func aSuccessWithTwoNotes() async throws {
        let log = log
        _ = await tool().answer {
            log.note("served from cache")
            log.note("retried\nonce")
            return "Your cart has 3 products."
        }
        let expected = /succeeded \(served from cache; retried once\) at .+ \[CallLineTests \d+\.\d s\]/
        #expect(log.last.wholeMatch(of: expected) != nil)
    }

    @Test(arguments: [(true, ", APIError rejected"), (false, "")])
    func aThrownEnumError(debug: Bool, kind: String) async throws {
        _ = try? await tool(debug: debug).run { () async throws -> Int in
            throw APIError.rejected(body: "no stock for ana@example.com")
        }
        let match = try #require(log.last.wholeMatch(of: /failed at .+ \[CallLineTests \d+\.\d s(.*)\]/))
        #expect(match.1 == kind)
    }

    @Test(arguments: [(true, ", NSURLErrorDomain -1003"), (false, "")])
    func aURLError(debug: Bool, kind: String) async throws {
        _ = try? await tool(debug: debug).run { () async throws -> Int in throw URLError(.cannotFindHost) }
        let match = try #require(log.last.wholeMatch(of: /unreachable at .+ \[CallLineTests \d+\.\d s(.*)\]/))
        #expect(match.1 == kind)
    }

    @Test(arguments: [true, false])
    func aTimeoutTookAboutTheTimeoutAndHasNoKind(debug: Bool) async throws {
        _ = try? await tool(timeout: .milliseconds(200), debug: debug).run { () async throws -> Int in
            try await Task.sleep(for: .seconds(1))
            return 1
        }
        let match = try #require(log.last.wholeMatch(of: /timed out at .+ \[CallLineTests (\d+\.\d) s\]/))
        let seconds = try #require(Double(match.1))
        #expect(seconds >= 0.2)
        #expect(seconds < 0.7)
    }

    @Test func aGivenNameIsWrittenWithoutItsSpace() async throws {
        _ = try await tool().run(named: "Get Cart") { 1 }
        #expect(log.last.wholeMatch(of: /succeeded at .+ \[Get_Cart \d+\.\d s\]/) != nil)
    }

    @Test func aChainOfCallsKeepsEachCallsOwnBracket() async throws {
        _ = try? await tool().run(named: "GetProductIntent") { () async throws -> Int in throw APIError.offline }
        _ = try await tool().run(named: "GetCartIntent") { 1 }
        let calls = log.calls
        try #require(calls.count == 2)
        #expect(calls[0].wholeMatch(of: /failed at .+ \[GetProductIntent \d+\.\d s, APIError offline\]/) != nil)
        #expect(calls[1].wholeMatch(of: /succeeded at .+ \[GetCartIntent \d+\.\d s\]/) != nil)
        #expect(ToolOutcomeLog.label(for: log) == "Tool calls: \(calls[0]); \(calls[1])")
    }
}
