// swift-tools-version: 6.2
import PackageDescription

let evaluationFrameworks: [LinkerSetting] = ["XCTest", "Evaluations", "AppIntentsTesting"]
    .map { .linkedFramework($0, .when(platforms: [.iOS, .macOS])) }

let package = Package(
    name: "SyrupAIKit",
    platforms: [.iOS(.v17), .macOS(.v15)],
    products: [
        .library(name: "SyrupAIKit", targets: ["SyrupAIKit"]),
        .library(name: "SyrupAIEvalKit", targets: ["SyrupAIEvalKit"]),
        .executable(name: "syrup-ai-eval", targets: ["syrup-ai-eval"]),
    ],
    targets: [
        .target(name: "SyrupAIKit"),
        .target(name: "SyrupAIEvalCore"),
        .target(
            name: "SyrupAIEvalKit", dependencies: ["SyrupAIKit", "SyrupAIEvalCore", "SyrupAIEvalSummary"],
            linkerSettings: evaluationFrameworks
        ),
        .target(name: "SyrupAIEvalSummary", dependencies: ["SyrupAIEvalCore"]),
        .executableTarget(name: "syrup-ai-eval", dependencies: ["SyrupAIEvalSummary"]),
        .target(name: "TestSupport", path: "Tests/TestSupport"),
        .testTarget(name: "SyrupAIKitTests", dependencies: ["SyrupAIKit", "TestSupport"]),
        .testTarget(
            name: "SyrupAIKitSwift5Tests", dependencies: ["SyrupAIKit", "TestSupport"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "SyrupAIEvalCoreTests", dependencies: ["SyrupAIEvalCore", "SyrupAIKit", "TestSupport"]),
        .testTarget(name: "SyrupAIEvalSummaryTests", dependencies: ["SyrupAIEvalSummary"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
