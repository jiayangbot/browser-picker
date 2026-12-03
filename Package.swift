// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "BrowserPicker",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "BrowserPicker",
            path: "Sources/BrowserPicker",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-platform_version",
                    "-Xlinker", "macos",
                    "-Xlinker", "26.0",
                    "-Xlinker", "27.0",
                ]),
            ]
        ),
        .testTarget(
            name: "BrowserPickerTests",
            dependencies: ["BrowserPicker"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
