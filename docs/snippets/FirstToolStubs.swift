// What FirstTool.swift expects your app to have. scripts/typecheck-readme.sh compiles the two together.

enum MyAPIError: Error { case serverDown }

struct Cart: Sendable { let products: [String] }

struct MyAPI: Sendable {
    static let shared = MyAPI()

    func cart() async throws -> Cart { Cart(products: ["Oat milk"]) }
}

func describe(_ cart: Cart) -> String { "Your cart has \(cart.products.joined(separator: ", "))." }
