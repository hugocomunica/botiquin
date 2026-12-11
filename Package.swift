// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Botiquin",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "CSMART", path: "Sources/CSMART"),
        .executableTarget(
            name: "Botiquin",
            dependencies: ["CSMART"],
            path: "Sources/Botiquin",
            linkerSettings: [.linkedFramework("IOKit")]
        )
    ]
)
