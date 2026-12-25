import Testing
@testable import SyrupAIEvalCore

/// A line and what it reads as. `reads` is nil for a line that is not in the kit's format ("unknown").
struct OutcomeLineVector: Sendable, CustomTestStringConvertible {
    let text: String
    let reads: ToolOutcomeLine.Parsed?

    init(_ text: String, dropped: Int = 0, calls: [ToolOutcomeLine.Call]) {
        self.text = text
        reads = ToolOutcomeLine.Parsed(dropped: dropped, calls: calls)
    }

    /// The line the writer makes of `calls`: what it says about the calls it dropped, if any, then each call.
    init(joining calls: [ToolOutcomeLine.Call], after droppedText: String = "", dropped: Int = 0) {
        self.init(droppedText + calls.map(\.text).joined(separator: "; "), dropped: dropped, calls: calls)
    }

    private init(unknown text: String) {
        self.text = text
        reads = nil
    }

    static func unknown(_ text: String) -> OutcomeLineVector { OutcomeLineVector(unknown: text) }

    var testDescription: String { text }
}

/// A call as the reader returns it; `text` is the whole call as written.
private func call(
    _ text: String, _ outcome: String, notes: String? = nil, tool: String? = nil, seconds: Double? = nil
) -> ToolOutcomeLine.Call {
    ToolOutcomeLine.Call(outcome: outcome, notes: notes, tool: tool, seconds: seconds, text: text)
}

private func line(dropped: Int = 0, _ calls: ToolOutcomeLine.Call...) -> ToolOutcomeLine.Parsed {
    ToolOutcomeLine.Parsed(dropped: dropped, calls: calls)
}

struct ToolOutcomeLineTests {
    /// The table of test vectors under "Shared contract: the outcome line" in the design, verbatim.
    static let designVectors: [OutcomeLineVector] = [
        OutcomeLineVector("none", calls: []),
        OutcomeLineVector("succeeded at 11:48:12 AM", calls: [call("succeeded at 11:48:12 AM", "succeeded")]),
        OutcomeLineVector(
            "failed (productId 99999) at 3:01:40 PM; succeeded at 3:01:50 PM",
            calls: [
                call("failed (productId 99999) at 3:01:40 PM", "failed", notes: "productId 99999"),
                call("succeeded at 3:01:50 PM", "succeeded"),
            ]
        ),
        OutcomeLineVector(
            "2 earlier calls not shown; succeeded (served from cache; retried once) at 3:01:22 PM [GetCartIntent 0.4 s]",
            dropped: 2,
            calls: [
                call(
                    "succeeded (served from cache; retried once) at 3:01:22 PM [GetCartIntent 0.4 s]", "succeeded",
                    notes: "served from cache; retried once", tool: "GetCartIntent", seconds: 0.4
                ),
            ]
        ),
        OutcomeLineVector(
            "failed (retried once; timed out at gateway) at 3:01:22 PM",
            calls: [
                call(
                    "failed (retried once; timed out at gateway) at 3:01:22 PM", "failed",
                    notes: "retried once; timed out at gateway"
                ),
            ]
        ),
        OutcomeLineVector(
            "succeeded (attempt 1; failed (401)) at 3:01:22 PM [A 0.1 s]",
            calls: [
                call(
                    "succeeded (attempt 1; failed (401)) at 3:01:22 PM [A 0.1 s]", "succeeded",
                    notes: "attempt 1; failed (401)", tool: "A", seconds: 0.1
                ),
            ]
        ),
        OutcomeLineVector(
            "unreachable at 9:50:45 PM [GetCartIntent 0.0 s, NSURLErrorDomain -1003]; succeeded at 9:50:47 PM [GetCartIntent 0.3 s]",
            calls: [
                call(
                    "unreachable at 9:50:45 PM [GetCartIntent 0.0 s, NSURLErrorDomain -1003]", "unreachable",
                    tool: "GetCartIntent", seconds: 0.0
                ),
                call("succeeded at 9:50:47 PM [GetCartIntent 0.3 s]", "succeeded", tool: "GetCartIntent", seconds: 0.3),
            ]
        ),
        OutcomeLineVector(
            "timed out at 21:50:45 [Slow 10.0 s]",
            calls: [call("timed out at 21:50:45 [Slow 10.0 s]", "timed out", tool: "Slow", seconds: 10.0)]
        ),
        .unknown("failed (status :( at 3:01:22 PM; succeeded at 3:01:30 PM"),
        .unknown("read from disk at 9:00:05 AM"),
        .unknown("tool outcome missing"),
    ]

