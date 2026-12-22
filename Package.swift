// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TrafficReport",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        // The library carries all app code so the test target can import it;
        // the executable below is a thin @main wrapper.
        .library(name: "TrafficReport", targets: ["TrafficReport"]),
    ],
    dependencies: [
        // The agent bridge: Unix socket, JSON-RPC 2.0, the trafficreportctl
        // plumbing and the ~/.agents/skills link.
        .package(url: "https://github.com/pangzi-club/msp.git", from: "0.1.2"),
        // The report format: spec model, expressions, the JSONL stream
        // compiler, the SwiftUI renderer and the native component catalog.
        .package(url: "https://github.com/vercel-labs/json-render.git", from: "0.24.0"),
    ],
    targets: [
        .target(
            name: "TrafficReport",
            dependencies: [
                .product(name: "MSP", package: "msp"),
                .product(name: "JSONRenderCore", package: "json-render"),
                .product(name: "JSONRenderSwiftUI", package: "json-render"),
                .product(name: "JSONRenderCatalog", package: "json-render"),
            ],
            path: "Sources/TrafficReport",
            resources: [
                .process("Resources"),
                // .process flattens subdirectories, so the bundled skill gets
                // its own .copy root to keep AgentSkill/<skill>/SKILL.md intact.
                .copy("AgentSkill")
            ]
        ),
        .executableTarget(
            name: "TrafficReportApp",
            dependencies: [
                "TrafficReport",
                .product(name: "MSP", package: "msp"),
            ],
            path: "Sources/TrafficReportApp"
        ),
        .testTarget(
            name: "TrafficReportTests",
            dependencies: [
                .target(name: "TrafficReport"),
                .product(name: "MSP", package: "msp"),
                .product(name: "JSONRenderCatalog", package: "json-render"),
            ],
            path: "Tests/TrafficReportTests"
        )
    ]
)

