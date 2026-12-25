/// Reads the line `ToolOutcomeLog` writes about the calls of a run, with or without the label in front of it:
///
///     Tool calls: 1 earlier call not shown; failed (productId 99999) at 3:01:40 PM [GetCartIntent 0.4 s]
///
/// A line from kit 0.4.x ends each call at its time, with no bracket. Both kinds read.
package enum ToolOutcomeLine {
    package struct Call: Equatable, Sendable {
        /// One of the four outcome words.
        package let outcome: String
        /// The text between the parentheses.
        package let notes: String?
        /// nil for a 0.4.x line, which has no bracket.
        package let tool: String?
        /// nil for a 0.4.x line.
        package let seconds: Double?
        /// The whole call as written.
        package let text: String
    }

    package struct Parsed: Equatable, Sendable {
        package let dropped: Int
        package let calls: [Call]
    }

    /// nil when the text is not in the kit's format ("unknown").
    package static func parse(_ text: String) -> Parsed? {
        // White space around the line is not part of it. The white space after the line is left in `rest` until
        // the calls are found: it can begin with the space that ends " at ", when the line was cut right there.
        var rest = Substring(text).unicodeScalars.drop(while: \.properties.isWhitespace)
        for label in labels {
            if rest.skip(label) { break }
        }
        if rest.withoutWhitespaceAtTheEnd.elementsEqual(none.unicodeScalars) { return Parsed(dropped: 0, calls: []) }
        let dropped = dropped(from: &rest)
        var calls: [Call] = []
        repeat {
            guard let call = call(from: &rest) else { return nil }
            calls.append(call)
        } while rest.skip(separator)
        return Parsed(dropped: dropped, calls: calls)
    }

    /// The calls `now` has that `before` did not, oldest first. nil when either text is unknown.
    package static func gained(from before: String, to now: String) -> [Call]? {
        guard let before = parse(before), let now = parse(now) else { return nil }
        let gain = now.total - before.total
        // The log was cleared in between when its total went down, and cleared or its one call replaced (kits up to
        // 0.3.1 keep one) when it shows another call where it showed one before. Every call it shows now is new.
        return gain < 0 || !now.showsTheCalls(of: before) ? now.calls : Array(now.calls.suffix(gain))
    }

    private static let labels = ["Tool calls: ", "Last tool call: "]
    private static let none = "none"
    private static let outcomes = ["succeeded", "timed out", "unreachable", "failed"]
    private static let separator = "; "
    private static let bracketOpening = " ["

    /// Removes what the log says about the calls it no longer shows, and returns how many they are.
    private static func dropped(from rest: inout Scalars) -> Int {
        var ahead = rest
        let digits = ahead.prefix(while: \.isASCIIDigit)
        ahead.removeFirst(digits.count)
        guard let count = Int(String(digits)),
              ahead.skip(count == 1 ? " earlier call not shown" : " earlier calls not shown"),
              ahead.skip(separator)
        else { return 0 }
        rest = ahead
        return count
    }

    /// Removes the call `rest` starts with and returns it. nil when it doesn't start with a call.
    private static func call(from rest: inout Scalars) -> Call? {
        let start = rest
        guard let outcome = outcomes.first(where: { rest.starts(with: $0) }) else { return nil }
        rest.removeFirst(outcome.unicodeScalars.count)
        var notes: String?
        if rest.skip(" (") {
            guard let close = closingParenthesis(in: rest) else { return nil }
            notes = String(rest[..<close])
            rest = rest[rest.index(after: close)...]
        }
        guard rest.starts(with: " at ") else { return nil }
        // The space that ends " at " stays in `rest`: with no time after it, it is the space of the bracket's " [".
        rest.removeFirst(" at".unicodeScalars.count)
        let afterAt = rest[..<endOfCall(in: rest)]
        let opening = startOfBracket(in: afterAt)
        let bracket = opening.flatMap { toolAndSeconds(inBracket: afterAt[$0...]) }
        let time = afterAt[..<(opening ?? afterAt.endIndex)].dropFirst()
        guard !time.contains(where: \.isLineBreak),
              // A bracket of another shape leaves the call readable, with a time before it or with none.
              !time.isEmpty || (opening != nil && bracket == nil)
        else { return nil }
        rest = rest[afterAt.endIndex...]
        return Call(
            outcome: outcome, notes: notes, tool: bracket?.tool, seconds: bracket?.seconds,
            text: String(start[..<afterAt.endIndex])
        )
    }

    /// Where the parenthesis that opens just before `rest` closes. Parentheses inside it nest.
    private static func closingParenthesis(in rest: Scalars) -> Scalars.Index? {
        var depth = 1
        for index in rest.indices {
            switch rest[index] {
            case "(": depth += 1
            case ")": depth -= 1
            default: continue
            }
            if depth == 0 { return index }
        }
        return nil
    }

    /// Where the call ends: at the next "; " with the start of another call after it, or at the end of the line,
    /// which is before the white space after it. The time is never read, so a "; " on its own could be part of it.
    private static func endOfCall(in rest: Scalars) -> Scalars.Index {
        rest.indices.first { index in
            var next = rest[index...]
            return next.skip(separator) && startsCall(next)
        } ?? rest.withoutWhitespaceAtTheEnd.endIndex
    }

    /// Whether `rest` starts with an outcome word and then " (" or " at ".
    private static func startsCall(_ rest: Scalars) -> Bool {
        outcomes.contains { outcome in
            var rest = rest
            return rest.skip(outcome) && (rest.starts(with: " (") || rest.starts(with: " at "))
        }
    }

    /// Where the call's bracket opens: at the last " [" of what follows " at" in the call, when that ends with "]".
    /// What lies before it, after the space that ends " at ", is the time.
    private static func startOfBracket(in afterAt: Scalars) -> Scalars.Index? {
        guard afterAt.last == "]" else { return nil }
        return afterAt.indices.last { afterAt[$0...].starts(with: bracketOpening) }
    }

    /// The tool and the seconds in " [tool seconds s]" or " [tool seconds s, kind]". nil for a bracket of another
    /// shape.
    private static func toolAndSeconds(inBracket bracket: Scalars) -> (tool: String, seconds: Double)? {
        let parts = bracket.dropFirst(bracketOpening.unicodeScalars.count).dropLast()
            .split(separator: " " as Unicode.Scalar, maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2].elementsEqual("s".unicodeScalars) || parts[2].starts(with: "s, "),
              isToolName(parts[0]), let seconds = seconds(parts[1])
        else { return nil }
        return (String(parts[0]), seconds)
    }

    /// The writer puts "_" for every character of a tool's name but letters, digits, "_", "." and "-".
    private static func isToolName(_ text: Scalars) -> Bool {
        !text.isEmpty && Substring(text).allSatisfy { $0.isLetter || $0.isNumber || "_.-".contains($0) }
    }

    /// Digits, a "." and one digit. `Double` reads the "." the same in every locale, but on its own it would
    /// also read "1e3", "0x1p3" and "nan".
    private static func seconds(_ text: Scalars) -> Double? {
        let whole = text.prefix(while: \.isASCIIDigit)
        let fraction = text[whole.endIndex...]
        guard !whole.isEmpty, fraction.count == 2, fraction.first == ".", fraction.last?.isASCIIDigit == true,
              let seconds = Double(String(text)), seconds.isFinite
        else { return nil }
        return seconds
    }
}