    @Test(arguments: designVectors)
    func readsTheDesignsVectors(vector: OutcomeLineVector) {
        #expect(ToolOutcomeLine.parse(vector.text) == vector.reads)
    }

    /// `ToolOutcomeLog.label(for:)` writes the first; kits that kept only the last call wrote the second.
    static let labelPrefixes = ["Tool calls: ", "Last tool call: "]

    @Test(arguments: labelPrefixes, designVectors)
    func readsTheSameBehindALabelPrefix(prefix: String, vector: OutcomeLineVector) {
        #expect(ToolOutcomeLine.parse(prefix + vector.text) == vector.reads)
    }

    /// 9:40:00 and 9:40:01 in the morning as ar_SA prints them: Arabic-Indic digits, a no-break space (U+00A0),
    /// then the day period. Written with escapes so that this file reads left to right.
    static let arabicTimes = [
        "\u{669}:\u{664}\u{660}:\u{660}\u{660}\u{A0}\u{635}", "\u{669}:\u{664}\u{660}:\u{660}\u{661}\u{A0}\u{635}",
    ]

    /// Lines a kit writes that the design's table leaves out. Each time is what `DateFormatter` prints for the
    /// locale named beside it.
    static let writerVectors: [OutcomeLineVector] = [
        OutcomeLineVector(
            joining: [call("failed at 3:01:22 PM", "failed"), call("succeeded at 3:01:30 PM", "succeeded")],
            after: "1 earlier call not shown; ", dropped: 1
        ),
        OutcomeLineVector(
            joining: [call("succeeded at 3:01:22 PM", "succeeded")], after: "137 earlier calls not shown; ", dropped: 137
        ),
        // en_US: a narrow no-break space (U+202F) before AM and PM, not a space.
        OutcomeLineVector(joining: [
            call("succeeded (served from cache) at 9:40:00\u{202F}AM", "succeeded", notes: "served from cache"),
            call("unreachable at 9:40:01\u{202F}AM", "unreachable"),
        ]),
        OutcomeLineVector(joining: [
            call(
                "failed at 9:40:00\u{202F}AM [GetCartIntent 0.4 s, APIError rejected]", "failed",
                tool: "GetCartIntent", seconds: 0.4
            ),
            call("succeeded at 9:40:01\u{202F}AM [GetCartIntent 0.2 s]", "succeeded", tool: "GetCartIntent", seconds: 0.2),
        ]),
        // es_MX: the day period ends with a full stop.
        OutcomeLineVector(joining: [
            call("unreachable at 9:40:00\u{202F}a.m. [GetCartIntent 0.4 s]", "unreachable", tool: "GetCartIntent", seconds: 0.4),
            call("succeeded at 9:40:01\u{202F}a.m.", "succeeded"),
        ]),
        // ko_KR: the day period comes first, then a space.
        OutcomeLineVector(joining: [
            call("succeeded at 오전 9:40:00 [GetCartIntent 0.4 s]", "succeeded", tool: "GetCartIntent", seconds: 0.4),
            call("failed at 오전 9:40:01", "failed"),
        ]),
        // fi_FI: full stops between the parts.
        OutcomeLineVector(joining: [
            call("timed out at 9.40.00 [Slow 10.0 s]", "timed out", tool: "Slow", seconds: 10.0),
            call("succeeded at 9.40.01 [Slow 0.1 s]", "succeeded", tool: "Slow", seconds: 0.1),
        ]),
        OutcomeLineVector(joining: [
            call("succeeded at \(arabicTimes[0])", "succeeded"), call("failed at \(arabicTimes[1])", "failed"),
        ]),
        // `ToolOutcomeLog.note("")` writes empty parentheses.
        OutcomeLineVector(joining: [call("succeeded () at 3:01:22 PM", "succeeded", notes: "")]),
    ]

    @Test(arguments: writerVectors)
    func readsWhatAKitWrites(vector: OutcomeLineVector) {
        #expect(ToolOutcomeLine.parse(vector.text) == vector.reads)
    }

    // MARK: The bracket

