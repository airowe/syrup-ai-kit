import Foundation

/// Where an ``AnswerLink`` puts the highlight sentence in its URL.
public enum HighlightEncoding: Sendable, Equatable {
    /// A web text fragment, `#:~:text=<sentence>`.
    case textFragment
    /// A query item, `?<name>=<sentence>`, for routers that drop fragments.
    case queryItem(String)

    /// The query item `highlight`.
    public static let highlight: HighlightEncoding = .queryItem("highlight")
}

/// A link to the item a Siri answer came from, carrying the answer sentence to highlight.
public struct AnswerLink: Sendable, Equatable {
    public let item: URL
    public let highlight: String?
    public let encoding: HighlightEncoding

    public init(item: URL, highlight: String?, encoding: HighlightEncoding = .textFragment) {
        self.item = item
        self.highlight = highlight
        self.encoding = encoding
    }

    /// The item's URL with the highlight added; the item itself when there is no highlight.
    public var url: URL {
        guard let highlight, !highlight.isEmpty, let encoded = Self.encode(highlight) else { return item }
        switch encoding {
        case .textFragment:
            let separator = item.fragment == nil ? "#" : ""
            return URL(string: item.absoluteString + separator + Self.fragmentDirective + encoded) ?? item
        case .queryItem(let name):
            guard var components = URLComponents(url: item, resolvingAgainstBaseURL: false) else { return item }
            let pair = "\(name)=\(encoded)"
            components.percentEncodedQuery = components.percentEncodedQuery.map { "\($0)&\(pair)" } ?? pair
            return components.url ?? item
        }
    }

    /// Splits a URL made by ``url`` back into the item and its highlight.
    public static func parse(_ url: URL, encoding: HighlightEncoding = .textFragment) -> AnswerLink {
        switch encoding {
        case .textFragment:
            let string = url.absoluteString
            guard let range = string.range(of: fragmentDirective) else {
                return AnswerLink(item: url, highlight: nil, encoding: encoding)
            }
            var itemString = String(string[..<range.lowerBound])
            if itemString.hasSuffix("#") { itemString.removeLast() }
            let highlight = String(string[range.upperBound...]).removingPercentEncoding
            return AnswerLink(item: URL(string: itemString) ?? url, highlight: nonEmpty(highlight), encoding: encoding)
        case .queryItem(let name):
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let items = components.percentEncodedQueryItems,
                  let index = items.lastIndex(where: { $0.name == name })
            else { return AnswerLink(item: url, highlight: nil, encoding: encoding) }
            let highlight = items[index].value?.removingPercentEncoding
            var remaining = items
            remaining.remove(at: index)
            if remaining.isEmpty {
                components.percentEncodedQuery = nil
            } else {
                components.percentEncodedQueryItems = remaining
            }
            return AnswerLink(item: components.url ?? url, highlight: nonEmpty(highlight), encoding: encoding)
        }
    }

    private static let fragmentDirective = ":~:text="

    private static let allowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: ",-&=#+?")
        return set
    }()

    private static func encode(_ text: String) -> String? {
        text.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        return text
    }
}
