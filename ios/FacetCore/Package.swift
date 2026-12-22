// swift-tools-version: 6.0

// Facet Bulb's logic without UIKit/SwiftUI: the lamp shade geometry (a port of
// the web page, checked against it in the tests), STL export, the figures in
// the Details list, the free-download rule and the App Store scenes.
// Builds and tests on Linux: `swift test` in this folder.

import PackageDescription

let package = Package(
  name: "FacetCore",
  platforms: [
    .iOS(.v17),
    .macOS(.v14),
  ],
  products: [
    .library(name: "FacetCore", targets: ["FacetCore"]),
  ],
  targets: [
    .target(name: "FacetCore"),
    .testTarget(
      name: "FacetCoreTests",
      dependencies: ["FacetCore"],
      resources: [.copy("Resources/golden.json")]
    ),
  ]
)