    @Test(arguments: [
        ("[Get_Cart.Intent-2 123.4 s]", "Get_Cart.Intent-2", 123.4),
        ("[Café 0.0 s]", "Café", 0.0),
        ("[GetCartIntent 0.4 s, DecodingError keyNotFound]", "GetCartIntent", 0.4),
    ])
    func readsTheToolAndTheSecondsFromTheBracket(bracket: String, tool: String, seconds: Double) {
        let text = "failed at 3:01:22 PM \(bracket)"
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "failed", tool: tool, seconds: seconds)))
    }

    /// None of these is "tool seconds s[, kind]", so the call reads without a tool or seconds.
    @Test(arguments: [
        "[]",
        "[cached]",
        "[GetCartIntent]",
        "[0.4 s]",
        "[GetCartIntent 0.4]",
        "[GetCartIntent 0.4s]",
        "[GetCartIntent 0.4 sec]",
        "[GetCartIntent  0.4 s]",
        "[GetCartIntent 0.4 s)",
        // A tool's name holds letters, digits, "_", "." and "-"; the writer puts "_" for anything else.
        "[Get Cart 0.4 s]",
        "[Get+Cart 0.4 s]",
        // The seconds have one fraction digit after a ".", whatever the locale.
        "[GetCartIntent 0,4 s]",
        "[GetCartIntent 0.45 s]",
        "[GetCartIntent 4 s]",
        "[GetCartIntent .4 s]",
        "[GetCartIntent -0.4 s]",
        "[GetCartIntent 1e1 s]",
        "[GetCartIntent nan s]",
        "[GetCartIntent \u{660}.\u{664} s]",
        // The kind follows ", ".
        "[GetCartIntent 0.4 s NSURLErrorDomain -1003]",
        "[GetCartIntent 0.4 s,NSURLErrorDomain -1003]",
    ])
    func aBracketThatIsNotTheKitsLeavesTheToolAndTheSecondsOut(bracket: String) {
        let text = "succeeded at 3:01:22 PM \(bracket)"
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded")))
    }

    /// More digits than a `Double` can hold would read as infinity.
    @Test func secondsTooLargeToCountAreLeftOut() {
        let text = "succeeded at 3:01:22 PM [GetCartIntent \(String(repeating: "9", count: 400)).9 s]"
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded")))
    }

    /// The bracket follows the call's " at ", so one inside the notes is never the call's, even when the call ends
    /// with "]" and the notes hold an " at " of their own.
    @Test(arguments: [
        ("succeeded (see [GetCartIntent 0.4 s]) at 3:01:22 PM", "see [GetCartIntent 0.4 s]"),
        ("succeeded (cached [GetCartIntent 0.4 s, retried) at 3:01:22 PM]", "cached [GetCartIntent 0.4 s, retried"),
        (
            "succeeded (ran at 3:01:20 PM [GetCartIntent 0.4 s, retried) at 3:01:22 PM]",
            "ran at 3:01:20 PM [GetCartIntent 0.4 s, retried"
        ),
    ])
    func aBracketInsideTheNotesIsNotTheCallsBracket(text: String, notes: String) {
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded", notes: notes)))
    }

    @Test func theBracketStartsAtTheLastOpeningOne() {
        let text = "succeeded at 3:01:22 PM [beta] [GetCartIntent 0.4 s]"
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded", tool: "GetCartIntent", seconds: 0.4)))
        // The kit removes "[" from a kind. Written by hand it opens the bracket, which is then not the kit's.
        let opensInTheKind = "succeeded at 3:01:22 PM [GetCartIntent 0.4 s, beta [2]"
        #expect(ToolOutcomeLine.parse(opensInTheKind) == line(call(opensInTheKind, "succeeded")))
    }

    /// The bracket opens with " [". A "[" with no space before it is part of the time.
    @Test func aBracketWithNoSpaceBeforeItIsNotTheCallsBracket() {
        let text = "succeeded at 3:01:22 PM[GetCartIntent 0.4 s]"
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded")))
    }

    @Test func textAfterTheBracketStaysInTheCallAndHidesTheBracket() {
        let text = "succeeded at 3:01:22 PM [GetCartIntent 0.4 s] and more"
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded")))
    }

    // MARK: Notes

    @Test(arguments: [
        ("succeeded (page 2 (of 3 (cached))) at 3:01:22 PM", "page 2 (of 3 (cached))"),
        ("succeeded ((a) and (b)) at 3:01:22 PM", "(a) and (b)"),
    ])
    func notesEndAtTheParenthesisThatClosesThem(text: String, notes: String) {
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded", notes: notes)))
    }

    @Test func aSeparatorInsideTheNotesDoesNotEndTheCall() {
        let first = "succeeded (retried once; failed at first) at 3:01:22 PM"
        let second = "failed at 3:01:30 PM"
        #expect(
            ToolOutcomeLine.parse("\(first); \(second)")
                == line(call(first, "succeeded", notes: "retried once; failed at first"), call(second, "failed"))
        )
    }

    // MARK: Where a call ends

    @Test func timedOutIsOneOutcomeOfTwoWords() {
        let calls = [
            call("timed out at 3:01:22 PM", "timed out"),
            call("timed out (slow host) at 3:01:40 PM", "timed out", notes: "slow host"),
            call("succeeded at 3:01:50 PM", "succeeded"),
        ]
        #expect(
            ToolOutcomeLine.parse(calls.map(\.text).joined(separator: "; "))
                == ToolOutcomeLine.Parsed(dropped: 0, calls: calls)
        )
    }

    /// A "; " ends a call only when an outcome word and then " (" or " at " follow it.
    @Test(arguments: [
        "failed at 9:00:00 AM; read from disk at 9:00:05 AM",
        "failed at 9:00:00 AM; succeeded",
        "failed at 9:00:00 AM; succeeded in 2 tries at 9:00:05 AM",
        // " at " ends with a space. Without it no call starts here; with it one does, and `isUnknown` has that line.
        "failed at 9:00:00 AM; succeeded at",
    ])
    func textAfterASeparatorThatStartsNoCallStaysInTheCallBefore(text: String) {
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "failed")))
    }

    /// Every call these parts make: each outcome, without notes and with notes that look like the start of
    /// another call, at a time that ends with letters and one that ends with digits, with each kind of bracket.
    static let grammarCalls: [ToolOutcomeLine.Call] = {
        let outcomes = ["succeeded", "timed out", "unreachable", "failed"]
        let notes: [String?] = [nil, "attempt 1; failed (401)", "retried once; timed out at gateway"]
        let times = ["3:01:22\u{202F}PM", "오전 9:40:00"]
        let brackets: [(text: String, tool: String?, seconds: Double?)] = [
            ("", nil, nil),
            (" [GetCartIntent 0.4 s]", "GetCartIntent", 0.4),
            (" [Slow 10.0 s, NSURLErrorDomain -1003]", "Slow", 10.0),
        ]
        var calls: [ToolOutcomeLine.Call] = []
        for outcome in outcomes {
            for note in notes {
                for time in times {
                    for bracket in brackets {
                        let detail = note.map { " (\($0))" } ?? ""
                        calls.append(call(
                            "\(outcome)\(detail) at \(time)\(bracket.text)", outcome,
                            notes: note, tool: bracket.tool, seconds: bracket.seconds
                        ))
                    }
                }
            }
        }
        return calls
    }()

    /// Lists at most this many misread lines, so a broken reader does not print every pair.
    static let misreadShown = 3

    @Test func readsEveryPairOfCallsTheGrammarAllows() {
        var misread: [String] = []
        for first in Self.grammarCalls {
            for second in Self.grammarCalls where misread.count < Self.misreadShown {
                let text = "\(first.text); \(second.text)"
                if ToolOutcomeLine.parse(text) != line(first, second) { misread.append(text) }
            }
        }
        #expect(misread == [])
    }

    /// The line is matched by Unicode scalar. Matched by character, the first would be unknown, because the
    /// combining accent joins the "(" before it, and the second would be two calls, because the Greek question
    /// mark (U+037E) equals ";".
    @Test func matchesDelimitersByUnicodeScalar() {
        let accented = "succeeded (\u{301}a la carte) at 3:01:22 PM"
        #expect(ToolOutcomeLine.parse(accented) == line(call(accented, "succeeded", notes: "\u{301}a la carte")))
        let greek = "failed at 9:00:00 AM\u{37E} succeeded at 9:00:05 AM"
        #expect(ToolOutcomeLine.parse(greek) == line(call(greek, "failed")))
    }

    // MARK: The time

    /// U+000A to U+000D, U+0085, U+2028 and U+2029. A time holds none of them.
    static let lineBreaks = ["\u{A}", "\u{B}", "\u{C}", "\u{D}", "\u{85}", "\u{2028}", "\u{2029}"]

    /// Each line break, and the two of "\r\n", in each place of a time: inside it, at its start, before the
    /// bracket, before the next call, and in the time of a later call.
    static let linesWithALineBreakInATime: [String] = (lineBreaks + ["\r\n"]).flatMap { lineBreak in
        [
            "succeeded at 3:01:22\(lineBreak)PM",
            "succeeded at \(lineBreak)3:01:22 PM",
            "succeeded at 3:01:22 PM\(lineBreak) [GetCartIntent 0.4 s]",
            "succeeded at 3:01:22 PM\(lineBreak); failed at 3:01:30 PM",
            "failed at 3:01:22 PM; succeeded at 3:01:30\(lineBreak)PM [GetCartIntent 0.4 s]",
        ]
    }

    @Test(arguments: linesWithALineBreakInATime)
    func aLineBreakInATimeIsUnknown(text: String) {
        #expect(ToolOutcomeLine.parse(text) == nil)
    }

    /// Two labels read as one text, without brackets (kit 0.4.x) and with them. Read as one call, the second line
    /// would be the end of the first call's time and would hide the call that failed.
    @Test(arguments: [
        "Tool calls: succeeded at 3:01:22 PM\nTool calls: failed at 3:01:30 PM",
        "Tool calls: succeeded at 3:01:22 PM [A 0.4 s]\nTool calls: failed at 3:01:30 PM [A 0.2 s]",
        "Tool calls: succeeded at 3:01:22 PM [A 0.4 s]\nTool calls: failed at 3:01:30 PM",
    ])
    func twoLinesAreUnknown(text: String) {
        #expect(ToolOutcomeLine.parse(text) == nil)
    }

    /// Kit 0.4.x writes a note's line break as it is, and the white space around the whole text is not in a time.
    @Test(arguments: lineBreaks)
    func aLineBreakOutsideTheTimeStillReads(lineBreak: String) {
        let notes = "line one\(lineBreak)line two"
        let noted = "succeeded (\(notes)) at 3:01:22 PM"
        #expect(ToolOutcomeLine.parse(noted) == line(call(noted, "succeeded", notes: notes)))
        let plain = "failed at 3:01:22 PM"
        #expect(ToolOutcomeLine.parse(lineBreak + plain + lineBreak) == line(call(plain, "failed")))
        let bracketed = "failed at 3:01:22 PM [GetCartIntent 0.4 s]"
        #expect(
            ToolOutcomeLine.parse(bracketed + lineBreak)
                == line(call(bracketed, "failed", tool: "GetCartIntent", seconds: 0.4))
        )
    }

    /// The scalars on each side of the line breaks (U+0009, U+000E, U+0084, U+0086, U+2027, U+202A) and the no-break
    /// spaces a time is written with (U+00A0, U+202F). None is a line break.
    @Test(arguments: ["\u{9}", "\u{E}", "\u{84}", "\u{86}", "\u{2027}", "\u{202A}", "\u{A0}", "\u{202F}"])
    func aTimeHoldsAnyScalarThatIsNotALineBreak(scalar: String) {
        let text = "succeeded at 3:01:22\(scalar)PM"
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded")))
    }

    // MARK: Cases the reader rule leaves open

    /// The design says that a bracket of another shape leaves the call readable and that the time is never empty.
    /// With nothing between " at " and such a bracket, the call reads as it did before the time had a rule.
    @Test(arguments: ["succeeded at  [cached]", "succeeded at [cached]", "succeeded at [3:01:22 PM]"])
    func aCallWithOnlyABracketOfAnotherShapeAfterAtStillReads(text: String) {
        #expect(ToolOutcomeLine.parse(text) == line(call(text, "succeeded")))
    }

    /// The rule is about the time. The bracket after it is not looked through for a line break.
    @Test func aLineBreakInTheBracketStillReads() {
        let kind = "succeeded at 3:01:22 PM [GetCartIntent 0.4 s, APIError\nrejected]"
        #expect(ToolOutcomeLine.parse(kind) == line(call(kind, "succeeded", tool: "GetCartIntent", seconds: 0.4)))
        let otherShape = "succeeded at 3:01:22 PM [see\nbelow]"
        #expect(ToolOutcomeLine.parse(otherShape) == line(call(otherShape, "succeeded")))
    }

    /// "Never empty" is read as written: a time of white space is a time.
    @Test func aTimeOfWhitespaceOnlyStillReads() {
        let bracketed = "succeeded at   [GetCartIntent 0.4 s]"
        #expect(
            ToolOutcomeLine.parse(bracketed) == line(call(bracketed, "succeeded", tool: "GetCartIntent", seconds: 0.4))
        )
        let first = "succeeded at  "
        let second = "failed at 3:01:30 PM"
        #expect(ToolOutcomeLine.parse("\(first); \(second)") == line(call(first, "succeeded"), call(second, "failed")))
    }

    @Test func anEmptyStringIsUnknown() {
        #expect(ToolOutcomeLine.parse("") == nil)
    }

    @Test(arguments: [" ", "\n", "\t \u{202F}\n"])
    func onlyWhitespaceIsUnknown(text: String) {
        #expect(ToolOutcomeLine.parse(text) == nil)
    }

    /// The summary trims an outcome before it reads it; a label read from the screen comes as the app wrote it.
    @Test func whitespaceAroundTheLineIsIgnored() {
        let text = "succeeded at 3:01:22 PM [GetCartIntent 0.4 s]"
        #expect(
            ToolOutcomeLine.parse(" \tTool calls: \(text)\n")
                == line(call(text, "succeeded", tool: "GetCartIntent", seconds: 0.4))
        )
        #expect(ToolOutcomeLine.parse("\nnone ") == line())
    }

    /// White space is what Unicode calls white space, not only the ASCII kind: here a narrow no-break space
    /// (U+202F), a no-break space (U+00A0), a line separator (U+2028) and a next line (U+0085).
    static let linesInsideUnicodeWhitespace: [OutcomeLineVector] = [
        OutcomeLineVector("\u{202F}none\u{A0}", calls: []),
        OutcomeLineVector(
            "\u{2028}succeeded at 3:01:22 PM\u{85}", calls: [call("succeeded at 3:01:22 PM", "succeeded")]
        ),
    ]

    @Test(arguments: linesInsideUnicodeWhitespace)
    func unicodeWhitespaceAroundTheLineIsIgnored(vector: OutcomeLineVector) {
        #expect(ToolOutcomeLine.parse(vector.text) == vector.reads)
    }

    @Test(arguments: labelPrefixes)
    func noneBehindALabelPrefixIsNoCalls(prefix: String) {
        #expect(ToolOutcomeLine.parse(prefix + "none") == line())
    }

    /// A log that dropped calls still shows the newest ones, so the count is always followed by a call.
    @Test(arguments: [
        "2 earlier calls not shown",
        "2 earlier calls not shown; ",
        "1 earlier call not shown",
        "Tool calls: 2 earlier calls not shown; none",
    ])
    func theDroppedPartWithNoCallAfterItIsUnknown(text: String) {
        #expect(ToolOutcomeLine.parse(text) == nil)
    }

    /// The log writes no count of 0 and no leading zero. Written by hand, a count reads as the number it is, with
    /// "call" after 1 and "calls" after any other.
    @Test(arguments: [
        ("0 earlier calls not shown; ", 0),
        ("007 earlier calls not shown; ", 7),
        ("01 earlier call not shown; ", 1),
    ])
    func aDroppedCountTheLogNeverWritesReadsAsItsNumber(droppedText: String, dropped: Int) {
        let text = "succeeded at 3:01:22 PM"
        #expect(ToolOutcomeLine.parse(droppedText + text) == line(dropped: dropped, call(text, "succeeded")))
    }

    @Test(arguments: [
        // A label with nothing after it, and two labels, the same one or not: one label is stripped, once.
        "Tool calls: ",
        "Tool calls: Tool calls: none",
        "Tool calls: Last tool call: none",
        "Tool calls: Last tool call: succeeded at 3:01:22 PM",
        "Last tool call: Tool calls: none",
        // Whitespace is ignored around the line only, not after the label.
        "Tool calls:  none",
        // "none" and the outcome words are matched as the kit writes them, and "none" is the whole line.
        "None",
        "none so far",
        "Succeeded at 3:01:22 PM",
        // An outcome word starts a call only with " (" or " at " after it.
        "succeeded",
        "succeeded at",
        "failed to load at 9:00:05 AM",
        "succeeded(cached) at 3:01:22 PM",
        // The notes are followed by " at ", and they end at the first parenthesis that closes them.
        "succeeded (cached) 3:01:22 PM",
        "succeeded (see :)) at 3:01:22 PM",
        "succeeded (cached",
        // A call has a time. The white space after a line is not one, so a line cut right after " at " ends
        // with a call that has none.
        "succeeded at ; failed at 3:01:30 PM",
        "succeeded at ",
        "succeeded at 3:01:22 PM; failed at ",
        "succeeded at 3:01:22 PM; failed at \n",
        "succeeded at 3:01:22 PM; failed (x) at ",
        // The bracket is not the time, so a call with nothing between " at " and its bracket has none either,
        // whether the bracket has its own space before it or only the one that ends " at ".
        "succeeded at  [A 0.1 s]",
        "succeeded at [A 0.1 s]",
        "failed at  [GetCartIntent 0.4 s, APIError rejected]; succeeded at 3:01:30 PM [GetCartIntent 0.2 s]",
        "succeeded at 3:01:22 PM [A 0.2 s]; failed at [A 0.1 s]",
        // One call that does not read makes the whole line unknown, wherever it is: the last one, or one between
        // calls that read, whether it is the notes that never close, the " at " that is missing or the time.
        "succeeded at 3:01:22 PM; failed (status :( at 3:01:30 PM",
        "Tool calls: 2 earlier calls not shown; succeeded at 3:01:22 PM; timed out (slow host at 3:01:30 PM; failed at 3:01:40 PM",
        "succeeded at 3:01:22 PM; failed (productId 99999) 3:01:30 PM; succeeded at 3:01:40 PM",
        "succeeded at 3:01:22 PM; failed at ; succeeded at 3:01:40 PM",
        // The log writes "1 earlier call" and "N earlier calls", and nothing between.
        "1 earlier calls not shown; succeeded at 3:01:22 PM",
        "2 earlier call not shown; succeeded at 3:01:22 PM",
        // A dropped count too large to count with.
        "99999999999999999999 earlier calls not shown; succeeded at 3:01:22 PM",
    ])
    func isUnknown(text: String) {
        #expect(ToolOutcomeLine.parse(text) == nil)
    }
}

