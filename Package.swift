// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Botiquin",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(
            name: "Botiquin",
            path: "Sources/Botiquin",
            linkerSettings: [.linkedFramework("IOKit")]
        )
    ]
)
