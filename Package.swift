// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BrowserPicker",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "BrowserPicker",
            path: "Sources/BrowserPicker",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-platform_version",
                    "-Xlinker", "macos",
                    "-Xlinker", "14.0",
                    "-Xlinker", "27.0",
                ]),
            ]
        )
    ]
)
