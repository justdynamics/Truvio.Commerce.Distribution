# surface-swift — the Swift storefront content surface

**Kind:** `surface` · **Swift:** 2.5.0 (needs DW 10.29 or newer) · **Last proven on Swift 2.4.0 / DW 10.28.1-PreRelease**

Born in the Swift 2.4 roll-forward base split: `base` 3.0.0 became **framework-only** and
ALL Swift content moved here. This layer is what the Swift (Razor) frontend needs, packaged
as a self-contained surface — the exact mirror of `surface-headless` for the classic
storefront leg.

## What this layer ships

| Piece | Content |
|---|---|
| `replace/_content` | The full structural page tree of the `Swift 2` area (EN, area 3) — framework pages (Customer Center incl. per-role permissions, checkout, account, navigation), item types bindings, layouts. |
| `merge/_content` | The ENTIRE former base merge tree: bootstrap content (Home, site chrome, About, posts, dealers, footer navs, newsletter examples) in the Swift 2 area — field-level merge, customer edits survive. |
| `replace/_sql/UrlPath` | The friendly-URL redirect table (see the UrlPath decision below). |
| `repositories/TruvioCommerce` | The storefront product repository: `Products.index`, `Products.query`, `Products.facets` and `Build+Index.task`. On a host whose index builds are drained by the Repository task handler, a repository folder with no `Build+Index.task` is never rebuilt, whatever a build call reports. |
| `files/` | Template overrides and the assets they read, including `Images/Icons/cube.svg`, the icon every `Swift-v2_Dashboard_*` template reads. |
| Customer center dashboard | `Customer center/Overview` is the Swift 2.4 dashboard (1.16.0): HelloUser and the welcome text, then per-role widget rows. Buyer (`Customers` 1325): Number Orders / Spent this month / Open quotes; Chart Monthly spending + List Pending quotes; List Recent orders + List Favorites. The three buyer widget rows are granted to `Account Admin` (1270) too, and for a member of 1270 with a customer number every order widget calls `orders/search` with `RetrieveMode=useCustomerNumber`, so the admin reads the whole account; a buyer keeps the stock self scope (`useUserId`). Favorites stays personal. CSR (1292): Number Open quotes, List Quotes needing attention, List Recent account orders. One 3Columns row of `Swift-v2_Feature` tiles stays below as an example of the tile form (My addresses, My profile, My returns). Widget `BaseLink` values are plain `Default.aspx?ID=<page>` strings: a JSON link envelope makes `TryGetLink` return page id 0 and every widget throws on `GetPage(0)` (Foundry #205). |
| Account functions (1.22.0) | Reorder on My orders and Account > Orders; the account admin invites colleagues on Account > Users; favourites show names and a quantity box; the order page shows the reference, tracking and documents an order has. Documents are order fields of the file type. Behaviour checks: `tools/flows/Invoke-StorefrontFlows.ps1`, on a scratch or proving site. |
| Product page stock and related products (1.24.0) | A bundle and a product that can be ordered at zero show their stock state on the product page and the list card ("Available to order" with the expected date). A product without related products shows no related list, where stock Swift listed any products. Behaviour checks: `tools/flows/product-functions.json`. |
| `itemtypes/` | **Its own 128 `ItemType_Swift-v2_*.xml` definitions from the official Swift v2.5.0 design package** — the surface registers its item types itself (self-contained; the gate overlays them via `Deploy-LayerFilesOverlay` before deserialize). |
| `config/swift-content-2.4.json` | The content predicates: `Site framework` (Deploy, areaId 3) + the 10 Seed content predicates + UrlPath + the content-scoped exclude maps (`excludeFieldsByItemType`, `excludeXmlElementsByType`). |
| `surface.contract-notes.json` | The content-scoped contract bits that moved OUT of `base.contract.json`: content anchors (area 3, `/swift-2`), per-environment Area exclusions, protected Swift item types, navDepth obligation, title rules — and the UrlPath decision record. |
| Area ecommerce currency | The `Swift 2` area ships `AreaEcomCurrencyId` `USD` in both mode trees (EUR from 1.13.3, USD from 1.16.0 with base 4.0.0). USD is a base-owned constant, not a per-environment value, and an unbound area on DW 10.28 resolves the request culture's currency - an `/en-us/` storefront then serves carts in a currency no `EcomPrices` row carries and every price row is inert (Foundry #1232). The merge document also carries `AreaEcomCountryCode` `US` (1.16.0). `AreaEcomShopId` deliberately stays per-environment: binding it makes DW enforce group-in-shop and every subgroup PDP dies in `IsGroupInCorrectShop`, because only the four top groups carry an `EcomShopGroupRelation` row. |

## The UrlPath decision (recorded here per RUN-SWIFT-24)

**UrlPath ships in surface-swift, not in base 3.0.0.**

The table's single row is a 301 friendly-URL redirect (`products-*` →
`Default.aspx?ID=50`) bound to `UrlPathAreaId 3` **and** a Swift page id. Friendly URLs
resolve against pages; a framework-only base ships no areas and no pages, so a base-owned
UrlPath row would dangle (route with no target) and force base re-proves on every Swift
page churn. Friendly URLs → pages ⇒ the row travels with the content it routes.
The same decision is recorded in `layers/base/BASE.md`.

