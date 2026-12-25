#if os(macOS)
import Foundation
import SyrupAIEvalSummary

/// A command adds its usage here and its name to the switch below.
let usage = "usage: syrup-ai-eval " + [SummarizeCommand.usage, CheckCommand.usage].joined(separator: "\n       syrup-ai-eval ")

let arguments = Array(CommandLine.arguments.dropFirst())
let commandArguments = Array(arguments.dropFirst())
let ran: CommandResult? = switch arguments.first {
case SummarizeCommand.name: SummarizeCommand(arguments: commandArguments)?.run(with: .xcrun)
case CheckCommand.name: CheckCommand(arguments: commandArguments)?.run(analyze: siriMetadataAnalysis)
default: nil
}
let result = ran ?? CommandResult(errors: [usage], status: 64)

try? FileHandle.standardOutput.write(contentsOf: Data(result.output.utf8))
try? FileHandle.standardError.write(contentsOf: Data(result.errors.map { $0 + "\n" }.joined().utf8))
exit(result.status)
#else
fatalError("syrup-ai-eval runs on macOS")
#endif
