# Facet Studio → App Store

## Decided (Anel, 2026-12-22)
- **Name: Facet Studio**, not lamp-specific: the lamp shade is the first model, bowls and other models
  can follow. Bundle ID **com.anelcelik.FacetStudio** (permanent once the app exists in App Store Connect).
- **Free download, 1 STL download a week free**, otherwise **Facet Studio Unlimited, US$4.99/month**
  for unlimited downloads. Product ID `com.anelcelik.FacetStudio.unlimited.monthly`.
- iPhone + iPad.

## Taken as defaults (say if any should change)
- The week runs from the free download (7 days later the next one is free). The same design again
  within that week is free (save + AirDrop). Kept in the Keychain, so deleting the app doesn't reset it.
- A download counts only when the share sheet reports the file was saved or sent.
- Printer bed: the user sets it (first launch, the "Printer bed" row above Size, Settings); presets are plain sizes, never printer names (Anel, 2026-12-22). Default 220 × 220 × 250.
  No printer brand names in the app or listing.
- Filament price in the phone's currency (Kč, €, $ …) with a starting value per currency.
- Socket: E27, E14, or a custom hole size (for US E26/E12 rings: measure the ring).
- English only for 1.0. Rating prompt (Apple's sheet) from the 2nd download, at most every 120 days.
- Family Sharing off (can be turned on later, never off again). Not in the Kids category. Age 4+.
- Privacy: Data Not Collected. Contact info@celikovic.xyz (as Dots & Boxes and Una Piano).
- Pages at celikovic.xyz/facet-studio/ (index, privacy-policy, support), set up like una-piano/.

## Steps
| # | Who | What | State |
|---|---|---|---|
| 1 | Claude | GitHub repo `anelcelik/facet-studio` (public = free Mac minutes), push → `ios.yml` builds + tests on GitHub's Mac | ✅ 2026-12-22 |
| 2 | Claude | Repo secrets for signing (same App Store Connect key as Dots & Boxes) | ✅ 2026-12-22 |
| 3 | Claude | Register bundle ID com.anelcelik.FacetStudio through the API | ✅ 33Q789JWQQ |
| 4 | **Anel** | App Store Connect › Apps › + New App: iOS, name **Facet Studio**, English (U.S.), bundle ID com.anelcelik.FacetStudio, SKU `FACETSTUDIO` (the API can't create apps) | ✅ app id 6850581359 |
| 5 | Claude | Price (free), countries (all but China, like the other apps), subscription group + product + prices, listing from `ios/store/listing.md`, age rating, review notes | – |
| 6 | Anel | Website: hand `website/` to the server's assistant (README there), like Una Piano | – |
| 7 | Claude | `gh workflow run store-shots.yml` → iPhone 6.9" + iPad 13" screenshots; upload | – |
| 8 | Claude | `gh workflow run ios-testflight.yml` → TestFlight | – |
| 9 | Anel | TestFlight on the iPhone/iPad: try a free download, the paywall, a sandbox purchase | – |
| 10 | Anel | App Privacy (Data Not Collected) in the web UI; attach the first subscription to version 1.0.0 (web UI only, Apple's rule) | – |
| 11 | Claude, needs OK | Submit for review | – |

Scripts for steps 5 and 7 (outside this public repo, because of the review contact):
`~/Projects/apps/iphone-ipad/facet-studio-asc/` — `setup_sales.py`, `fill_listing.py`,
`upload_shots.py DIR`; run each with `~/Projects/IOS/Playground/app-store-connect-tools/.venv/bin/python -I`.

## Notes
- Apple's guideline 3.1.2: the paywall shows name, length, price, auto-renew text, Restore Purchases,
  Terms of Use (Apple's standard EULA) and Privacy Policy; the description has the same links.
- Apple wants a price for every country, China included, even though the app isn't sold there
  (Una Piano's "missing metadata" on 2026-11-26).
- The EU shows the app only once the account's DSA trader status is approved (same as the other apps).
