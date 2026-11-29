// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "AdroitKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AdroitKit", targets: ["AdroitKit"])
    ],
    targets: [
        // Built from adroit-link by `just link`; see scripts/build-link.sh.
        .binaryTarget(name: "AdroitLinkFFI", path: "Frameworks/AdroitLinkFFI.xcframework"),
        // UniFFI's generated bindings, written by `just link` beside this
        // package's own sources.
        .target(
            name: "AdroitLink",
            dependencies: ["AdroitLinkFFI"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(name: "AdroitProtocol"),
        .target(name: "AdroitKit", dependencies: ["AdroitProtocol", "AdroitLink"]),
        .testTarget(
            name: "AdroitProtocolTests",
            dependencies: ["AdroitProtocol"],
            resources: [.copy("Resources/protocol.json")]
        ),
        .testTarget(name: "AdroitKitTests", dependencies: ["AdroitKit"]),
    ]
)
