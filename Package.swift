// swift-tools-version:5.9
import PackageDescription

// Embeds Info.plist into bare executables so `swift run` builds get usage
// descriptions (required by Speech framework) without an .app bundle.
let embedInfoPlist: [LinkerSetting] = [
    .unsafeFlags([
        "-Xlinker", "-sectcreate",
        "-Xlinker", "__TEXT",
        "-Xlinker", "__info_plist",
        "-Xlinker", "Sources/NotchReader/Resources/Info.plist",
    ])
]

let package = Package(
    name: "NotchReader",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", exact: "1.10.0"),
    ],
    targets: [
        // Pure logic: tokenizer, markdown strip, layout, aligner, VAD, geometry, player, settings model.
        .target(
            name: "NotchReaderCore",
            path: "Sources/NotchReaderCore"
        ),
        // The menu bar app.
        .executableTarget(
            name: "NotchReader",
            dependencies: [
                "NotchReaderCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ],
            path: "Sources/NotchReader",
            exclude: ["Resources"],
            linkerSettings: embedInfoPlist
        ),
        // Synthetic audio alignment check.
        .executableTarget(
            name: "nr-align-check",
            dependencies: ["NotchReaderCore"],
            path: "Sources/nr-align-check",
            linkerSettings: embedInfoPlist
        ),
        // Command Line Tools ship no XCTest, so the suite is an executable using a shim
        // (Tests/XCTestShim) and a generated registry. Run with Scripts/test.sh.
        .target(
            name: "XCTest",
            path: "Tests/XCTestShim"
        ),
        .executableTarget(
            name: "NotchReaderTests",
            dependencies: ["NotchReaderCore", "XCTest"],
            path: "Tests/NotchReaderTests",
            swiftSettings: [.unsafeFlags(["-enable-testing"])]
        ),
    ]
)
