// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "pilot-light",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "pilot-light", targets: ["pilot-light"]),
    ],
    targets: [
        .target(
            name: "PilotLightCore",
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("IOKit"),
                .linkedFramework("VideoToolbox"),
            ]
        ),
        .executableTarget(name: "pilot-light", dependencies: ["PilotLightCore"]),
        .testTarget(name: "PilotLightCoreTests", dependencies: ["PilotLightCore"]),
    ]
)
