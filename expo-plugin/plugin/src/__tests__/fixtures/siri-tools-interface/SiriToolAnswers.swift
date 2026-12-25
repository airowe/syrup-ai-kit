import Foundation

/// What the developer writes for the interface-only tools in siri-tools.json: one function for each, in a Swift
/// folder of their own. It needs no `#if`, so the app builds the same with the preview on and off.
enum SiriToolAnswers {
    static func getUnreadNotifications() async throws -> String {
        "You have 3 unread notifications. The latest are from Ana and Ben."
    }

    static func searchMessages(query: String, limit: Int) async throws -> String {
        "The first \(limit) messages about \(query) are from Ana."
    }

    static func getOrders(status: String) async throws -> String {
        "You have 2 \(status) orders: A1234 and B5678."
    }

    static func planTrip(city: String, nights: Int, budget: Double, refundable: Bool, checkIn: Date, room: String) async throws -> String {
        let total = (budget * Double(nights)).formatted(.number.precision(.fractionLength(0...2)))
        let day = checkIn.formatted(date: .abbreviated, time: .omitted)
        return "\(nights) nights in \(city) from \(day) in a \(room) room: \(total) dollars\(refundable ? ", refundable" : "")."
    }
}