struct ToolOutcomeLineGainedTests {
    /// The most calls the log shows; beyond that it counts the ones it dropped (`ToolOutcomeLog.callLimit`).
    static let shown = 20

    /// Calls numbered from 1, each a minute after the one before, so a test can tell which ones came back.
    static func calls(_ numbers: ClosedRange<Int>, outcome: String = "succeeded") -> [String] {
        numbers.map { "\(outcome) at 3:\($0 < 10 ? "0" : "")\($0):00 PM" }
    }

    /// The log's summary when it shows these calls, after `dropped` if it dropped some.
    static func summary(_ numbers: ClosedRange<Int>, dropped: String = "") -> String {
        dropped + calls(numbers).joined(separator: "; ")
    }

    /// The log's summary after `total` calls: the newest `shown` of them, after the count of the ones it dropped.
    static func log(after total: Int) -> String {
        guard total > 0 else { return "none" }
        let dropped = switch max(total - shown, 0) {
        case 0: ""
        case 1: "1 earlier call not shown; "
        case let count: "\(count) earlier calls not shown; "
        }
        return summary(max(total - shown, 0) + 1...total, dropped: dropped)
    }

    static func gained(from before: String, to now: String) -> [String]? {
        ToolOutcomeLine.gained(from: before, to: now)?.map(\.text)
    }

