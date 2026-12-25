import Foundation
import os
import Testing
import SyrupAIKit
import TestSupport

/// This file imports the kit as an app does, without `@testable`, so it compiles only against the public API.
struct PublicAPITests {
    @Test func anAppCanBuildACallToTestItsHandler() {
        let call = ToolCall(
            tool: "GetCartIntent", outcome: "failed", failure: .failed, seconds: 0.4,
            notes: ["retried once"], error: "offline"
        )
        #expect(call.tool == "GetCartIntent")
        #expect(call.outcome == "failed")
        #expect(call.failure == .failed)
        #expect(call.seconds == 0.4)
        #expect(call.notes == ["retried once"])
        #expect(call.error == "offline")
    }

    @Test func anAppCanNameItsToolsAndBeToldOfEveryCall() async throws {
        let calls = OSAllocatedUnfairLock(initialState: [ToolCall]())
        let tool = SiriTool(
            appName: "Siri Spike", outcomes: ToolOutcomeLog(defaults: MemoryDefaults()),
            onCall: { call in calls.withLock { $0.append(call) } }
        )
        let reply = await tool.answer(named: "GetCartIntent") { "Your cart has 3 products." }
        #expect(reply == "Your cart has 3 products.")
        #expect(try await tool.run(named: "GetOrderIntent") { 7 } == 7)
        #expect(calls.withLock { $0.map(\.tool) } == ["GetCartIntent", "GetOrderIntent"])
    }
}
