// swift-tools-version: 6.0

// The iOS app, built with xtool on Linux (`xtool dev build` / `xtool dev`, see README.md) and
// with Xcode on GitHub's Mac for the App Store (project.yml). The model geometry and the rules
// live in the FacetCore package next to this file, so they can be tested on Linux.

import PackageDescription

let package = Package(
  name: "FacetStudio",
  platforms: [
    .iOS(.v17),
    .macOS(.v14),
  ],
  products: [
    // An xtool project should contain exactly one library product, the app.
    .library(name: "FacetStudio", targets: ["FacetStudio"]),
  ],
  dependencies: [
    .package(path: "FacetCore"),
  ],
  targets: [
    .target(
      name: "FacetStudio",
      dependencies: [.product(name: "FacetCore", package: "FacetCore")],
      swiftSettings: [.swiftLanguageMode(.v5)]
    ),
  ]
)
