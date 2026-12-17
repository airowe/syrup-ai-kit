import AppIntents
import Foundation
import SiriAIKit
import Synchronization

// Spike probe, not part of the example's pattern: does Siri resolve a record parameter by name through a
// SiriRecordQuery? See docs/spikes/record-parameters.md.

struct ProbeProductEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Product"
    static let defaultQuery = ProbeProductQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    static let catalog = [
        ProbeProductEntity(id: "p1", name: "Oatly Oat Milk 1L"),
        ProbeProductEntity(id: "p2", name: "Oat Milk Barista"),
        ProbeProductEntity(id: "p3", name: "Whole Milk 2L"),
    ]
}

struct ProbeProductQuery: SiriRecordQuery {
    typealias Entity = ProbeProductEntity
    static let tool = SiriTool(appName: DemoAPI.appName)

    /// Every call Siri made to the query since the last tool run, so the tool's outcome shows them.
    static let calls = Mutex<[String]>([])

    func search(_ text: String) async throws -> [ProbeProductEntity] {
        Self.calls.withLock { $0.append("matching \"\(text)\"") }
        if EvalSwitch.probeSearchFails.isOn() { throw URLError(.notConnectedToInternet) }
        let words = text.lowercased().split(separator: " ")
        return ProbeProductEntity.catalog.filter { product in
            words.allSatisfy { product.name.lowercased().contains($0) }
        }
    }

    func records(ids: [String]) async throws -> [ProbeProductEntity] {
        Self.calls.withLock { $0.append("for \(ids.joined(separator: ","))") }
        return ProbeProductEntity.catalog.filter { ids.contains($0.id) }
    }
}

@AppIntent(.tool)
struct ProbeAddToCartIntent: AppIntent {
    static let title: LocalizedStringResource = "Add to Cart"
    static let description = IntentDescription("Adds one product to the person's cart and says which product was added.")

    @Parameter(title: "Product", description: "The product to add, as the person names it, like \"oat milk\".")
    var product: ProbeProductEntity

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = await ProbeProductQuery.tool.answer {
            for call in ProbeProductQuery.calls.withLock({ calls in defer { calls.removeAll() }; return calls }) {
                ToolOutcomeLog.standard.note(call)
            }
            ToolOutcomeLog.standard.note("added \(product.id)")
            return "Added \(product.name) to your cart."
        }
        return .result(value: answer, dialog: "\(answer)")
    }
}

