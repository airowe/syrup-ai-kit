/// The text a static text element shows, as UI automation reads it.
///
/// On iOS a static text's string is its label. On macOS it's the element's value, and the label is usually empty,
/// so an empty label falls back to the value.
package enum StaticTextContent {
    package static func text(label: String, value: Any?) -> String {
        if !label.isEmpty { return label }
        return value as? String ?? ""
    }
}
