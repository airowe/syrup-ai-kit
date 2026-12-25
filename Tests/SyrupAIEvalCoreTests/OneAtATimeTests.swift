import Testing
@testable import SyrupAIEvalCore

/// What the callers of a test did, in the order they did it.
@MainActor final class Events {
    private(set) var all: [String] = []

    func add(_ event: String) { all.append(event) }
}

/// Holds a task where it waits until another task opens it.
@MainActor final class Gate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func open() {
        isOpen = true
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiting.append($0) }
    }
}

struct Refused: Error, Equatable {}

@MainActor struct OneAtATimeTests {
    static let app = "com.example.app"
    /// Turns a caller gives up while it holds the app, so that one let in too early would get to run.
    static let turnsGivenUp = 10

    static func giveUpTurns() async {
        for _ in 0..<turnsGivenUp { await Task.yield() }
    }

    /// Waits for the tasks, but not for long: a caller that is never let in must fail its test, not hang the run.
    static func settle(_ tasks: [Task<Void, Never>], within limit: Duration = .seconds(5)) async {
        let settled = Gate()
        Task {
            for task in tasks { await task.value }
            settled.open()
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            settled.open()
        }
        await settled.wait()
        timer.cancel()
    }

    @Test func aSecondCallerWaitsUntilTheFirstIsDone() async {
        let turns = OneAtATime()
        let events = Events()
        let firstBegan = Gate()
        let secondAsked = Gate()
        let first = Task {
            await turns.run(Self.app) {
                events.add("first begins")
                firstBegan.open()
                await secondAsked.wait()
                await Self.giveUpTurns()
                events.add("first ends")
            }
        }
        let second = Task {
            await firstBegan.wait()
            events.add("second asks")
            secondAsked.open()
            await turns.run(Self.app) {
                events.add("second begins")
                await Self.giveUpTurns()
                events.add("second ends")
            }
        }
        await Self.settle([first, second])
        #expect(events.all == ["first begins", "second asks", "first ends", "second begins", "second ends"])
    }

    @Test func callersGoInTheOrderTheyAsked() async {
        let turns = OneAtATime()
        let events = Events()
        let callers = [1, 2, 3]
        // asked[0] opens when the holder has the app, asked[n] when caller n has asked for it.
        let asked = (0...callers.count).map { _ in Gate() }
        let holder = Task {
            await turns.run(Self.app) {
                asked[0].open()
                await asked[callers.count].wait()
                await Self.giveUpTurns()
                events.add("holder ends")
            }
        }
        let waiting = callers.map { caller in
            Task {
                await asked[caller - 1].wait()
                asked[caller].open()
                await turns.run(Self.app) {
                    events.add("caller \(caller) begins")
                    await Self.giveUpTurns()
                    events.add("caller \(caller) ends")
                }
            }
        }
        await Self.settle([holder] + waiting)
        #expect(events.all == ["holder ends"] + callers.flatMap { ["caller \($0) begins", "caller \($0) ends"] })
    }

    @Test func aCallerForAnotherAppDoesNotWait() async {
        let turns = OneAtATime()
        let events = Events()
        let firstBegan = Gate()
        let otherIsDone = Gate()
        let first = Task {
            await turns.run(Self.app) {
                events.add("first begins")
                firstBegan.open()
                await otherIsDone.wait()
                events.add("first ends")
            }
        }
        let other = Task {
            await firstBegan.wait()
            await turns.run("com.example.other") { events.add("other runs") }
            otherIsDone.open()
        }
        await Self.settle([first, other])
        #expect(events.all == ["first begins", "other runs", "first ends"])
    }

    @Test func returnsWhatTheCallerReturned() async {
        #expect(await OneAtATime().run(Self.app) { "Your cart has 4 products." } == "Your cart has 4 products.")
    }

    @Test func aCallerAfterTheLastOneIsDoneGoesStraightIn() async {
        let turns = OneAtATime()
        let events = Events()
        let callers = Task {
            await turns.run(Self.app) { events.add("first runs") }
            await turns.run(Self.app) { events.add("second runs") }
        }
        await Self.settle([callers])
        #expect(events.all == ["first runs", "second runs"])
    }

    @Test func aCallerThatThrowsLetsTheNextOneIn() async {
        let turns = OneAtATime()
        let events = Events()
        let firstBegan = Gate()
        let secondAsked = Gate()
        let first = Task {
            try await turns.run(Self.app) {
                firstBegan.open()
                await secondAsked.wait()
                await Self.giveUpTurns()
                events.add("first throws")
                throw Refused()
            }
        }
        let second = Task {
            await firstBegan.wait()
            secondAsked.open()
            await turns.run(Self.app) { events.add("second runs") }
        }
        await #expect(throws: Refused()) { try await first.value }
        await Self.settle([second])
        #expect(events.all == ["first throws", "second runs"])
    }

    /// Many callers at once, each giving up its turn while it holds the app: none begins inside another's run.
    @Test func manyCallersNeverRunInsideEachOther() async {
        let turns = OneAtATime()
        let events = Events()
        let callers = 0..<20
        let tasks = callers.map { caller in
            Task {
                await turns.run(Self.app) {
                    events.add("begin \(caller)")
                    await Self.giveUpTurns()
                    events.add("end \(caller)")
                }
            }
        }
        await Self.settle(tasks)
        let begins = stride(from: 0, to: events.all.count, by: 2).map { events.all[$0] }
        let ends = stride(from: 1, to: events.all.count, by: 2).map { events.all[$0] }
        #expect(begins.sorted() == callers.map { "begin \($0)" }.sorted())
        #expect(ends == begins.map { "end" + $0.dropFirst("begin".count) })
    }
}
