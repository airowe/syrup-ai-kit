import Testing
@testable import SyrupAIKit

struct AnswerTextTests {
    static let text = "The Eiffel Tower is in Paris. The tower is 330 metres (1,083 ft) tall, about the same height as an 81-storey building. It opened in 1889."

    @Test(arguments: [
        ("tall", "The tower is 330 metres (1,083 ft) tall, about the same height as an 81-storey building."),
        ("OPENED", "It opened in 1889."),
        ("elevator", nil),
        ("", nil),
    ] as [(String, String?)])
    func findsTheFirstSentenceWithThePhrase(phrase: String, expected: String?) {
        #expect(AnswerText.sentence(containing: phrase, in: Self.text) == expected)
    }

    @Test func piecesPutTheSentenceThenNumberedWindowsFirst() {
        let pieces = AnswerText.pieces(of: "It is 330 metres tall")
        #expect(pieces == [
            "It is 330 metres tall",
            "It is 330", "is 330 metres", "330 metres tall",
            "is 330", "330 metres", "It is", "metres tall",
        ])
    }

    @Test(arguments: [("Paris.", ["Paris."]), ("", []), ("   ", [])])
    func shortSentencesGiveNoEmptyPieces(sentence: String, expected: [String]) {
        #expect(AnswerText.pieces(of: sentence) == expected)
    }

    @Test func picksTheFirstPieceThatMatchesExactlyOnce() async {
        let counts = ["It is 330 metres tall": 0, "is 330 metres": 2, "330 metres tall": 1]
        var asked: [String] = []
        let match = await AnswerText.firstUniqueMatch(of: "It is 330 metres tall") { piece in
            asked.append(piece)
            return counts[piece] ?? 3
        }
        #expect(match == "330 metres tall")
        #expect(asked == ["It is 330 metres tall", "It is 330", "is 330 metres", "330 metres tall"])
    }

    @Test func noHighlightWhenEveryPieceMatchesSeveralTimes() async {
        #expect(await AnswerText.firstUniqueMatch(of: "It is 330 metres tall") { _ in 4 } == nil)
    }

    @MainActor
    @Test func countsOnTheMainActorWithMainActorState() async {
        let page = MainActorPage(text: "It is 330 metres tall")
        let match = await AnswerText.firstUniqueMatch(of: "It is 330 metres tall") { page.count($0) }
        #expect(match == "It is 330 metres tall")
    }
}

@MainActor
private final class MainActorPage {
    let text: String
    init(text: String) { self.text = text }
    func count(_ piece: String) -> Int { text.components(separatedBy: piece).count - 1 }
}
