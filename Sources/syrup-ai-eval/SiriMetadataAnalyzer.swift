#if os(macOS)
import Foundation
import SyrupAIEvalSummary

/// What `sirimetadataanalyzer` of the selected Xcode prints for an app; nil when it can't be started.
func siriMetadataAnalysis(of app: String) -> AnalyzerOutput? {
    // Errors go to a file, because a second pipe that nobody empties would block the tool once it is full.
    let errorFile = FileManager.default.temporaryDirectory.appending(path: "syrup-ai-eval-\(UUID().uuidString).txt")
    guard FileManager.default.createFile(atPath: errorFile.path, contents: nil),
          let errors = try? FileHandle(forWritingTo: errorFile)
    else { return nil }
    defer { try? FileManager.default.removeItem(at: errorFile) }
    let output = Pipe()
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/xcrun")
    process.arguments = ["sirimetadataanalyzer", app, "--format", "json"]
    process.standardOutput = output
    process.standardError = errors
    do {
        try process.run()
    } catch {
        return nil
    }
    let printed = (try? output.fileHandleForReading.readToEnd()) ?? Data()
    process.waitUntilExit()
    return AnalyzerOutput(output: printed, errors: (try? String(contentsOf: errorFile, encoding: .utf8)) ?? "")
}
#endif
