#if canImport(AppIntents) && canImport(UIKit)
import AppIntents
import UIKit

@available(iOS 27.3, *)
extension AppIntent {
    /// Brings the app forward and opens `link`, so the person lands on the item the answer came from with the
    /// answer highlighted. Does nothing for a nil link. Call it after the answer is computed; if the app can't come
    /// forward, Siri's answer is unaffected.
    ///
    /// The tool must declare `static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]`.
    ///
    /// - Parameter open: opens the link in the app. The default suits custom URL schemes; pass your own when your
    ///   links route another way, for example through `NSUserActivity`.
    public func showAnswer(
        _ link: AnswerLink?,
        opening open: @escaping @MainActor @Sendable (URL) -> Void = { UIApplication.shared.open($0) }
    ) async {
        guard let link else { return }
        do {
            try await continueInForeground(nil, alwaysConfirm: false)
        } catch {
            return
        }
        let url = link.url
        await MainActor.run { open(url) }
    }
}
#endif
