# Facet Studio

iPhone + iPad app that makes models for 3D printing and downloads them as STL files: lamp shades,
bowls, containers and boxes.
Model 1: the lamp shade from the Facet Bulb web page (globe / egg / barrel, size, facets, wall,
E27 / E14 / custom socket, bulb fit, overhang, filament, cost, print time), plus in the app: 5 more
shapes (bell, cone, drum, gem, hourglass), height, twist, diamonds/panels, ribs/waves/crystal, an M10
pendant-cord hole, Surprise me, a bulb warning
with one-tap fixes, and room previews (living room, kids' room, hallway, bedroom; day/night).
Styles (all round models): low-poly, smooth, fluted, spiral, ripple, knurled (`Style.swift`, `Catalog.swift`).
Bowls + containers (`Vessel.swift`): 4 + 4 shapes, optional lid (printed upside down beside it, plug inside
the rim; containers can have a screw cap instead, `Screw.swift`: 45° thread on a neck above a 45° shoulder, 0.6 mm play) and stacking foot (45° step into the rim below; shapes narrower at the base nest instead).
Boxes (`Box.swift`): width/depth/height, corner radius, same lid + stacking. Capacity in ml.
Free: 1 STL download a week. Facet Studio Unlimited: US$4.99/month. App Store plan: `APPSTORE.md`.

## Folders
| Path | What |
|---|---|
| `ios/FacetCore/` | Swift package without UIKit: geometry (port of the web page), STL writer, facet edges, Details texts, free-download rule, rating rule, store scenes. **Tests run on Linux.** |
| `ios/Sources/FacetStudio/` | The SwiftUI app: layout, controls, SceneKit preview, rooms (`RoomScene.swift`), download + share sheet, paywall (StoreKit 2), settings |
| `ios/Resources/` | App icon, Caveat title font (+ licence), privacy manifest, launch colour |
| `ios/Package.swift`, `ios/xtool.yml` | Build on Linux with xtool |
| `ios/project.yml` | Xcode project for GitHub's Mac (XcodeGen), used for TestFlight / App Store |
| `ios/store/listing.md` | App Store texts, subscription, review notes |
| `reference/geometry.js` | The web page's geometry, unchanged except the bulb-fit fix (see the file) |
| `tools/golden.mjs` | Writes the reference numbers the Swift tests compare with |
| `tools/make_icon.py` | Draws the app icon from the real mesh |
| `website/` | Pages for celikovic.xyz/facet-studio/ (privacy policy, support) |
| `.github/workflows/` | `ios.yml` (tests + build on push), `ios-testflight.yml`, `store-shots.yml` |

## Commands
```sh
cd ios/FacetCore && swift test                  # core tests (Linux, ~4 min: mesh checks of every shape × style)
cd ios && xtool dev build                       # compile the app for iOS on Linux
cd ios && xtool-new install --usb xtool/FacetStudio.app   # put it on a plugged-in iPhone/iPad
node tools/golden.mjs                           # after changing reference/geometry.js
uv run --with pillow --with numpy python tools/make_icon.py
```

## Differences from the web page
- Bulb fit used the bulb 3 mm (the plate) lower than the preview drew it; the app uses the drawn position.
- A custom socket hole can't be wider than the bottom plate allows (3 mm of plate kept around it);
  without that, a big hole in a small shade broke the mesh.
- Printer size and currency are settings instead of one fixed printer and Kč.
- STL header says "Facet Studio <model>"; file names start with `lampshade-`, `bowl-`, `container-` or `box_`.

## Screenshot scenes
`-storeScene <name>` opens a fixed design without saving anything or asking the App Store:
living, spiral, bowl, container, box, globe, bedroom, twist, kids, hallway, details, unlimited
(FacetCore/StoreScenes.swift; a test checks each one fits the bed, the bulb, and prints without supports).
