import Foundation
import Testing
@testable import SyrupAIKit

struct AnswerLinkTests {
    static let sentence = "The tower is 330 metres (1,083 ft) tall, about the same height as an 81-storey building."
    static let article = URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower")!

    @Test func textFragmentEncodesSyntaxCharacters() {
        let url = AnswerLink(item: Self.article, highlight: "a, b-c & d").url.absoluteString
        #expect(url == "https://en.wikipedia.org/wiki/Eiffel_Tower#:~:text=a%2C%20b%2Dc%20%26%20d")
    }

    @Test(arguments: [
        URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower")!,
        URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower#History")!,
        URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower?lang=en")!,
        URL(string: "myapp://article/Eiffel_Tower")!,
    ], [HighlightEncoding.textFragment, .highlight, .queryItem("q")])
    func roundTripsItemAndSentence(item: URL, encoding: HighlightEncoding) {
        let link = AnswerLink(item: item, highlight: Self.sentence, encoding: encoding)
        #expect(AnswerLink.parse(link.url, encoding: encoding) == link)
    }

    @Test func queryItemForm() {
        let url = AnswerLink(item: URL(string: "myapp://article/1")!, highlight: "330 metres", encoding: .highlight).url
        #expect(url.absoluteString == "myapp://article/1?highlight=330%20metres")
    }

    @Test(arguments: [nil, ""] as [String?])
    func noHighlightLeavesTheItemAlone(highlight: String?) {
        #expect(AnswerLink(item: Self.article, highlight: highlight).url == Self.article)
    }

    @Test func parsingAPlainLinkFindsNoHighlight() {
        #expect(AnswerLink.parse(Self.article) == AnswerLink(item: Self.article, highlight: nil))
    }
}
