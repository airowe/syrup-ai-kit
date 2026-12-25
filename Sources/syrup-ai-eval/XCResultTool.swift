#if os(macOS)
import Foundation
import SyrupAIEvalSummary

extension ResultBundleTool {
    /// The `xcresulttool` of the selected Xcode.
    static let xcrun = ResultBundleTool(
        exportAttachments: { bundle, folder in
            let arguments = ["export", "attachments", "--path", bundle, "--output-path", folder.path]
            guard let tool = xcresulttool(arguments, standardOutput: FileHandle.nullDevice) else { return -1 }
            tool.waitUntilExit()
            return tool.terminationStatus
        },
        testResults: { bundle in
            let output = Pipe()
            let arguments = ["get", "test-results", "tests", "--path", bundle, "--compact"]
            guard let tool = xcresulttool(arguments, standardOutput: output) else { return nil }
            // Read before waiting: the tool blocks once the pipe is full.
            let results = try? output.fileHandleForReading.readToEnd()
            tool.waitUntilExit()
            return tool.terminationStatus == 0 ? results : nil
        }
    )
}

/// Starts `xcrun xcresulttool`; nil when it can't be started.
private func xcresulttool(_ arguments: [String], standardOutput: Any) -> Process? {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/xcrun")
    process.arguments = ["xcresulttool"] + arguments
    process.standardOutput = standardOutput
    do {
        try process.run()
    } catch {
        return nil
    }
    return process
}
#endif
