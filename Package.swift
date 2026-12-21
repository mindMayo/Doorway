// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Doorway",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.0.0"),
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.0.0")
    ],
    targets: [
        .executableTarget(
            name: "Doorway",
            dependencies: [
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/Doorway",
            linkerSettings: [
                // SPM doesn't embed/rpath frameworks the way Xcode does; build.sh copies
                // Sparkle.framework into Contents/Frameworks, and the executable needs to
                // know to look for it there at launch.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        )
    ]
)
