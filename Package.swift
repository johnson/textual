// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "textual",
  platforms: [
    .macOS(.v15),
    .iOS(.v18),
    .tvOS(.v18),
    .watchOS(.v11),
    .visionOS(.v2),
  ],
  products: [
    .library(name: "Textual", targets: ["Textual"])
  ],
  dependencies: [
    .package(url: "https://github.com/pointfreeco/swift-concurrency-extras", from: "1.3.1"),
    .package(url: "https://github.com/pointfreeco/swift-snapshot-testing", from: "1.18.7"),
    // RaTeX — pure-Rust KaTeX-compatible math typesetter (C ABI + Swift wrapper).
    // Sibling checkout on disk (same layout convention as the NeuraScribe app's
    // ../NeuraScribeGrit reference; scripts/bootstrap.sh clones it). Requires the
    // prebuilt platforms/ios/RaTeX.xcframework produced inside that checkout by
    // `bash scripts/build-apple-xcframework.sh`.
    .package(path: "../ratex-neurascribe-fork"),
  ],
  targets: [
    .target(
      name: "Textual",
      dependencies: [
        .product(name: "ConcurrencyExtras", package: "swift-concurrency-extras"),
        .product(name: "RaTeX", package: "ratex-neurascribe-fork"),
      ],
      resources: [
        .process("Internal/Highlighter/Prism")
      ],
      swiftSettings: [
        .define(
          "TEXTUAL_ENABLE_LINKS",
          .when(platforms: [.macOS, .macCatalyst, .iOS, .watchOS, .visionOS])),
        .define(
          "TEXTUAL_ENABLE_TEXT_SELECTION",
          .when(platforms: [.macOS, .macCatalyst, .iOS, .visionOS])),
      ]
    ),
    .testTarget(
      name: "TextualTests",
      dependencies: [
        "Textual",
        .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
      ],
      exclude: [
        "Internal/TextInteraction/__Snapshots__",
        "StructuredText/__Snapshots__",
      ],
      resources: [.copy("Fixtures")],
      swiftSettings: [
        .define(
          "TEXTUAL_ENABLE_TEXT_SELECTION",
          .when(platforms: [.macOS, .macCatalyst, .iOS, .visionOS]))
      ]
    ),
  ]
)