    @Test func nothingIsGainedWhenNoCallWasAdded() {
        #expect(Self.gained(from: Self.summary(1...2), to: Self.summary(1...2)) == [])
        #expect(Self.gained(from: "none", to: "none") == [])
    }

    @Test func oneCallGained() {
        #expect(Self.gained(from: Self.summary(1...2), to: Self.summary(1...3)) == Self.calls(3...3))
    }

    @Test func twoCallsGainedOldestFirst() {
        #expect(Self.gained(from: Self.summary(1...2), to: Self.summary(1...4)) == Self.calls(3...4))
    }

    @Test func aFirstCallIsGainedFromNone() {
        #expect(Self.gained(from: "none", to: Self.summary(1...1)) == Self.calls(1...1))
    }

    @Test func countsTheCallsTheLogDropped() {
        let full = Self.summary(1...Self.shown)
        let oneOver = Self.summary(2...Self.shown + 1, dropped: "1 earlier call not shown; ")
        let threeOver = Self.summary(4...Self.shown + 3, dropped: "3 earlier calls not shown; ")
        #expect(Self.gained(from: full, to: oneOver) == Self.calls(Self.shown + 1...Self.shown + 1))
        #expect(Self.gained(from: oneOver, to: threeOver) == Self.calls(Self.shown + 2...Self.shown + 3))
        #expect(Self.gained(from: threeOver, to: threeOver) == [])
    }

