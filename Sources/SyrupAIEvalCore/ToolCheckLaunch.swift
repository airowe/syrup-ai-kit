/// What a tool check does about the app's launch, given the launch its test process made before.
package enum ToolCheckLaunch: Equatable, Sendable {
    /// Launch the app: the process has not launched it, or it runs on a device and the switches differ.
    case launch
    /// The app is already running with these switches.
    case reuse
    /// The app is running with other switches on the Simulator, where launching it again often fails.
    case switchesDiffer

    /// - Parameter launched: the switches of the last launch this process made, or nil when it made none.
    ///   Switches are compared as a set.
    package static func decide<Switch: Hashable>(
        launched: [Switch]?, requested: [Switch], onSimulator: Bool
    ) -> ToolCheckLaunch {
        guard let launched else { return .launch }
        if Set(launched) == Set(requested) { return .reuse }
        return onSimulator ? .switchesDiffer : .launch
    }
}
