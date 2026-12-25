import Foundation

/// Writes a call the way the outcome log stores it:
/// `succeeded (served from cache) at 3:01:22 PM [GetCartIntent 0.4 s]`.
///
/// `ToolOutcomeLine` in SyrupAIEvalCore reads this text back, so a change here is a change there. Lines from
/// 0.4 have no bracket, and the outcome word comes first in both.
enum CallLine {
    /// `bracket` is what follows the time; without it the line is the one 0.4 wrote.
    static func text(outcome: String, notes: [String], time: String, bracket: String? = nil) -> String {
        let detail = notes.isEmpty ? "" : " (\(notes.map { pairedParentheses(singleLine($0)) }.joined(separator: "; ")))"
        return "\(outcome)\(detail) at \(time)" + (bracket.map { " [\($0)]" } ?? "")
    }

    /// The line for a call `SiriTool` ran, with its tool and how long it took. When `debug` is true and the call
    /// threw, the kind of `error` follows; nothing else about the error is ever written.
    static func text(for call: ToolCall, thrown error: (any Error)? = nil, time: String, debug: Bool) -> String {
        let kind = debug ? error.map { ", " + ErrorKind.text(of: $0) } : nil
        let bracket = "\(toolToken(call.tool)) \(secondsText(call.seconds)) s\(kind ?? "")"
        return text(outcome: call.outcome, notes: call.notes, time: time, bracket: bracket)
    }

    /// A tool's name as one word, so that the bracket splits at its first space and can't start another call.
    /// The "_" written for a character can join the letter after it, so the word is rewritten until every
    /// character in it is a name's.
    static func toolToken(_ name: String) -> String {
        let token = String(name.map { isNameCharacter($0) ? $0 : "_" })
        if token.isEmpty { return "_" }
        return token.allSatisfy(isNameCharacter) ? token : toolToken(token)
    }

    /// What the grammar lets a name keep: a letter, a digit, "_", "." or "-". The reader splits the line by
    /// Unicode scalar, and a character that starts with a letter can end with a space, so only the first scalar
    /// of a name character may be ASCII.
    static func isNameCharacter(_ character: Character) -> Bool {
        let isName = character.isLetter || character.isNumber || "_.-".contains(character)
        return isName && character.unicodeScalars.dropFirst().allSatisfy { !$0.isASCII }
    }

    /// One fraction digit and a point, in every locale: the reader splits the bracket on text.
    static func secondsText(_ seconds: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), seconds)
    }

    /// The time as the person's locale writes it. Readers never parse it.
    static func time(
        _ date: Date = .now, locale: Locale = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: locale, timeZone: timeZone))
    }

    /// The notes end at the parenthesis that closes them, so one with no partner in its own note is written as a
    /// square bracket. It goes scalar by scalar, as the reader does.
    static func pairedParentheses(_ note: String) -> String {
        var scalars = Array(note.unicodeScalars)
        var open: [Int] = []
        for index in scalars.indices {
            if scalars[index] == "(" {
                open.append(index)
            } else if scalars[index] == ")", open.popLast() == nil {
                scalars[index] = "]"
            }
        }
        for index in open { scalars[index] = "[" }
        return String(String.UnicodeScalarView(scalars))
    }

    static func singleLine(_ text: String) -> String {
        String(text.map { $0.isNewline ? " " : $0 })
    }
}