## Known limits

- **No `ReorderReplacement` service page.** Swift's `ExpressBuySearchResponse.cshtml` builds the
  Express Buy Replace modal's feed URL from `GetPageIdByNavigationTag("ReorderReplacement")`.
  The page tree ships no page with that navigation tag, and none was found in the Swift
  v2.5.0 source to copy. A discontinued product with a `ProductReplacementProductId` therefore
  shows a Replace button whose modal opens empty and whose row reads "null" after Accept
  (Foundry #1597). Keep `ProductReplacementProductId` empty in sample data and in a demo's own
  catalogue.

## Composition

Editions compose this surface via `surfaces: ["surface-swift@<version>"]`, where `<version>`
is the `version` in this layer's `layer.json`; copy the ref from an edition that already pins
it (`editions/swift-demo.json`, `editions/base-swift.json`) rather than typing it. The gate
rejects a ref whose semver differs from `layer.json`. Gate order: base framework → sample-data catalog →
**surface-swift** → feature fragments (features add content INTO these areas, so the
surface lands first). The content asserts (language-layer round-trip, permissions parity,
title integrity) bind to this layer's trees.

## Provenance

- Content: the curated commerce content trees carried forward from base 2.4.1 and
  re-proven on Swift 2.4 / DW 10.28.1-PreRelease by the gate. **Every demo-facing
  string is a function-descriptive placeholder** (1.4.0): visible copy reads
  `Placeholder — <function>`, e.g. `Placeholder — hero headline (customer value
  proposition)`. The literal word `Placeholder` is the machine-detectable marker a
  design gate scans for (`/placeholder/i`), so copy left un-replaced at build time
  fails loudly rather than shipping to a prospect. `Page presets/` follows the same
  convention: a preset is the reinfection vector — a builder clones it to make a page,
  so any real-world copy left there comes back on every page built from it.
  The same holds on the product page (the Features list and the FAQ under every product) and
  on the Delivery contact cards, whose email and phone read `Placeholder - support email
  address` and `Placeholder - support phone number`; the design gate's
  placeholder pattern accepts an ASCII hyphen after the marker word as well as a dash.
- Item types: official Swift v2.5.0 design package (`Swift_v2.5.0_Files.zip`,
  github.com/dynamicweb/Swift release v2.5.0).
- **PreRelease attestation:** proven on DW **10.28.1-PreRelease** (operator-approved
  override of the stable-only rule). A stable re-prove sweep is mandatory when DW 10.28
  reaches NuGet stable.
