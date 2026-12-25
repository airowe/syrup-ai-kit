import Foundation
@testable import SyrupAIEvalSummary

/// Files cut from built apps and from the output of Apple's analyzer. `Fixtures/build-check/README.md` says which
/// build each came from.
enum BuildFixture: String, CaseIterable {
    /// The Example app's `extract.actionsdata`, whole.
    case exampleApp = "example-app.actionsdata"
    /// The Example app built without `@AppIntent(.tool)`, cut down to the keys the kit reads.
    case exampleWithoutTheToolMarking = "example-without-the-tool-marking.actionsdata"
    /// The Example app with six probe intents added, cut down to the keys the kit reads.
    case probeTools = "probe-tools.actionsdata"
    /// What Apple's analyzer printed for the Example app, cut down to the keys the kit reads.
    case exampleAppFindings = "example-app.analyzer.json"
    /// What Apple's analyzer printed for the build with the probe intents, cut down the same way.
    case probeToolsFindings = "probe-tools.analyzer.json"

    static let folder = "build-check"

    var data: Data {
        get throws {
            let fixtures = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!
            return try Data(contentsOf: fixtures.appending(path: "\(Self.folder)/\(rawValue)"))
        }
    }
}

/// What the fixtures hold, as the kit reads them.
enum BuiltIntents {
    static let cart = BuiltIntent(
        identifier: "GetCartIntent", title: "Get Cart",
        description: "Tells the person what is in their shopping cart and what it costs.", parameters: [], isTool: true,
        speaks: true, returnsValue: true
    )

    /// `cart` as a build without `@AppIntent(.tool)` records it.
    static let cartWithoutTheToolMarking = BuiltIntent(
        identifier: cart.identifier, title: cart.title, description: cart.description, parameters: [], isTool: false,
        speaks: true, returnsValue: true
    )

    static let balance = BuiltIntent(
        identifier: "GetBalanceIntent", title: "Get Balance", description: "Tells the person their account balance.",
        parameters: [], isTool: true, speaks: false, returnsValue: true
    )
    static let cartTotal = BuiltIntent(
        identifier: "GetCartTotalIntent", title: "Get Cart Total",
        description: "Gives the total cost of one shopping cart in dollars.",
        parameters: [.init(name: "cartId", hasDescription: true)], isTool: true, speaks: false, returnsValue: true
    )
    static let quote = BuiltIntent(
        identifier: "GetQuoteIntent", title: "Get Quote of the Day", description: nil, parameters: [], isTool: false,
        speaks: true, returnsValue: false
    )
    static let refreshCart = BuiltIntent(
        identifier: "RefreshCartIntent", title: "Refresh Cart", description: nil,
        parameters: [.init(name: "cartId", hasDescription: false)], isTool: true, speaks: false, returnsValue: false
    )
    static let searchProducts = BuiltIntent(
        identifier: "SearchProductsIntent", title: "Search Products",
        description: "Searches the store's catalog and says how many products match.",
        parameters: [.init(name: "query", hasDescription: true), .init(name: "limit", hasDescription: false)],
        isTool: true, speaks: true, returnsValue: true
    )
    static let startWorkout = BuiltIntent(
        identifier: "StartWorkoutIntent", title: "Start Workout", description: "Starts a workout in the app.",
        parameters: [], isTool: true, speaks: true, returnsValue: false
    )

    /// The intents of `BuildFixture.probeTools`: six tools, one for each way a tool answers, and one intent that is not a tool.
    static let probe = [balance, cart, cartTotal, quote, refreshCart, searchProducts, startWorkout]
}