/// The line is matched by Unicode scalar, not by character. A character can join a delimiter to what follows it
/// (the "(" before a note that starts with a combining mark), and a character can equal a delimiter it is not
/// (the Greek question mark U+037E equals ";").
private typealias Scalars = Substring.UnicodeScalarView

private extension Scalars {
    func starts(with literal: String) -> Bool {
        starts(with: literal.unicodeScalars)
    }

    /// Removes `literal` from the start, when it is there.
    mutating func skip(_ literal: String) -> Bool {
        guard starts(with: literal) else { return false }
        removeFirst(literal.unicodeScalars.count)
        return true
    }

    var withoutWhitespaceAtTheEnd: Scalars {
        var scalars = self
        while scalars.last?.properties.isWhitespace == true { scalars.removeLast() }
        return scalars
    }
}

private extension Unicode.Scalar {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }

    /// U+000A to U+000D, U+0085, U+2028 and U+2029.
    var isLineBreak: Bool {
        ("\u{A}"..."\u{D}").contains(self) || self == "\u{85}" || ("\u{2028}"..."\u{2029}").contains(self)
    }
}

private extension ToolOutcomeLine.Parsed {
    /// Every call since the log was last cleared, shown or not. A count too large to add to stays at the largest.
    var total: Int {
        let (total, overflowed) = dropped.addingReportingOverflow(calls.count)
        return overflowed ? .max : total
    }

    /// Whether this text has the call `earlier` has at every position both show. A call's position is the count of
    /// the calls dropped before it plus its index, so it stays the same when the log drops older calls.
    func showsTheCalls(of earlier: Self) -> Bool {
        let droppedSince = dropped - earlier.dropped
        return zip(calls.dropFirst(max(-droppedSince, 0)), earlier.calls.dropFirst(max(droppedSince, 0)))
            .allSatisfy { $0.text == $1.text }
    }
}