    @Test func gainsNoMoreThanTheCallsShown() {
        let muchLater = Self.summary(31...30 + Self.shown, dropped: "30 earlier calls not shown; ")
        #expect(Self.gained(from: Self.summary(1...1), to: muchLater) == Self.calls(31...30 + Self.shown))
    }

    /// The app clears its log at launch, so a lower total means every call shown is new.
    @Test func aLowerTotalMeansTheLogWasCleared() {
        #expect(Self.gained(from: Self.summary(1...3), to: Self.summary(4...4)) == Self.calls(4...4))
        #expect(Self.gained(from: Self.summary(1...3), to: "none") == [])
        let dropping = Self.summary(6...5 + Self.shown, dropped: "5 earlier calls not shown; ")
        #expect(Self.gained(from: dropping, to: Self.summary(31...50)) == Self.calls(31...50))
    }

    /// The older text, then the newer one: its label or dropped part, and its calls. A call differs at a position
    /// both texts show, so the log was cleared or a kit that keeps one call (up to 0.3.1) replaced it.
    static let clearedOrReplaced: [(String, String, [String])] = [
        ("Last tool call: succeeded at 3:01:22 PM", "Last tool call: ", ["failed at 3:05:00 PM"]),
        // Refilled to the total it had, and past it.
        ("succeeded at 3:01:22 PM; succeeded at 3:01:30 PM", "", ["failed at 4:00:00 PM", "failed at 4:00:10 PM"]),
        (summary(1...2), "", calls(1...3, outcome: "failed")),
        // The call that differs is not the last one both show; and a call that did not change is gained with it.
        (summary(1...3), "", calls(1...1, outcome: "failed") + calls(2...3)),
        (summary(1...2), "", calls(1...1) + calls(2...2, outcome: "failed")),
        // A position is the dropped count plus the index: calls are compared where the log holds them, not where
        // the text does. In the last two rows the same calls stand one position later, and one position earlier.
        (log(after: shown), "5 earlier calls not shown; ", calls(6...shown + 5, outcome: "failed")),
        (log(after: shown + 5), "5 earlier calls not shown; ", calls(6...shown + 5, outcome: "failed")),
        (summary(1...2), "1 earlier call not shown; ", calls(1...2)),
        (summary(6...7, dropped: "5 earlier calls not shown; "), "4 earlier calls not shown; ", calls(6...8)),
    ]

