import AppIntents
import SyrupAIKit

private let tool = SiriTool(appName: "Sample App") { error in
    (error as? MyAPIError) == .serverDown ? .unreachable : nil
}

@available(iOS 27.3, macOS 27.3, visionOS 27.3, *)
@AppIntent(.tool)
struct GetCartIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Cart"
    static let description = IntentDescription("Says what is in the person's cart and what it costs.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = await tool.answer { describe(try await MyAPI.shared.cart()) }
        return .result(value: answer, dialog: "\(answer)")
    }
}
