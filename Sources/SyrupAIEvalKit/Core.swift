/// The parts that don't need Apple's evaluation frameworks live in their own module, because those frameworks can't
/// load on a Mac older than 27.3 and would take `swift test` down with them.
@_exported import SyrupAIEvalCore