    /// Whatever the totals say.
    @Test(arguments: clearedOrReplaced)
    func everyCallShownIsGainedWhenOneBothTextsShowDiffers(before: String, prefix: String, now: [String]) {
        #expect(Self.gained(from: before, to: prefix + now.joined(separator: "; ")) == now)
    }

    /// How far past `shown` the totals go below: far enough that the log drops calls before and after it grew.
    static let pastShown = 25

    /// A log that only grew shows the same call at every position both texts show, so the totals decide: it gains
    /// the calls added since, as far as it still shows them. Every pair of totals up to `shown` + `pastShown`.
    @Test func aLogThatOnlyGrewGainsTheCallsAddedThatItStillShows() {
        var misread: [String] = []
        for before in 0...Self.shown + Self.pastShown {
            for now in before...Self.shown + Self.pastShown {
                let oldestGained = max(before, now - Self.shown) + 1
                let added = oldestGained > now ? [] : Self.calls(oldestGained...now)
                if Self.gained(from: Self.log(after: before), to: Self.log(after: now)) != added {
                    misread.append("from \(before) calls to \(now)")
                }
            }
        }
        #expect(misread == [])
    }

    @Test(arguments: [
        ("tool outcome missing", "succeeded at 3:01:00 PM"),
        ("succeeded at 3:01:00 PM", "tool outcome missing"),
        ("", ""),
        // The first call of the newer text reads and the one after it does not: nothing is known, not nothing gained.
        ("succeeded at 3:01:00 PM", "succeeded at 3:01:00 PM; failed (status :( at 3:02:00 PM"),
    ])
    func isUnknownWhenEitherTextIs(before: String, now: String) {
        #expect(ToolOutcomeLine.gained(from: before, to: now) == nil)
    }

    @Test func readsBothTextsWithOrWithoutTheirLabel() {
        #expect(Self.gained(from: "Tool calls: none", to: "Last tool call: " + Self.summary(1...1)) == Self.calls(1...1))
    }

    @Test func returnsTheCallsAsParsed() {
        let before = "succeeded at 3:01:22 PM"
        let added = "failed (productId 99999) at 3:01:40 PM [GetCartIntent 0.4 s]"
        #expect(
            ToolOutcomeLine.gained(from: before, to: "\(before); \(added)")
                == [call(added, "failed", notes: "productId 99999", tool: "GetCartIntent", seconds: 0.4)]
        )
    }

    /// The largest count a line can carry must not overflow the total.
    @Test func countsWithTheLargestDroppedCount() {
        let most = Self.summary(1...1, dropped: "\(Int.max) earlier calls not shown; ")
        #expect(Self.gained(from: most, to: most) == [])
        #expect(Self.gained(from: "none", to: most) == Self.calls(1...1))
    }
}
