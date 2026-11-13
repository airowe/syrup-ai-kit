import Foundation
import NaturalLanguage

/// Finds the answer sentence in an item's text and the pieces of it an app tries to highlight.
public enum AnswerText {
    /// The first sentence of `text` containing `phrase`, ignoring case; nil when there is none.
    public static func sentence(containing phrase: String, in text: String) -> String? {
        guard !phrase.isEmpty else { return nil }
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var found: String?
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            guard text[range].range(of: phrase, options: .caseInsensitive) != nil else { return true }
            found = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            return false
        }
        return found
    }

    /// The strings to try highlighting, in order: the whole sentence, then windows of 8, 5, 3 and 2 words,
    /// longest first, with the windows that contain a number before the others.
    public static func pieces(of sentence: String) -> [String] {
        let whole = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !whole.isEmpty else { return [] }
        let words = whole.split(whereSeparator: \.isWhitespace).map(String.init)
        var pieces = [whole]
        for size in windowSizes where size <= words.count {
            let windows = (0...(words.count - size)).map { words[$0..<($0 + size)].joined(separator: " ") }
            let numbered = windows.filter(containsDigit)
            let rest = windows.filter { !containsDigit($0) }
            for window in numbered + rest where !pieces.contains(window) {
                pieces.append(window)
            }
        }
        return pieces
    }

    /// The first piece of `sentence` that `count` finds exactly once on screen; nil when none is unique.
    /// A piece found several times is skipped, which keeps the highlight off matches elsewhere on the page.
    /// `count` runs on the caller's actor, so it can read main-actor views.
    public static func firstUniqueMatch(
        of sentence: String, isolation: isolated (any Actor)? = #isolation, count: (String) async -> Int
    ) async -> String? {
        for piece in pieces(of: sentence) where await count(piece) == 1 {
            return piece
        }
        return nil
    }

    private static let windowSizes = [8, 5, 3, 2]

    private static func containsDigit(_ text: String) -> Bool {
        text.contains(where: \.isNumber)
    }
}
