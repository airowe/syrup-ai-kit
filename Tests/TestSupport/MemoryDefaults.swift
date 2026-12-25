import Foundation
import os

/// Defaults that live in memory. A suite made for one test would leave a file in ~/Library/Preferences.
public final class MemoryDefaults: UserDefaults, @unchecked Sendable {
    private let values = OSAllocatedUnfairLock(uncheckedState: [String: Any]())

    public init() {
        super.init(suiteName: nil)!
    }

    @available(*, unavailable)
    override init?(suiteName: String?) {
        fatalError("MemoryDefaults has no suite")
    }

    override public func object(forKey key: String) -> Any? {
        values.withLockUnchecked { $0[key] }
    }

    override public func set(_ value: Any?, forKey key: String) {
        values.withLockUnchecked { $0[key] = value }
    }

    override public func removeObject(forKey key: String) {
        values.withLockUnchecked { $0[key] = nil }
    }

    override public func dictionary(forKey key: String) -> [String: Any]? {
        object(forKey: key) as? [String: Any]
    }

    override public func string(forKey key: String) -> String? {
        object(forKey: key) as? String
    }
}
