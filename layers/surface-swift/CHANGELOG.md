# Changelog — surface-swift

## 1.24.0 (2026-12-13)

**MINOR. Stock on the product page for every product a buyer can order, and no related list for a
product without related products.** Two standard functions demos had to add by hand (Workbench
standard functions `product-stock-status` and `related-products`, owner ruling
`compaction-standard-functions-2026-12-08`).

- New overlay file `Templates/Designs/Swift-v2/Paragraph/Swift-v2_ProductStock.cshtml`, an override of
  the stock Swift 2.5.0 file with three edits. It renders for a bundle (`ProductType.Bom`) as well as a
  stock product; stock rendered nothing for a bundle. It renders for a product marked never out of
  stock; stock rendered nothing for one, even with a level. Such a product at zero reads
  "Available to order" (translatable) in the in-stock colour, with "Expected in stock" and the date when
  it has a future expected delivery. Measured on the sample store: Bundle Kit 42 reads "12 In stock",
  Bundle Kit 43 and Stock Item 08 read "Available to order, Expected in stock: 12/27/2026"; both read
  nothing before. A stocked product reads as before. The list card uses the same paragraph, so a
  bundle's row shows its stock as well.
- New overlay file `Templates/Designs/Swift-v2/Paragraph/Swift-v2_RelatedProductsList.cshtml`, an
  override of the stock Swift 2.5.0 file. For a product without related products stock posts an empty
  `ProductvariantId` to the list service, which reads it as no filter, so the product page listed any
  products under "Related products" ("6 out of 97"). The override renders nothing for that case (the
  editor placeholder of the visual editor stays); the theme's jump strip then leaves out its Related
  products link. Every sample product has related products, so the sample store looks the same; a
  customer data layer (`tools/sample-data`) relates only the products its data file relates.
- `tools/flows/product-functions.json`: five behaviour checks (bundle stock, available to order at zero,
  a stocked product, a product with and one without related products), played with
  `Invoke-StorefrontFlows.ps1 -FlowFile`, which takes `-Values` for a `{{name}}` placeholder and skips a
  flow whose value is missing. `tools/ci/tests/SurfaceSwiftProductPage.Tests.ps1` keeps both fixes when
  the layer is re-based.

## 1.23.0 (2026-12-09)

**MINOR. A product list row shows two or three specifications in place of the description (Foundry
#1765 step 5, owner ruling `plp-step5-build-now-2026-12-03`).**

- New overlay file `Templates/Designs/Swift-v2/Paragraph/Swift-v2_ProductShortDescription.cshtml`, an
  override of the stock Swift 2.5.0 file. In a product list row it reads the field display group
  `tc_list` (`GetProductDisplayGroupFieldsByGroupSystemNames`) and shows up to three of its fields that
  carry a value on the product, in the group's order, as a definition list ("label: value"). The
  description stays in the row as `schema.org` metadata (`<meta itemprop="disambiguatingDescription">`).
  With no `tc_list` group, no member field on the product's category or no value, the row shows the
  description as stock does. Outside a list row (the product page, a related products card) the
  output is the stock markup.
- `Swift-v2_ProductListItemRepeater.cshtml` sets the context item `TcListRow` while it renders its rows
  and removes it after the last one; that is how the template knows it is in a list row.
- The cell states which way it went, for the Foundry measurement `PLP-SPECS-01`:
  `data-td-list-specs="shown"` with `data-td-list-specs-count`, `"empty"` (fields marked, no value on
  this product) or `"none"` (no field marked).
- `surface.contract-notes.json` `listFieldDisplayGroupBound`: surface-swift names `tc_list` and creates
  none; sample-data 6.9.0 ships it, a customer data layer from `specFields[].list`.

The layout of the row is theme-default 2.12.0's (block #41). Editions base-swift, cpq-demo and
swift-demo re-pinned.

## 1.22.0 (2026-12-08)

**MINOR. Four standard account functions: reorder, customer-managed users, usable favourites, fuller order
details** (owner ruling `distribution-first-batch-2026-12-08`). My invoices is not part of it.

- **Reorder.** `Orders_List.cshtml` (row menu) and `Orders_Details.cshtml` (button; a new override of the Swift
  2.5 file) post the platform's own `CustomerCenterCmd=OrderReorder`. It works from an empty cart. The three
  order paragraphs set `ShoppingCartLink`, so the customer lands on the cart. The button shows only on an
  order the platform lets this user reorder: their own, or one with their customer number.
- **Customer-managed users.** Account > Users uses `Users_ListManage.cshtml` (new): role, status, Invite user and
  Resend invitation. The new page Account > Users > Invite user runs the `UserCreate` app with
  `UserCreate_Invite.cshtml` and the mail `UserInviteColleague.cshtml`. The app takes the customer number
  and account from the signed-in user and accepts only the roles named in `UserSelectableGroups`
  (Customers 1325, Account Admin 1270). The list shows inactive users, because an invited user is inactive
  until the password is set. The `UserGroups` app was not used here: its commands take any group id the
  browser sends, so an account admin could reach another account.
- **Favourites** (Foundry #1870). Overrides of the Swift 2.5 `FavoriteLists.cshtml` (name and number under
  each picture) and `FavoriteDetail.cshtml` (a quantity box beside Add to cart; the heart moved onto the
  picture; the cards fit a 390 px screen).
- **Order details.** `Orders_Details.cshtml` shows the customer's reference, the tracking link, and a Documents
  card with every order field of the file type that has a value. An order without them shows nothing.
  A document is served from its `/Files` address, so a confidential one needs a protected folder.

Behaviour checks: `tools/flows/account-functions.json`.

## 1.21.0 (2026-12-03)

**MINOR. Pick-up points in checkout, the service desk invite, and neutral footer pages.**

**The pick-up point template** (Foundry #1704, owner ruling `sample-pickup-points-yes-2026-12-03`).
New overlay file `Templates/Designs/Swift-v2/eCom7/ShippingProvider/StockLocationServicePoint.cshtml`,
the list of pick-up points the base's Customer pickup method (`SHIP5`, `StockLocationShippingProvider`,
base 4.7.0) renders under the method in checkout. Swift 2.5 ships provider templates for GLS and
Shipmondo only; this one follows `GlsServicePoint.cshtml`, one radio per point named
`<FieldPrefix>ServicePointId`, the point's name and its address. The provider lists the
`STOCKLOCCAT1` locations that have a linked user with an address; a location without one is not
offered. Not in the stock Swift package, so the overlay forks no Swift file.

**The service desk's Invite user** (Foundry #1704). The `Users - User groups` app on
`Customer center/CSR/Accounts` had no invite template, so Invite user did nothing. It now sets
`CreateUserTemplate` `UserGroupUser_Invite.cshtml` (the overlay's corrected copy),
`EmailTemplate` `UserInviteEmailConfirmation.cshtml` (stock Swift), `UserGroups` `1325` (Customers,
so the invited user reaches the customer center), `LoginPageId` `Default.aspx?Id=65` (Sign in) and
`CreatePasswordPageId` `Default.aspx?Id=64` (Forgot password, where the invited user sets a
password). Whether the service-desk persona may add an account or invite (the permission refusal
in #1704) is not changed here.

**Neutral footer pages** (Foundry #1822, owner ruling `sample-identity-neutral-2026-12-03`). The
`About the shop` and `Help and info` footer pages no layer rewrites carried the sample store's or the
platform vendor's text: `Terms` held filler licence text, `Privacy policy` the vendor's own policy
(its domains, its CRM, its newsletter provider, a vendor phone number), `Employees` the placeholder
heading, and `Frequently asked` four accordions whose items were never carried, so the page showed
empty boxes. They now carry neutral text true for any B2B store and naming none: ten short terms
sections, a privacy policy about the account, orders, cookies, forms, processors and rights, an
`Our team` heading, and on the FAQ four `Swift-v2_Text` paragraphs (same paragraph GUIDs, item ids
101000 to 101003) with questions and answers on ordering, prices, delivery and pick-up, and returns.
These pages read real copy rather than the layer's `Placeholder` marker: a customer demo copies the
sample data and the generator does not reach them, so a marker would ship to the prospect. The
sample-data layer still overrides the `Employees` heading for the sample store, and the generator
writes that heading from the customer data file. Page settings and the `Employees` user list app are
unchanged.

Editions base-swift, cpq-demo and swift-demo re-pinned.

## 1.20.0 (2026-12-02)

**MINOR. The Swift system emails have a body again** (Foundry #1690). The five system email pages
under `System emails` shipped as `page.yml` with no rows, so every mail rendered from them was
empty. The checkout steps `Checkout user` and `Checkout anonymous` send their order confirmation
from `Order Confirmation Email` (`Mail1RedirectPage` `Default.aspx?Id=68`), so `swift-demo`,
`base-swift` and `cpq-demo` sent a blank order confirmation.

Each page now carries the rows of the stock Swift 2 page with the same `pageUniqueId`, read from
the stock Swift 2 content tree (`1ColumnEmail` rows, `Swift-v2_Email*` paragraphs):

| Page | Rows |
|---|---|
| `Checkout Emails/Order Confirmation Email` | 30, with the `Swift-v2_EmailOrderlines` order lines |
| `Form Emails/Form email - Contact Receipt - Website Owner` | 14 |
| `Form Emails/Form email - Contact Receipt - Visitor` | 14 |
| `User Management Emails/Existing Accounts - Welcome email - set new Password` | 17, the button links `Sign in/Forgot password` (source page 64) |
| `Stock notification Email/Back in stock` | 16, with the back in stock product list |

The stock text is kept, template tags included (`{{Ecom:Order.ID}}`, `{{UserManagement:User.Name}}`).
The stock company address, phone numbers and email address read in the layer's marker form
(`Placeholder - company address`, `Placeholder - support phone number`,
`Placeholder - support email address`). Row and paragraph item ids are in the 100800 to 100981
band; the stock row and paragraph GUIDs are kept. The `MobileBehaviour` value of the email rows is
left out: the 2.5.0 `Swift-v2_EmailRow` item type has no such field.

The page settings are unchanged (`Order Confirmation Email`, `Back in stock` and the welcome email
stay inactive as in stock: a mail renders from an inactive page). Content only: no item type,
template or file changes. `tools/ci/tests/SurfaceSwiftSystemEmails.Tests.ps1` keeps the five
bodies, their manifest registration and the checkout's mail page. Editions base-swift, cpq-demo and
swift-demo re-pinned.
## 1.19.8 (2026-12-02)

**PATCH. A user created in the guest checkout joins the Customers group** (Foundry #1704). The
Checkout anonymous paragraph (`eCom_CartV2`) has "Create user in checkout" on
(`DoCreateUserInCheckout` 1) but named no group for the new user, so the guest who ticked Create an
account got a login in no group: the customer center, which grants `Customers` 1325, refused it,
and with assortments on it held no assortment.

- `Shopping cart/Cart/Checkout anonymous`: `CreateNewUserGroupsHidden` `1325` (the cart app setting
  "Groups for new users"), the base-owned `Customers` group.
- `CreateNewUserGroupsHidden` leaves the `eCom_CartV2` list of `excludeXmlElementsByType` in
  `config/swift-content-2.4.json` and both manifests, so a later harvest keeps the value instead of
  dropping it. The content deserialize does not read that list, so delivery is unchanged by it.
- Measured on a standing host with the same setting written through the module settings: a guest
  order with Create an account placed the order, created the user, and the new user signed in and
  found the order under My orders. Not measured on a gate run.

Editions base-swift, cpq-demo and swift-demo re-pinned.

## 1.19.7 (2026-11-23)

**PATCH. The price gate holds in the analytics data layer too** (Foundry #1773). The area's
`AnonymousUsers` field gates prices, and every price position on the page honours it. Two stock
Swift 2.5.0 templates did not: a signed-out visitor's browser received every price on the page.

- `Paragraph/Swift-v2_ProductListItemRepeater.cshtml` (new override): the `view_item_list` push
  sent currency, price and discount for every product, and each row's stretched link carried the
  price in its `onclick` for the `select_item` push. With the gate on, the push leaves them out and
  the `onclick` passes empty strings.
- `eCom/ProductCatalog/ProductDetailRenderGrid.cshtml` (new override): the `view_item` push sent
  currency, value, price and discount. With the gate on it leaves them out.

Both use the gate expression of `Swift-v2_ProductPrice.cshtml` and are otherwise the stock files of
release `v2.5.0` (archive sha256 `05312fdb…7129`); where prices are public the output is identical
to stock. The related products list was fixed in 1.19.6.

Measured on a site built from a customer data file, signed out: list page 11 of 11 products priced
in the data layer and 11 of 11 in `onclick` before, 0 and 0 after; product page `view_item` 1 of 1
before, 0 after. Signed in, unchanged. Other stock templates that push a price (the cart steps,
favourites) are reached only with a cart or an account, which the gate already withholds.

`tools/ci/tests/SurfaceSwiftPriceGate.Tests.ps1` keeps both overrides registered and gated. Editions
base-swift, cpq-demo and swift-demo re-pinned.

## 1.19.6 (2026-11-23)

**PATCH. The product page's own settings, and the related products row as a link.** Steps 3 and 4 of
the list and product page plan (Foundry #1765); theme-default 2.10.0 carries the styling beside it.
What an editor can see as a setting is changed here as a setting, not overridden in the theme.

Four content settings:

- **The product's name is `FontSize: h3`** (`Product Components/Product Info (right side)`, the
  `Swift-v2_ProductHeader` paragraph; it was `h5`). The name was 19 to 20 px under section headings
  of 33 to 39 px. It is now the third step of the brand's type scale (27.6 px on the sample scale,
  31.25 px on a 1.25 scale); the theme sets the section headings at the fourth.
- **Related products: `PageSize: 6`** (was 10) on the product page's `Swift-v2_RelatedProductsList`.
- **No band inside the related list.** The service page the list is fetched from
  (`Service Pages/Related products list`) had a row with the default spacing, 96 px above and below
  the table inside the product page's own row. `topSpacing` and `bottomSpacing` are 0.
- **The empty row at the foot of the Shop page takes no room** (`Shop/grid-row-2`, `topSpacing` and
  `bottomSpacing` 0). It painted 232 px of nothing above the footer of every list and product page;
  it now paints 40.

`eCom/ProductCatalog/RelatedProductsList.cshtml` (already an override), five small edits:

- **The name is a link** to the product's page (`GetProductLink(GetPageIdByNavigationTag("Shop"))`,
  the idiom of `ExpressBuySearchResponse.cshtml`). Stock prints the name as text, so a related
  product could not be opened from the list.
- **Price and Qty are columns only for a visitor who may see a price or use the cart.** Heading and
  cell are emitted together. 1.19.x kept the two cells, empty, under their headings.
- **A product without an image keeps its cell.** Stock drops it and every later column of that row
  moves one to the left of its heading.
- **Class hooks** on the number and name cells, the number's heading and the price cell
  (`td-related__number`, `td-related__number-head`, `td-related__name`, `td-related__price`), so
  the theme styles a column by what it holds. The thumbnail is asked for at 80 px for a 40 px slot.
- **The data layer honours the price gate** (Foundry #1773). The `view_item_list` push sent
  `currency`, `price` and `discount` for every related product to every visitor. With the gate on
  they are left out. Measured signed out on a product page with ten related products: 10 of 10
  items carried a price above zero before, 0 of 10 after; signed in it is unchanged. The list page
  and the product's own `view_item` push are stock templates this layer does not override; #1773
  tracks them.

`tools/ci/tests/SurfaceSwiftRelatedProducts.Tests.ps1` keeps the link, the conditional columns, the
image cell and the gated push in place across a re-base. Editions base-swift, cpq-demo and swift-demo
re-pinned; INDEX.json, LAYERS.md and the feature-cpq README follow. Edition release versions are
unchanged. A host on 1.19.5 needs a surface-swift Replace and the `files/` overlay restaged.

## 1.19.5 (2026-11-15)

**PATCH. Two row fixes in the related-products list** (`eCom/ProductCatalog/RelatedProductsList.cshtml`,
which this layer already overrides for the anonymous price gate). Both were found on a customer demo
whose related rows showed broken thumbnails and a false "Out of stock"; that demo carries the same edits by hand, and redeploying 1.19.4 onto it would bring both
defects back. Stock Swift 2.5.0 and Swift `main` have both.

- **SVG thumbnails.** Every default image went through
  `/Admin/Public/GetImage.ashx?image=...&width=30&format=webp`, which answers HTTP 500 for an SVG. An
  `.svg` default image is now linked as the file itself with `width`/`height` 30 and `max-width:none`
  (without it the image collapses to a sliver in the phone-width scrolling table). Raster images keep
  the stock GetImage URL.
- **Never out of stock.** The Stock cell said "Out of stock" for a stock-type product at zero even when
  the product is marked never out of stock. The add-to-cart cell of the same row already honoured
  `NeverOutOfstock`; the Stock cell now does too.

The anonymous price gate and the rest of the file are unchanged. `tools/ci/tests/SurfaceSwiftRelatedProducts.Tests.ps1`
keeps the override registered and fails when the thumbnail URL sends an SVG through GetImage or when an
"Out of stock" condition on `StockLevel` does not read `NeverOutOfstock`, so a re-base on a later Swift
release cannot drop either fix silently. Checked live on the demo at desktop (1440) and phone (390)
width: no broken images, no 4xx/5xx image responses, thumbnails 30 px, no page-level horizontal scroll.

Editions base-swift, cpq-demo and swift-demo re-pinned; INDEX.json, LAYERS.md and the feature-cpq
README follow. Edition release versions are unchanged.

## 1.19.4 (2026-11-15)

**PATCH. The search and favourite templates survive a product without an image, and the header
type-ahead is checked on its own.**

### Three null-safe stock templates

A migrated catalogue can carry valid products without an image. Stock Swift 2.5.0 dereferences
`ProductViewModel.DefaultImage.Value` unguarded in three templates, so any result set holding one such
product throws a NullReferenceException: Quick add answered nothing for a term that matched one, the
header type-ahead suggested nothing, and the favourite heart failed. A customer demo carried the same
three-template patch by hand. The overrides are the Swift 2.5.0 stock files (release tag `v2.5.0`)
with only these edits:

- `eCom/ProductCatalog/ExpressBuySearchResponse.cshtml` line 94: `DefaultImage?.Value ?? string.Empty`,
  the form the same file already uses at line 218.
- `eCom/ProductCatalog/ProductSearchDropdownResponse.cshtml` lines 167 and 178:
  `PrimaryOrDefaultGroup?.Id ?? string.Empty` and `DefaultImage?.Value ?? string.Empty`.
- `eCom/ProductCatalog/Favorites.cshtml` lines 10, 11, 48 and 103: the image is read once into
  `defaultImage` (`DefaultImage?.Value ?? string.Empty`) and used in all four places; the Thumbnail
  field is still sent only when there is an image.

Identical output for a product with an image. Registered in `files[]` and `placeholders[]` (kind
`template`); `tools/ci/tests/SurfaceSwiftNullImage.Tests.ps1` keeps them registered and fails on any
unguarded `DefaultImage` or `PrimaryOrDefaultGroup` member access in them, so a re-base on a later
Swift release cannot drop the guards silently.

### The header type-ahead has its own check

The stock service pages carry their page-level paragraphs since 1.15.1 (Foundry #1315), but nothing
measured the type-ahead apart from the submitted search: the defect answered HTTP 200 with 0 bytes, so
every critical path stayed green. `swift-demo` now declares `typeahead` (edition schema): the Foundry
remote gate's critical-paths leg reads the results page the home header names
(`data-search-results-page`), asks it as `swift.Typeahead` does, and fails on an empty body, the
stock no-product-results row, a compile dump or a missing expected product. That request renders
`ProductSearchDropdownResponse.cshtml`, which is the body-content proof its `template` placeholder owes.
Measured on foundry.mydwsite4.com (swift-demo 5.5.0, DW 10.30.6), 2026-11-15: results page 48 lists 5
product suggestions for `variant`, including `Truvio Variant Master`; an unknown term fails.

Editions base-swift, cpq-demo and swift-demo re-pinned; INDEX.json, LAYERS.md and the feature-cpq
README follow. Edition release versions are unchanged.

## 1.19.3 (2026-11-14)

**PATCH. The desktop header carries a sign-in entry.** `ledger.provides` names `swift.sign-in`
("Sign in element in the Swift header"), but the layer shipped the `Swift-v2_SignIn` item type and
no paragraph of it, so the ledger check `swift.sign-in.sign-in-entry` (at least one live
`Swift-v2_SignIn` paragraph) failed on swift-demo (Foundry #1670, owner ruling "Add the paragraph").

- `Header _ Footer/Desktop Header`, grid row 3, column 3 (the empty column left of My account): one
  `Swift-v2_SignIn` paragraph (merge mode, new `paragraphUniqueId`), stock `Clean.cshtml` render
  path (template empty, as the stock Swift 2.5.0 placement in the Digital Assets Portal mobile
  header), Title "Sign in", Icon the item type's default `arrow-right-to-bracket.svg`, and
  `SignInPage` the `Sign in` page this layer ships (source page 60). The stock template renders a
  dropdown of that page's children (Sign in, Forgot password, Create user profile) for an
  anonymous visitor and nothing for a signed-in one. The row's `columns` names column 3.
- The stock Swift 2.5.0 `Swift 2` area has no `Swift-v2_SignIn` paragraph in either header (its
  anonymous route is the My account paragraph); stock places it only in the Digital Assets Portal
  mobile header. The mobile header is unchanged: its four-column action row is full and keeps one
  painted row (1.13.6, Foundry #1260); there the My account paragraph remains the anonymous
  visitor's route to the sign-in page.
- Standard Swift building blocks only: no template, item type or file is added.

## 1.19.2 (2026-11-13)

**PATCH. Ledger carriage only, no row or file change.** `layer.json` `ledger.provides` names the
storefront functions this layer already ships, which other declared functions require as
capabilities (`swift.express-buy` requires `swift.cart-checkout`; `swift.sign-in` requires
`users.frontend-sign-in`):

- `swift.shop-catalog`: the Shop page (`Swift-v2_Shop`, navigation tag `Shop`).
- `swift.cart-checkout`: the cart (`Swift-v2_Cart`) and checkout (`Swift-v2_Checkout`) pages and
  the mini cart paragraph (`Swift-v2_MiniCart`).
- `commerce.product-catalog-app`: the `eCom_ProductCatalog` app paragraphs.
- `content.website-ecommerce-context`: the area's default shop, language and currency.
- `users.frontend-sign-in`: the sign-in page with the Users - Authentication app
  (`UserAuthentication`). The persona that signs in is carried by `sample-data`.

## 1.19.0 (2026-10-20)

**MINOR. Rebased on Swift 2.5.0.** Every `files/` overlay on a stock path, every shipped item type
and the storefront repository follow the Swift 2.5.0 release (`Swift_v2.5.0_Files.zip`). Swift
2.5.0 needs DW 10.29 or newer on .NET 10.

### Overlays replaced with the 2.5.0 stock file

These files were byte-equal to the Swift 2.4.0 stock file and now carry the 2.5.0 stock file:
`FavoriteLists_Grid.cshtml` and `FavoriteLists_List.cshtml` (a "View" context-menu entry, 29142),
`QueryPublisher/Post/PostPagination.cshtml` (paragraph-only reload, and the .NET 10 compile fix
28675), `Users/UserAuthentication/Login/SelectableUsers.cshtml` (the separator bullet only with an
email, 29702) and `Users/UserCreate/Create/UserGroupUser_Invite.cshtml` (the user group's company
name saved on the invited user, 29638).

### Overlays merged with the 2.5.0 stock file

- `Paragraph/Swift-v2_Logo/Plain.cshtml` (Foundry #1185). Swift 2.5.0 adopts the area-name
  fallback for the title and drops the file path from the raster `alt` (29549), but writes
  `alt=""`. The override takes the 2.5.0 title expression (an empty or whitespace `LogoName` falls
  back too), keeps it null-safe on `Pageview?.Area?.Name`, and keeps `alt="@title"`, so a raster
  wordmark is announced by the site name.
- `eCom/ProductCatalog/RelatedProductsList.cshtml` (the anonymous price gate). The 2.5.0
  `item_variant` encoding (29386) merged cleanly; the `hidePrice` and `hideAddToCart` suppressions
  are unchanged, because 2.5.0 still reads no `AnonymousUsers` gate in this list.
- `eCom/ProductCatalog/VariantSelector.cshtml` (Foundry #1317). Swift 2.5.0 fixes the inverted
  never-out-of-stock branch itself (29539: a never-out-of-stock product can always be added, a
  discontinued product never). The override is now the 2.5.0 stock file, byte for byte, and
  inert.
- `eCom/CustomerExperienceCenter/Orders/List/Orders_List.cshtml` (Foundry #1263). The shipped
  copy was an older design-package layout, not the 2.4.0 release file, and the product-number fix
  it carried has been stock since 2.4.0. The override is now the 2.5.0 stock file, byte for byte,
  which adds the BOM parts below a BOM order line (28066).

### Item types

`ItemType_Swift-v2_Row.xml` and `ItemType_Swift-v2_RowFlex.xml` (the Column background height
setting, 24381), `ItemType_Swift-v2_ProductStaticVariants.xml` and
`ItemType_Swift-v2_VariantGroups.xml` (variant groups read from ENU, 29264) are the 2.5.0 stock
files. Each shipped copy was byte-equal to 2.4.0 stock. The customised copies and the `TC_*` item
types are unchanged.

### Repository

`Products.query` takes the two 2.5.0 changes of the stock `ProductsFrontend/Products.query`: the
language macro is `Dynamicweb.Ecommerce.Context:ParameterOrContextLanguageID` (29497), and a new
Or group matches a product with an empty `AssortmentIDs` or one whose `AssortmentIDs` match the
user's `Dynamicweb.UserManagement.Context:AssortmentIDs` (28751). `Products.index` sets
`SkipAssortments` False, as the 2.5.0 stock index does, so the Full build fills `AssortmentIDs`;
`LanguageID` and `AssortmentIDs` are fields of the `ProductIndexSchemaExtender` the index already
declares. No layer ships assortment rows, so every product keeps matching. Rebuild the index after
delivery.

### Switch account

The `Sign in/Sign in` page carries the navigation tag `SignIn`, which the 2.5.0 Switch account
button resolves.

`files/System/Truvio/swift.stamp.json` reads `v2.5.0`.

## 1.18.2

**PATCH. Two stock Swift 2.4 checkout and cart defects, fixed by overriding the render path by name.**

### Express Buy updates the header mini-cart count (Foundry #1499)

Stock `Swift-v2_ExpressBuyApp.cshtml` adds through `swift.PageUpdater` (`cartcmd=addmulti`) and swaps
only `#CartSummaryContainer`, so the header mini-cart badge (`.js-cart-qty`) kept its old count until
a reload; only `swift.Cart`, which the product add-to-cart forms use, writes it. The override reads
the `CartService` page id and, in the add form's `updated.swift.pageupdater` listener, fetches the
count from that page with `Swift-v2_MiniCart.cshtml` and writes it into every `.js-cart-qty`, the
request and target `swift.Cart` uses. Otherwise byte-identical to stock.

### The checkout lists a saved address with its own region (Foundry #1495)

Stock `eCom7/CartV2/Step/Helpers/AddressUser.cshtml` line 138 looked the region up with the outer
template's `GetString("UserManagement:User.UserAddress.State")` instead of the loop item's, so a
saved delivery address whose State differs from the account's read `Denver, United States, United
States` on the Information step. The one-line override reads `userAddress.GetString(...)`, and the
line reads `<city>, <region name>, <country>`.

## 1.18.1

**PATCH. Contract notes follow the Images group ruling.** `surface.contract-notes.json` names the
wizard's `Images` group (id 1) as what satisfies the PDP's `ImageAssets ["Images"]` binding, and
sample-data's `Manuals` (`100111`) for the documents binding; `100110` is retired
(`vnext-images-detail-group`). base-swift has Images on a blank database and still lacks Manuals.
No content change.

The eight links the Replace quarantined on a blank database (`Unresolvable page ID` 224, 232, 151,
225, 171: the area's privacy and cookie policy links, the Home preset button, the checkout logo and
terms links) needed no layer change: the pages they name ship in this layer's Merge tree, and the
Serializer defers such a link and rewrites it at the end of the Merge run when both trees are on
the host before the first Deserialize. The Foundry's remote delivery route now stages them that way
(Foundry `feat/remote-route-two-areas`).

## 1.18.0

**MINOR. The checkout validation the cart binds ships with the surface (Foundry #1352).**

The Cart, Checkout user and Checkout anonymous paragraphs bind `ValidationGroups` `VALIDATIONGROUP1`
and `SelectedValidations` `VALIDATION1,VALIDATION2,VALIDATION4`. The stock DW10 setup wizard creates
the validation tables empty, so on a blank DW10 database the cart named a validation group that did
not exist. The surface now ships them as whole-table Replace sets: `EcomValidationGroups` (Billing,
Delivery), `EcomValidationGroupsTranslation` (ENU), `EcomValidations` (customer address, city, zip;
delivery name, address, city, zip) and `EcomValidationRules` (RequiredRule each), on Swift's ids.

## 1.17.0

### ProductMedia renders an empty slot for a product with no image (Foundry #1407)

A product with no image asset and no default image crashed `Swift-v2_ProductMedia.cshtml` with a
NullReferenceException, and the PDP answered HTTP 200 with the Razor source dump in place of its
content. Three stock paths put a null into the asset list: `ImagePatternImages` on an empty list
appends `product.DefaultImage`, which is null; the `Count(predicate)` then reads `asset.Value` on
it; and the `DefaultImageFallback` branch builds `{ product.DefaultImage }` whether or not there is
one. The override (already carrying the one-token `.svg` edit) now drops every asset that is null or
has no path, and takes the default-image branches only when the default image has a path. A
product with neither renders no media block. A product with images gets byte-identical output.

### The PDP and the Delivery page ship marker copy, not Distribution copy (Foundry #1408)

The Features and Frequently asked questions paragraphs under every product (`Shop/Product
Details`, grid rows 10 and 11) carried prose about this Distribution's price, stock and variant
model, and the Delivery page's email and phone cards carried `noreply@noreply.com` and a stock
Danish phone number. Both reached every consumer's product pages unless a build rewrote them. They
now read in the layer's marker form (`Placeholder - product feature 1`, `Placeholder - question 1`,
`Placeholder - support email address`, `Placeholder - support phone number`), so the design gate
flags a composition that never replaced them. The sample-data layer (6.3.0) carries the Truvio
Commerce copy for these paths, so `swift-demo` reads as before. The Delivery cards are `merge`
documents: a host that already holds the old values keeps them until a `replace` document (the
sample-data copy) or a build writes them.

### Account admins see the account on the dashboard (Foundry #1395)

The Swift 2.4 dashboard widgets call `/dwapi/ecommerce/orders/search` with the user token and no
`RetrieveMode`, so the API answers `useUserId` and every widget reads the signed-in user's own
orders. The eight order widgets this layer ships (Number Orders, Spent this month, Open quotes and
Active carts; Chart Monthly spending; List Recent orders, Quotes and Pending quotes) now prefix
`RetrieveMode=useCustomerNumber&` when the user is in `Account Admin` (1270, a base-owned group) and
carries a customer number, so the admin reads every order on the account. Every other user keeps
the stock self scope. The three buyer widget rows on `Customer center/Overview` are granted to 1270
as well (level all), since the admin persona is not a member of `Customers` 1325 and saw no widget
row before. Favorites stays personal.

### `repositoryName` names the repository this layer ships (Foundry #1409)

`layer.json` declares `repositoryName: TruvioCommerce`, the repository this layer ships and its
Shop PLP binds. The field is descriptive; `base.contract.json` `repositories` (base 4.0.1) lists
every paragraph that binds `TruvioCommerce` or the host-supplied `ProductsFrontend`.

## 1.16.1

### The manifests name the paragraphs that are on disk (Distribution #89)

Two paragraph moves reached the tree without reaching the manifests, and CI now compares Content
`files[]` with disk:

| Manifest | Named, not on disk | On disk, not named | Moved by |
|---|---|---|---|
| `replace-manifest.json`, `content/area-3` | `Shop/Product List/grid-row-3/paragraph-c1-8.yml`, `.../paragraph-c2-7.yml` | `Shop/Product List/grid-row-3/paragraph-c1-7.yml` | 1.13.7 (#65): grid-row-3 became `1Column`, the `Swift-v2_ProductListNavigation` paragraph was removed and the component selector moved to column 1 |
| `merge-manifest.json`, `content/area-3/Header / Footer` | `Header _ Footer/Mobile Header/grid-row-3/paragraph-c3-6.yml` | `Header _ Footer/Mobile Header/grid-row-2/paragraph-c3-6.yml` | 1.13.6 (#62): the mini cart moved into row 2, column 3 |

The disk side is right: it is the tree both PRs meant to ship, and the foundry host holds the
component selector (`0e48b1f9`) in row 3 column 1 and the mini cart (`66d59906`) in row 2 column 3.
The manifests now name those files. No document changes. The Serializer uses a Content entry's
`files[]` to choose pages, and a kept page brings every grid row and paragraph under its folder, so
this release deserializes exactly what 1.16.0 did. It is a patch because the layer tree changed.

## 1.16.0

### The customer-center Overview is the Swift 2.4 dashboard (owner ruling Q1, 2026-09-24)

`Customer center/Overview` shipped eleven `Swift-v2_Feature` IconBoxTop tiles in five rows. It now
ships the Swift 2.4 dashboard widgets per role, the shape the marine demo built by hand, using the
four `Swift-v2_Dashboard_*` item types and templates this layer has shipped since 1.5.0 and no page
placed until now:

| Row | Layout | Granted to | Widgets |
|---|---|---|---|
| 1, 2 | 1Column | page permissions | HelloUser, welcome text (unchanged) |
| 3 | 3Columns | Customers 1325 | Number Orders, Number Spent this month, Number Open quotes |
| 4 | 2Columns | Customers 1325 | Chart Monthly spending, List Pending quotes |
| 5 | 2Columns | Customers 1325 | List Recent orders, List Favorites |
| 6 | 2Columns | CSR 1292 | Feature tiles Accounts, Orders (the 1.15.x CSR tile row, unchanged) |
| 7 | 3Columns | Customers 1325 | Feature tiles My addresses, My profile, My returns |

Row 7 keeps ONE row of tiles as an example of the tile form, the three destinations no buyer widget
covers. The kept tiles keep their paragraph ids; the row reuses the old row 4 identity. Each widget
row and paragraph carries the permission block the tiles used (grant the role, deny the other
role and Anonymous). Templates: `Orders.cshtml`, `MonthlySpent.cshtml`, `Quotes.cshtml`,
`MonthlySpending.cshtml`, `QuotesPending.cshtml`, `Favorites.cshtml`. Fields: `Title` and
`BaseLink`.

`BaseLink` is a plain `Default.aspx?ID=<page>` string on the layer's own page ids (My orders 19,
My quotes 22, My favorites 18), the form the serializer's page-id remap resolves.
A `LinkEditor` value in the `ButtonEditor` JSON envelope makes `TryGetLink` return page id 0 and
every widget throws `Get page requires a page ID greater than zero` (Foundry #205, marine P57).
The CSR keeps its two tiles (owner ruling 2026-09-24): the stock Swift 2.4 widgets read only the
signed-in user's own orders (Foundry #685) and a CSR places none, so CSR widgets rendered empty
cards on the proving host. The CSR works on behalf of a buyer through impersonation, where the
buyer's widgets show.

New paragraphs sit at `sourceParagraphId` 90031-90040 and item-instance ids 100709-100722, the
reserved bands this layer mints in. `replace-manifest.json` drops the 11 old buyer-tile files and
registers the new ones (an unregistered Overview file is never staged, see 1.10.0);
`templates.manifest.yml` gains the three dashboard item types. A content Replace does not delete a
paragraph missing from the tree, so a host delivered from 1.15.x keeps its old tile rows until
they are removed by hand; a clean-room host gets the new page only.

The widgets read the signed-in user's own orders, quotes and favourite lists; sample-data 6.0.0
ships that data for the buyer persona.

### USD and US on the Swift 2 area (base 4.0.0)

`AreaEcomCurrencyId` moves `EUR` -> `USD` in both area documents, following the base 4.0.0 default,
and sample-data 6.0.0 moves every price to USD in the same change: the binding and the price rows
must agree or every contract, customer-group and tier price falls through to the list price
(Foundry #1232). The merge document's `AreaEcomCountryCode` moves from two spaces, which the merge
pass wrote as a blank binding, to `US`; the replace pass still excludes the column.

### The My returns probe moves here from feature-rma

`asserts.behaviorProbes` gains the `authenticated-body-contains` probe on
`/en-us/customer-center/my-returns` ("Add new request") with `requiresFixtures` `TCO-0001`, and
`asserts.criticalPaths` gains the page, both from the retired `feature-rma` layer (owner ruling
Q6). The page and its tile always lived here; the return request itself is a sample-data row now.
With `requiresFixtures`, `base-swift` records the probe as a loud SKIP instead of a failure.

## 1.15.1

### The six Service Pages answered empty: the header type-ahead had nothing to call (Foundry #629, #1315, #579)

Stock Swift places the paragraphs of its service pages directly on the page (`ParagraphGridRowId`
0, container `dwcontent`, rendered through `Model.Placeholder("dwcontent")`), not in a grid row.
Serializer releases before 1.0.3-beta dropped every such paragraph on serialize and had no slot
to deserialize one (Serializer #24, fixed in #26), so this layer shipped the service pages as bare
`page.yml` records. On every delivered site the header search field posted to the `Search`
nav-tag page and got HTTP 200 with 0 bytes back, so the type-ahead dropdown never opened; the
content-search, favorites and variant-selector services answered the same way.

The four stock pages that carry gridless paragraphs are captured from the live stock Swift 2
tree (dw10-demo area 3), five paragraphs in all, as page-level `paragraph-p<sort>.yml` files
beside `page.yml`, the shape Serializer 1.0.6-beta writes and reads:

| Page (stock id) | Paragraph (stock id) | Module | Container |
|---|---|---|---|
| Product and content search results (218), nav tag `Search` | Product search results (1117) | `eCom_ProductCatalog`, `ProductSearchDropdownResponse.cshtml`, 5 per page, spell-check `freetext` on `eq` | `dwcontent` |
| | Content search results (8949) | `QueryPublisher`, `QueryPublisher/ContentDropdownResponse.cshtml` | `dwcontent` |
| Content search results (1690) | Content search results (8955) | `QueryPublisher`, `QueryPublisher/ContentDropdownResponse.cshtml` | `dwcontent` |
| Favorites list service (1287), nav tag `FavoriteServicePage` | Favorites list (6271) | `eCom_ProductCatalog`, product template `Favorites.cshtml` | empty (stock) |
| Variant Selector Service (1685) | VariantSelectorService (8940) | `eCom_ProductCatalog`, product template `VariantSelector.cshtml` (this layer's corrected override) | empty (stock) |

CartService and CartSummary carry no paragraph in stock Swift either and stay as they are.

Identity: each paragraph keeps its stock `paragraphUniqueId` (the same GUID on every stock Swift
2.4 install, as the six page GUIDs already are); `sourceParagraphId` 90026-90030 in the reserved
90000+ band and item-instance ids 100704-100708, the layer convention for paragraphs this layer
authors. Module settings are stock with ONE deliberate change: the three `eCom_ProductCatalog`
paragraphs bind `IndexQuery` to `/Files/System/Repositories/TruvioCommerce/Products.query`, the
repository this layer ships and the Shop page already reads, instead of the host-supplied
`ProductsFrontend` query (1.6.0), so the type-ahead lists exactly what the Shop lists and the
favorites / variant services resolve against the same index. The query declares every parameter
the three templates send (`eq`, `q`, `MainProductID`, `IsVariant`, `ProductvariantId`). The two
`QueryPublisher` paragraphs keep the stock `Content/Content search.query`, host-supplied as it is
in stock Swift. No module setting holds a page id, so nothing depends on link resolution.

The files are registered in `replace-manifest.json` and the four pages are added to the
`Swift-v2_App` references in `templates.manifest.yml`. Needs Serializer 1.0.6-beta, which is
already the base-contract floor: an engine before 1.0.3-beta ignores the page-level files and
delivers the pages empty, exactly as before.

## 1.15.0

### The variant-selector modal refused to sell a never-out-of-stock product (Foundry #1317)

The PLP "Select" button, with add-to-cart set to `WhenVariantsExist=modal`, opened the variant
modal with every option selectable and its Add to cart button disabled for every combination.
Stock `eCom/ProductCatalog/VariantSelector.cshtml` sets `disableAddToCart = "disabled"` INSIDE
`if (Model.NeverOutOfstock)` and puts the stock-level test in the `else`. The condition is
inverted: a never-out-of-stock product is precisely the one that must always be buyable. Demo
catalogues commonly load stock rows as never-out-of-stock, so the modal is dead on them - and
the PDP add-to-cart (`Paragraph/Swift-v2_ProductAddToCart.cshtml`) has no such branch, which is
why only the modal was affected and why the symptom reads as a broken variant picker.

Measured on supherb (every product `ProductNeverOutOfstock=1`, stock 1000): POST to the variant
service page returned add-to-cart disabled `true`; with `ProductNeverOutOfstock = 0` and stock
unchanged it returned `false` and the cart badge moved.

This layer already overrides stock Swift-v2 templates through its `files/` overlay, so the
corrected template ships here. The never-out-of-stock branch now leaves `disableAddToCart`
untouched and `maxQty` null (no ceiling); the stock-level check stays in the `else` branch,
untouched. The rest of the file is byte-identical to stock Swift 2.4, so the comment block in
the empty branch is the whole diff. The upstream report to Dynamicweb Swift stays an owner call.

### A raster logo announced its own file path (Foundry #1185)

`Paragraph/Swift-v2_Logo/Plain.cshtml` sets `alt="@image.Path"` in the raster branch, so a PNG
wordmark renders `<img alt="/Files/Images/.../logo.png">` - read out by screen readers, flagged
by any alt sweep, and unavoidable for a brand that needs a raster logo, because `GetImage.ashx`
decodes with ImageSharp and ImageSharp has no SVG decoder. The SVG branch inlines the file and
already uses the title.

The overridden template uses `alt="@title"`, the same value the SVG branch and the stretched
link use. The fallback moves with it: stock hard-codes `string title = "Swift"`, the design
package's own name; it is now `Pageview?.Area?.Name`, matching the idiom stock Swift already
uses in `eCom7/CartV2/Step/Helpers/Logo.cshtml`. A logo paragraph carrying a `LogoName` is
unaffected either way. The issue is labelled `target:upstream` as well; only the layer override
lands here.

### `ImageAspectRatio` ships empty, not "0" (Foundry #1148, Serializer #15)

Both `Swift-v2_ProductMediaTable` paragraphs shipped `ImageAspectRatio: "0"` to mean "no ratio".
A deserialize rewrote that literal into a page id - measured 8453, a real page on the host -
because the engine's id remap was treating a numeric-looking value in a non-reference field as
an id; the sibling `ProductMedia` paragraph carrying `75%` was untouched, which is the tell. The
template applies the value as `ratio != "0" ? ratio : ""`, so the remapped value would emit
`style="--bs-aspect-ratio: 8453"`, masked today only because the component renders nothing at
all.

The engine half is `Truvio.Commerce.Serializer` #15 (restrict the raw-numeric short-circuit to
reference-typed fields) and is being fixed in parallel. This is the layer half the issue asks
for on its own terms: an empty string means the same thing to the template and gives a numeric
heuristic nothing to bite on, so the two fixes are independent rather than sequenced.

### The Account subtree is gated, not deny-listed (Foundry #630, the #486 shape)

`Customer center/Account/page.yml` granted `Account Admin -> all` and denied CSR, Customers and
Anonymous, with no `AuthenticatedFrontend` entry, while the `Customer center` parent grants
`AuthenticatedFrontend -> read`. Permission resolution takes the HIGHEST level across
identities, so a signed-in user in none of the denied groups matched no rule on Account,
inherited the blanket parent read and reached the subtree. This is the same defect #486 fixed on
the CSR page, and PR #33 fixed it with an explicit deny+grant PAIR; Account was outside that
scope.

The same pair now ships: an explicit `AuthenticatedFrontend -> none` beside the
`Account Admin -> all` grant on the Account page, and the full explicit block on its six child
pages (Addresses, Carts, Favorites, Orders, Quotes, Users), which shipped with no permission
block at all - exactly the treatment the four CSR children were given.

**Owner ruling, 2026-09-22.** Account and its six children stay as above: `Account Admin` (group
`1270`) reaches them, nobody else does. The same gap sat one level over, on the `Customer center`
page that holds the buyer's My pages (source id 14): it granted `Customers -> all` and wrote
`none` for CSR and Account Admin, but carried no `AuthenticatedFrontend` row, so the CSR persona
(`100102`) and the account admin (`100103`) inherited the root's `AuthenticatedFrontend -> read`
and reached My orders (source id 19) and every other My page. Page 14 now carries the explicit
`AuthenticatedFrontend -> none` beside its `Customers -> all` grant, the deny+grant pair the
Account page uses. Its ten children (Change password, My addresses, My carts, My favorites, My
orders, My profile and Edit profile, My quotes, My returns, My wallet) ship no permission block
and inherit it, so none of them needs a row of its own. Effective access: the buyer (`100101`,
`Customers`) has all on page 14 and its children and none on Account; CSR and the account admin
have none on page 14 and its children; the account admin keeps all on Account and its children.
The `Overview` page, which grants all three groups, is unchanged.

### The two product asset categories are named as a consumer prerequisite (Foundry #1196)

Three PDP paragraphs bind asset categories `Images` and `Manuals` by system name through their
`ImageAssets` field, and no layer in a base-swift composition ships them, so on a content-free
build the gallery and both document tables render empty behind an HTTP 200 and a tool-first
build has to discover the dependency by reading paragraph settings.

They are now declared in `surface.contract-notes.json` as `assetCategoriesBound`: the table, the
required rows and their field values, the three paragraphs that bind them, the editions that
already satisfy the prerequisite (anything with `sampleData` true), the Management API verb
(`AssetCategorySave` - Dynamicweb.MCP publishes no write tool, which is the other half of the
issue), and why no layer here carries the rows. That last part is deliberate and recorded:
`EcomDetailsGroup` is NOT a heap, so Serializer #21 does not apply and the table would carry
rows safely - but sample-data already ships these two exact rows and the merge gate's
cross-layer collision guard fails two active layers shipping one row path; moving them here
instead would orphan 374 sample-data `EcomDetails` rows on headless-demo, which composes
sample-data without this surface; and base is FRAMEWORK-ONLY by contract. `assetCategoriesBound`
is therefore the honest carrier, and it is machine-readable.

### My orders printed the product id where the product number belongs (Foundry #1263)

Expanding an order on My orders showed `TCPROD0002` in the line's muted sub-heading, the
internal product id, where the customer expects the SKU. The stored order line is correct:
Admin API `GetOrderLineById` for `TCO-0001-1` returns `ProductNumber` `FF-VAR-0002`. Stock
`eCom/CustomerExperienceCenter/Orders/List/Orders_List.cshtml` renders `@(orderline.ProductId)`
at line 279, while its sibling `Orders/Detail/Orders_Details.cshtml` renders
`@orderline.ProductNumber`, so the list and the detail of one order disagree.

The overridden template renders `@(orderline.ProductNumber)` on that line. That token is the
whole diff: the rest of the file is byte-identical to stock Swift 2.4, taken from the same
design package capture (`foundry.mydwsite4.com`) as `VariantSelector.cshtml` above. Every
paragraph that names `Orders_List.cshtml` as its `OrderListTemplate` picks it up: My orders,
My returns, and the Account and CSR order lists. An order line with an empty `ProductNumber`
now renders an empty sub-heading instead of the id. Reporting it upstream to Dynamicweb Swift
stays an owner call.


## 1.14.0

### The product index emits the data-model keys, and the facet follows the band rename

**MINOR. Two settings, no template and no content document. The index is what a Dynamic
Workspace reads, and sample-data 5.0.0 ships one.**

**1. `SkipDataModels` is `False`.** The storefront reads none of the `DATAMODEL_*` index
fields, so on its own this setting buys the shop nothing. It buys the BACKEND everything: a
Dynamic Workspace level sourced on a data-model key enumerates the index field
`DATAMODEL_<Shop Name with spaces as underscores>` — `DATAMODEL_Truvio_PIM` for the
`TCSHOP-PIM` DataStructure shop sample-data 5.0.0 adds — and the `Full` build emits that
field only with this flag `False`. With it `True` the workspace opens, the level renders and
every node is empty, with no error in the log, no warning in the build report and a correct
document count. The Foundry gate escalates this flag from advisory WARN to blocking FAIL on
an edition that declares `pimWorkspaces`, which is why it is a settings change and not a
note.

**2. The `MaterialClass_Facet` source follows the catalogue band rename.** The facet is
`ProductCategory|tc_product_structure|tcMaterialClass`; it was
`ProductCategory|tc_data_models|tcMaterialClass`. The category id, not only its display
name, changed in sample-data 5.0.0 (the band is `Product Structure`, because `Data Models`
is the name of a platform construct and that construct now ships beside it). **A `Source`
that names no indexed field builds without an error and indexes nothing**, so a facet left
on the old id would have rendered empty on every PLP — the same silent class as the flag
above. `surface.contract-notes.json` `scopeNote` names the four categories and follows.

Measured shape this depends on, from a DW 10.28 PIM host: the index field name is derived
from the shop NAME, not its id, so renaming `Truvio PIM` moves the field and orphans
`DynamicStructureLevels` 100171 with it.


## 1.13.9

Patch: the 1.13.8 bindings actually reach the host — the exclusion also had to
leave `replace/replace-manifest.json` (Foundry #1281).

1.13.8 dropped `AreaEcomShopId` and `AreaEcomLanguageId` from
`config/swift-content-2.4.json`, which is the **serialize-side** source. The
**deserialize** reads `layers/<layer>/replace/replace-manifest.json`, and that
file still excluded both columns, so delivery run `20260917-153803` landed
sample-data's sixteen `EcomShopGroupRelation` rows and left area 3 unbound —
querystring URLs again.

Both columns now leave the manifest's `excludeAreaColumns` too. The manifest's
single `/` entry is the only entry that writes the Area document: every
`merge-manifest.json` entry is scoped to a sub-path (`/Home`, `/About`, …), so
the merge tree's `area.yml` is never applied and the merge document is
documentation, not a write.


## 1.13.8

Patch: area 3 carries its ecommerce shop and language binding, so the DW10
ecommerce URL provider has something to index (Foundry #1281).

`AreaEcomShopId` = `SHOP1` and `AreaEcomLanguageId` = `ENU` are now SHIPPED in
both mode trees, and both columns leave the `Site framework` predicate's
`excludeAreaColumns`.

The Swift Shop page already carried
`Dynamicweb.Ecommerce.Frontend.UrlHandling.ShopUrlDataProvider` with
`IncludeFrom=ContextShop` and `IncludeLanguage=ContextLanguage` — byte-identical
parameter XML to two working reference sites on the same box. With area 3
unbound on BOTH axes the provider resolved neither context, the URL index stayed
empty, and every group and product link fell back to
`/en-us/shop?GroupID=…&ProductID=…`.

Measured on `foundry.mydwsite4.com` (DW 10.28.10, Swift 2.4), one variable per
app-pool recycle: shop bound + language empty renders querystring; language
bound + shop empty renders querystring; BOTH bound renders

```
/en-us/shop/data-models/bundles-bom                          (group)
/en-us/shop/data-models/bundles-bom/truvio-bundle-kit-41     (product)
<link rel="canonical" href="https://foundry.mydwsite4.com/en-us/shop/data-models/bundles-bom/truvio-bundle-kit-41">
```

The old querystring address still answers 200 and carries the path canonical.

Not the cause, each disproved on the host and reverted:
`IncludeProductIdInUrlNames`, `HighVolumeProductUrls`,
`UniqueForEachMasterWebsite`, the website-scoped `Providers<hex>` siblings, and
`UrlInlcudeAreaType` (it moves the area segment only). The DW9-era
`/Globalsettings/System/Url/Providers` leaf that base 3.5.2 ships is INERT on
DW10 — the documentation states the old ecommerce URL providers no longer exist
and that friendly ecommerce URLs come from the page's SEO-tab URL provider.

Binding the shop obliges every browsable group to carry an
`EcomShopGroupRelation` row (Foundry #1237): sample-data 4.1.3 ships the twelve
that were missing. The relation rows do not change the URL shape — they keep the
subgroup PDP from dying in `IsGroupInCorrectShop`.


## 1.13.7

Patch: the PLP list card stops misaligning, and the anchor strip keeps the query
(Foundry #1279, #1280).

THE LIST CARD IMAGE. `Product Components/Product List Card/grid-row-1/paragraph-c1-1.yml`
authored `Width` 120 while theme-default pins that column to 72px (56px between 992 and
1440). A figure wider than its own column does not shrink it, it paints over the next one,
so the SKU cell read under the right edge of every image. The authored width is now 72,
the width the pin actually gives it; theme-default 2.3.6 makes the figure fill its column
so the 56px band is covered too.

THE PHANTOM COLUMNS ARE NOT FIXED IN CONTENT, and this is stated rather than implied. The
card row is `12ColumnsFlex` with seven paragraphs, so Swift emits five empty
`data-dw-itemtype=""` columns that each take a share of the wrapping line. The obvious fix
is a seven-column flex definition and Swift 2.4 does not ship one: `Grid/Page/RowDefinitions`
carries 1Column, 1ColumnFlex, 2/3/4/6 Columns and their Flex variants, 2Columns_3-9, _4-8,
_8-4, _9-3, 10ColumnsFlex and 12ColumnsFlex, and nothing between 6 and 10. Dropping to
6ColumnsFlex would drop a paragraph. The row therefore KEEPS `12ColumnsFlex` and
theme-default 2.3.6 removes the empty columns in CSS, which is the only surface that can
see them.

THE GROUP-NAVIGATION SIDEBAR. `Shop/Product List/grid-row-3` was `2Columns_3-9` with
`Swift-v2_ProductListNavigation` in column 1. For a group with no subgroups that paragraph
renders four empty `ul.navbar-nav` inside a bordered block - a bare horizontal rule taking
a quarter of the page. The paragraph is removed and the row becomes `1Column` with the
`Swift-v2_ProductListComponentSelector` on column 1, so the list gets the full width
instead of a blank gutter. The row keeps `Swift-v2_Row`: `1Column` and `2Columns_3-9`
declare the same item type, so the definition change is a definition change only and the
row's Item is untouched.

THE FACET SIDEBAR IS OWED, not shipped. LRN #18's recipe puts facets in column 1 beside the
repeater, and here the facets paragraph lives on the `Product Components/Product List`
COMPONENT page (the ComponentSelector renders it), not on `Shop/Product List`. A paragraph
cannot be moved between pages by this tree: `ContentDeserializer` builds its paragraph cache
per page (`GetParagraphsByPageId`), so the same `paragraphUniqueId` under a new page misses
the cache, INSERTs, and leaves the original in place on every standing host - one facet
panel authored, two rendered. Expressing the sidebar inside the component page instead
would have to change a row from `Swift-v2_RowFlex` to `Swift-v2_Row`, and the update path
writes the new item type's fields against the OLD type's ItemId. Both need a live serialize
to prove; neither is shipped here.

THE ANCHOR STRIP. `files/Templates/Designs/Swift-v2/Paragraph/TC_AnchorNav.cshtml` built its
base href from `Request.Url.AbsolutePath`. This host serves a PDP as
`?GroupID=..&ProductID=..`, so every anchor pointed at the product LIST - the same shape as
the group-href defect (Foundry #1248), a different element. The base is now
`AbsolutePath + Query`. theme-default 2.3.6 fixes the client-side twin, which is the leg that
actually fills the strip on a PDP.

A PARAGRAPH REMOVED FROM THE TREE SURVIVES ON A STANDING HOST. A merge deserialize is a keyed
upsert with no delete branch, so the ProductListNavigation paragraph stays on any host already
carrying an earlier surface-swift and has to be deleted by hand there; a consumer deserializing
fresh never gets it. The GRID ROW is retained (recoloured to `1Column`, not deleted) for the
same reason 1.13.6 retained `grid-row-3` of the mobile header.

No item type, template, file or price change beyond the anchor-nav template.


## 1.13.6

Patch: the MOBILE header paints its action items on ONE row (Foundry #1260). The Mobile Header page
shipped the MiniCart in a grid row of its own (`grid-row-3`, a `3ColumnsFlex` whose columns 1 and 2
were empty), stacked under the `4ColumnsFlex` row carrying the off-canvas trigger, the logo and My
account. Two stacked grid rows are two painted rows by construction, so at 390 anonymous the header
measured 149.02px with `row@1493 [Navigation open button, My account]` and `row@1561 [Cart 0]`.

This was read as a logo-width defect when it was filed from the arm B rebrand (a 640x96 wordmark at
`LogoWidth` 140), and it is not: the wrap reproduces at the shipped `LogoWidth` 140 with the Truvio
wordmark, and it reproduces with no logo at all, because nothing about the cart's row depends on how
wide the logo is. theme-default 2.3.3 already clamps the mobile logo figure to 150px below md
(`default_custom.css:806`), which is why the logo is not the offender here.

The MiniCart paragraph now lives in column 3 of `grid-row-2`, the column the row already declared in
`flexibleColumns` (`1,1,0,1`) and left empty, so the mobile header reads
`[off-canvas] [logo] [cart] [account]` on one row. This is the shape `surface-dap-portal` already
ships for its own Mobile Header (one `3ColumnsFlex` row) and the shape the corpus mobile pass asks
for (`dw-demo-swift/references/mobile-pass.md`, method step 4). No affordance is removed or hidden:
every control the header carried it still carries, at the same addresses.

Column 3 is added to `grid-row-2`'s `columns` list as well as to the paragraph's `columnId`. Both are
load-bearing: the reader distributes paragraph documents to columns by the document's `columnId` and
falls back to the FIRST column when that id is absent from `grid-row.yml`
(`FileSystemStore.ReconstructColumns`), so the move without the column declaration would have parked
the cart beside the burger instead of failing.

`grid-row-3` is RETAINED and collapsed to `topSpacing` 0 / `bottomSpacing` 0 rather than deleted. A
merge deserialize is a keyed upsert with no delete branch, so a row removed from the tree survives on
every host already carrying an earlier surface-swift; retaining it at zero spacing is what lets the
redelivery collapse the emptied band on a standing host instead of leaving a dead ~68px strip. A
consumer deserializing fresh gets the same collapsed no-op row. The paragraph itself relocates
cleanly on both paths: it is keyed by `paragraphUniqueId`, and the update path assigns `GridRowId`
and `GridRowColumn` from the tree position (`ContentDeserializer.cs:1492`), so no duplicate is
created and no cart is orphaned.

No item type, template, file or price change. sample-data's `replace` override of the mobile header
logo paragraph is untouched and still wins its path.

## 1.13.5

Patch: the PDP gallery THUMBNAIL strip reads the asset's display name for its `alt` instead of the
asset's key (Foundry #1246). `Swift-v2_ProductMedia.cshtml` built the thumbnail `alt` from
`asset.Name`, which is the `EcomDetails` row key, so a serialized id such as `TC-DETAIL-TCPROD0001`
was read out to a screen reader. sample-data 4.1.2 ships `DetailsName` on all 253 Images rows and
that value surfaces on the asset as `DisplayName` (measured on the Delivery API: the asset carries
`name` `TC-DETAIL-TCPROD0001` beside `displayName` `Truvio Variant Master 01`), so the data half of
#1246 landed but never reached the rendered page. The thumbnail now prefers `DisplayName` and falls
back to `Name` when a consumer ships an asset without one; the keyword suffix and every other
surface are untouched. The large gallery images already used the product name. Measured red first:
run 20260914-171139 on the standing host failed ALT-01 at all three viewports on exactly these
three thumbnails.

## 1.13.4

Patch: the three footer-navigation pages `Frequently asked`, `Cookie notice` and `Privacy policy`
ship their `Swift-v2_PageProperties` `Icon` empty instead of `/Files/Icons/1_none.svg`
(Foundry #1249). The stock value is the Swift icon picker's placeholder sentinel, not a "no icon"
instruction: the footer navigation template inlines whatever SVG the field names, and that file
draws the words NO ICON, so the served home rendered a visible glyph beside each of the three
links in the Help and info and About columns. Measured on arm B: clearing the three items left
0 glyphs on the served home. The remaining page-properties rows in this layer that carry the
sentinel (Home, About, the header and footer pages, the newsletter pages, Thank you, Secondary
Navigation, Languages/Preferences) reach no rendered navigation on the measured pages and are
left as shipped; a page that later joins a navigation with icons clears its own. No item type,
template or file changes.

## 1.13.3

Patch: the Swift area now SHIPS its ecommerce CURRENCY. `AreaEcomCurrencyId` is written as `EUR`
into both area documents (`replace/_content/Swift 2/area.yml`, `merge/_content/Swift 2/area.yml`)
and removed from the `Site framework` predicate's `excludeAreaColumns` in
`config/swift-content-2.4.json` and `replace/replace-manifest.json`.
`surface.contract-notes.json` records the narrowed exclusion. No content, item type, template or
file changes.

### Why the currency stopped being per-environment (Foundry #1232)

An unbound area is not neutral. Through DW 10.26 it resolved the DEFAULT currency; on DW 10.28 it
resolves the REQUEST CULTURE's currency, so an `/en-us/` storefront serves USD carts. Measured on
foundry-sd4v.mydwsite4.com against Distribution 2c89fe6e: cart `CART783` carried
`OrderCurrencyCode USD`, while all 233 `EcomPrices` rows sample-data ships are `PriceCurrency EUR`.
A USD price context matches no EUR row, so the contract price (`TC-PRICE-CTR-0046`, 36.90), the
customer-group price (`TC-PRICE-GRP-0046`, 39.60) and the quantity tiers on `TCPROD0020` were all
inert and every subject fell through to `EcomProducts.ProductPrice` (TCPROD0046 served 45.00).

`EUR` is a base-owned CONSTANT, not an environment value: it is `CurrencyIsDefault` on every
`EUR$$<lang>` row the base ships. And the obligation could not be discharged by a remote consumer at
all: reaching a standing host by URL and Admin API key gives no SQL channel, and
`/Admin/Api/AreaSave` refuses the area outright (`{"Default page template": ["The value is
required."]}`) when `layoutTemplate` is empty. A binding the price resolver depends on therefore
travels with the layer.

### What is deliberately NOT shipped

`AreaEcomShopId` stays per-environment and `consumerObligation.bindShop` stands. Binding it makes DW
enforce group-in-shop on every product page, and only the FOUR top groups carry an
`EcomShopGroupRelation` row, so a subgroup PDP dies with

```
System.NullReferenceException
   at Dynamicweb.Ecommerce.ProductCatalog.ProductCatalogFrontend.IsGroupInCorrectShop(String groupId, String shopId, String languageId)
```

rendered as a `dw-error` module block - measured on DW 10.28.10 at
`/en-us/shop?GroupID=TCGRP-VARIANTS&ProductID=TCPROD0001`, 36 design probes red. Price resolution
does not need it: every `EcomPrices` row the Distribution ships carries an EMPTY `PriceShopId`.
`AreaEcomLanguageId`, `AreaEcomCountryCode`, `AreaFrontpage`, `AreaCdnHost`, `AreaStockLocationID`
and the timestamps also stay per-environment.

## 1.13.2

Patch: the stock `Swift - Newsletter - Sale Email` product rail named `FIXT0002` / `FIXT0004` /
`FIXT0006` / `FIXT0010`, rows sample-data 4.0.0 no longer ships, so the rail would have rendered
empty on every composition. The four ids are repointed to the brand masters at the same ordinals
(`TCPROD0002` / `TCPROD0004` / `TCPROD0006` / `TCPROD0010`). No other content, item type, template
or file changes.

## 1.13.1

### Binding the shop's product primary page is a consumer obligation (Foundry #969)

`surface.contract-notes.json` `perEnvironmentAreaExclusions.consumerObligation` gains
`bindProductPrimaryPage`: after deserialize, set SHOP1's `ShopProductPrimaryPageId` to the
environment's Shop/Product Details page id, before the host restart. The base ships the column as 0
because page ids are allocated per environment, and nothing told a consumer to set it, so product URLs
generated outside a page context had no primary page to resolve against. The version moves because the
contract a consumer follows gains an obligation; released as 1.13.1 because 1.13.0 already shipped. No serialized content changes.

## 1.13.0

### The TruvioCommerce repository ships its Build+Index.task (Foundry #1070)

`repositories/TruvioCommerce/` shipped `Products.index`, `Products.query` and
`Products.facets` and no task file, and no layer in the distribution shipped one. On a host
whose index builds are drained by the Repository task handler, a repository folder with no
`Build+Index.task` is never rebuilt, while a build call still answers success. The layer now
ships `Build+Index.task` (the stock Swift 2.4 `ProductsFrontend` task: `Products.index`,
build `Full`, repeat 1440) and declares it in `repositories[]`.

### The dashboard templates' cube icon ships with them (Foundry #686)

Five `Swift-v2_Dashboard_*` templates read `/Files/Images/Icons/cube.svg`, and no layer
shipped it. `ReadFile` returns nothing for a missing file, so the tile rendered an empty
coloured badge with no error. `files/Images/Icons/cube.svg` is the stock Swift v2.4.0 icon,
byte-identical to the design package's, and is declared in `files[]`.

### Every colorSchemeId names a scheme the theme defines (Foundry #1003)

The About and Contact rows `grid-row-2` carried `lightgrey`, which no scheme group defines;
both read `lightgrey1`. The Desktop Footer `grid-row-2` and Mobile Footer `grid-row-4` rows
carried `Dark` against the id `dark`, and the theme CSS matches `[data-dw-colorscheme]` by
exact value; both read `dark`. `tools/ci/Validate-Distribution.ps1` check 11 fails any
non-empty `colorSchemeId` that no theme layer's `ColorSchemes/*.json` defines.

### The seo descriptions follow the placeholder convention (Foundry #976, #1109)

The five `seo.description` values on Home, the Home preset, About, Contact and the footer
About us page carried the design package's vendor copy into the meta description and
`og:description`. Each now reads as a function-descriptive `Placeholder` string, in the merge
tree and in `Page presets/`, so a page rebuilt from the preset does not reacquire the vendor
sentence.

### Smaller corrections

- `templates.manifest.yml` no longer lists `Swift-v2_ProductComponentSlider` as referenced by
  Product Details; no serialized paragraph uses it (Foundry #631).
- `Products.index` carries a commented global-field example (`Source="CustomField_<Field>"`)
  and states that a Source naming no indexed field builds silently and indexes nothing
  (Foundry #1197).
- The README carries no hard-coded version; the composition example points at the edition
  pin (Foundry #972).

## 1.12.1

### The ProductMedia header said the PLP was serving those SVGs; it was not (Foundry #1171)

Comment only, no template logic and no serialized content changed.

1.12.0's header wrote that because `Swift-v2_ProductDefaultImage.cshtml` applies no format
filter, "the identical SVG rows have been serving through GetImage.ashx on the listing page
the whole time". The first half is right and the conclusion is wrong. The listing page
EMITTED an `img` node for every SVG row, which is why its counts were green. It never served
one. The `src` on that node is a `GetImage.ashx` url, and `GetImage.ashx` decodes with
SixLabors.ImageSharp, which ships no SVG decoder:

    Image cannot be loaded. Available decoders: Webp, TIFF, GIF, TGA, JPEG, PNG, PBM, BMP

Measured on the composed host: **17 of 17** `tc-*` image requests on one page load answered
HTTP 500 - with no width argument, with width alone and with `width&format` alike - and the
slides read `complete=true` with `naturalWidth=0`.

The asymmetry between the two templates is still real and still the finding, only narrower
than it was written: this template renders no node, the other renders a node that paints
nothing. The catalogue half is fixed in `truvio-demo` 1.7.0, which points every product row
at a PNG.

## 1.12.0

### The buy panel gets a row per component, so nine paragraphs render nine (Foundry #1165)

1.11.0 put the three missing components into rows that were already occupied, and the fix
was inert by construction. `Product Info (right side)` carried NINE active paragraphs
across FOUR `1ColumnFlex` rows and the PDP rendered FOUR - the lowest sort in each row,
the rest emitted with no markup, no `dw-error` and no empty wrapper. Dropped: 22564 SKU,
22565 Stock and 22566 Documents teaser, all three of 1.11.0's, plus 22379
`ProductShortDescription` and 22381 `ProductPriceTable`, which were already being dropped
before it. Those last two are what prove the renderer and not 1.11.0 is the cause.

Same shape as #1136 on a ProductComponent page rather than the ProductDetails page, and
the same fix: **one paragraph per grid row**. Four rows become nine, sequenced 1..9 in
the order the panel reads.

| row | paragraph | item type |
|---:|---|---|
| 1 | `paragraph-c1-1.yml` | `Swift-v2_ProductHeader` |
| 2 | `paragraph-c1-7.yml` | `Swift-v2_ProductNumber` |
| 3 | `paragraph-c1-9.yml` | `Swift-v2_ProductShortDescription` |
| 4 | `paragraph-c1-2.yml` | `Swift-v2_ProductPrice` |
| 5 | `paragraph-c1-3.yml` | `Swift-v2_ProductPriceTable` |
| 6 | `paragraph-c1-4.yml` | `Swift-v2_ProductVariantSelector` |
| 7 | `paragraph-c1-5.yml` | `Swift-v2_ProductStock` |
| 8 | `paragraph-c1-6.yml` | `Swift-v2_ProductAddToCart` |
| 9 | `paragraph-c1-10.yml` | `Swift-v2_ProductMediaTable` |

No paragraph identity moves: every one keeps its `paragraphUniqueId`, `sourceParagraphId`,
`sortOrder` and fields, and only the row it hangs off is new. Four rows keep their own id
too, each staying with the occupant it was already rendering, so a seeded host converges
by gaining five rows rather than by having its panel replaced. The rhythm is unchanged -
the panel opens on `topSpacing` 5, the header block closes on 3, the variant selector
keeps its 4/4 band, and the panel closes on `bottomSpacing` 5.

All eighteen paths are in `replace-manifest.json`, replacing the thirteen that described
the four-row shape.

### The PDP gallery stops discarding the pictures it resolved (Foundry #1166)

`swift-v2_productmedia` painted an EMPTY `carousel-inner` on every PDP - 0 `img` and 0
`video` inside the block on three products, all 200 with `dw-error` 0, after a recycle and
a full rebuild of both repositories. #1145 had already fixed the data and the symptom did
not move.

**It was never the data.** Read-only against the host's stock Swift 2.4
`Paragraph/Swift-v2_ProductMedia.cshtml`, images resolve by asset-category **system name**:

```csharp
product.AssetCategories.Where(x => selectedAssetCategories.Contains(x.SystemName))
```

That is the `EcomDetailsGroupSystemName`, and nothing else - not `ProductAssetCategory`,
not the media folder, not an id. Paragraph 22402 asks for `["Images"]`, `EcomDetailsGroup`
8 is named `Images`, 276 rows carry it. The rows resolved.

They were then thrown away by a **format allowlist** hardcoded in the template:

```csharp
supportedImageFormats = new string[] { ".jpg", ".jpeg", ".webp", ".png", ".gif", ".bmp", ".tiff" };
```

No `.svg`, while `EcomDetailsGroup` 8 itself declares svg among its
`DetailsGroupExtensions`. Every image this distribution ships is an SVG.

And that is why the symptom was an empty container rather than a missing one:
`totalAssets` counts only what the allowlist accepts, so it was 0; with
`DefaultImageFallback` true the next branch forces the list to the default image and
`totalAssets` to 1, so the outer block renders - carousel, rails and modal all paint - and
then each slide is gated on the same allowlist a second time and the default image is the
same `.svg`. Not one `carousel-item` is emitted.

The PLP was green throughout because `Swift-v2_ProductDefaultImage.cshtml` applies **no
format filter at all**. That asymmetry between two stock templates is the whole finding.

`files/Templates/Designs/Swift-v2/Paragraph/Swift-v2_ProductMedia.cshtml` is a one-token
override of the stock render path, alongside the layer's one existing override
(`RelatedProductsList.cshtml`) and documented in-file the same way: `".svg"` added to
`supportedImageFormats`, everything else stock byte for byte, so a Swift roll is a re-copy
plus the same one edit. Declared in `files[]` and in `placeholders[]`.

Scoped to `ProductMedia`. `ProductMediaGallery` carries the same allowlist but no layer
paragraph uses it; `ProductMediaTable` carries it too but serves PDFs, which the stock
document formats already accept.

### repositories[] and itemtypes[] are declared (Foundry #1167)

`layer.json` grows `repositories` (3) and `itemtypes` (130), in the same composed-site
Files-relative vocabulary `files[]` and `placeholders[].path` already use. Before this,
133 of this layer's staged paths were declared nowhere: a consumer staging from `files[]`
staged none of them, an audit comparing `files[]` to disk called the layer clean, and a
retired definition could not be detected as retired. `layers/layer.schema.json` carries
the two new arrays and `tools/ci/Validate-Distribution.ps1` check 10 diffs all three
against disk in both directions, and asserts every placeholder resolves into them.

### Consumer impact

Content ymls changed, so a host on 1.11.x needs a **surface-swift Replace** before the
buy panel renders nine. A template was added, so the `files/` overlay needs restaging
before the gallery renders images. No re-seed: no data change ships here.

## 1.11.0

### The PDP buy panel gets the four children it was short (Foundry #1160)

Container-scoped inside `[data-dw-itemtype='swift-v2_productcomponentselector']`, on both
PDPs and in both identities, the panel held exactly four painted components:
`productheader` 22 px, `productprice` 99 px anonymous / 30 px signed in,
`productvariantselector` 172 px, `productaddtocart` 0 px anonymous / 60 px signed in.
Marine's holds eight. Absent: `swift-v2_productnumber`, `swift-v2_productstock` (both 0
matched page-wide) and the buy-panel documents teaser - the one
`swift-v2_productmediatable` on the page is the section table further down, 0 inside the
panel.

Nothing was wrong with the data or the templates. `ProductNumber` is set on all 96
products, all 60 `EcomStockUnit` rows are populated at qty 148, `EcomDetailsGroup` 7
(`Manuals`) holds 2 pdf rows per product, and the PLP card renders SKU, description and
stock from these same three components on these same products. The paragraphs were never
in the composition: #1136 split the five SECTION heads from their components and did not
touch the panel.

Three paragraphs are added to `Product Components/Product Info (right side)`, placed so
the panel reads in marine's order rather than appended at the end:

| where | sort | item type | why there |
|---|---|---|---|
| `grid-row-1/paragraph-c1-7.yml` | 7 | `Swift-v2_ProductNumber` | between the title (1) and the lede (9), which is marine's `title, SKU, lead` |
| `grid-row-2/paragraph-c1-5.yml` | 5 | `Swift-v2_ProductStock` | after price (2) and the quantity-break table (3), before the variant selector in row 3 |
| `grid-row-4/paragraph-c1-10.yml` | 10 | `Swift-v2_ProductMediaTable` | after add to cart (6), the teaser marine closes its panel with |

The fourth of the marine children, the lede, is `Swift-v2_ProductShortDescription`, and it
is already on disk at `grid-row-1/paragraph-c1-9.yml` and already registered - 1.10.0
landed that registration. "Lead" in the parity census is the lede paragraph, not a
delivery lead time; the layer needs no new field for it and the data layer seeds none.

Field values are lifted from the PLP card instances of the same components, which are the
proven-rendering ones: the stock component keeps `HideInventory` and `HideStockState`
both false, because the area gates price and cart and never stock, and the SKU keeps
`HorizontalAlignment start`. The teaser binds `ImageAssets ["Manuals"]` - the one asset
category that exists on a composed host, the same discipline #1145 imposed on the gallery
- with `DefaultImageFallback false`, so a product with no manual shows nothing rather
than its own photograph in a documents list, and `HideThumbnails true` with a `h6`
`Documents` title, so it reads as a teaser and not as a second copy of the section table.

MARINE'S `hideForPhones` ON THE TEASER IS NOT REPRODUCED, and not by choice: the
serializer's paragraph fragment carries no visibility block at all. The twelve keys a
`paragraph-*.yml` can hold are `paragraphUniqueId`, `sourceParagraphId`, `sortOrder`,
`itemType`, `header`, `template`, `colorSchemeId`, `moduleSystemName`, `moduleSettings`,
`fields`, `permissions`, `columnId` - visibility exists on `page.yml` and nowhere else.
The teaser therefore ships visible at every width. Hiding it on phones is a theme
decision until the fragment grows the field.

All three are registered in `replace-manifest.json`. That is the known drift class here:
a paragraph file no manifest path names is a file the deserializer never creates, and it
fails silently and looks like a content bug. The new `sourceParagraphId` values are
90023-90025 in the reserved 90000+ band.

VALIDATION is container-scoped, never page-wide:
`[data-dw-itemtype=swift-v2_productcomponentselector] [data-dw-itemtype]` on both PDPs,
with the SKU rendering the `ProductNumber` literal and the stock line rendering
`In stock`. #1155 is the same measurement taken page-wide and getting it wrong.

## 1.10.1

### The related-products table served the prices the padlock withholds (Foundry #1154)

A DATA LEAK, and the only defect in this round that is not a cosmetic one. Area 3
ships `AnonymousUsers = cart-price`. The gate demonstrably works for the two PDP
components that read it - the price column renders the sign-in lock and the
add-to-cart column measures `0 px` anonymous, `60 px` signed in. The related-products
list does not read it. Measured anonymously on both PDPs at Distribution 4a4cd05b:
`main [itemprop='price']` totals **5**, all five inside
`[data-dw-itemtype='swift-v2_relatedproductslist']`, each with a matching
`.text-price` and an `itemprop='priceCurrency'` content of `USD`. Signed in the total
is 6 - the same five plus the one the price column is allowed to show. So the exact
figures the padlock exists to withhold are in the served HTML of the same page,
machine-readable, and scraping a gated B2B price list needs no session: it needs the
PDP of one product that relates to others.

The render path is `Swift-v2_RelatedProductsList.cshtml` -> a ServicePage ->
`eCom/ProductCatalog/RelatedProductsList.cshtml`, and the stock 2.4 file of that path
is where the row is built. This layer now ships an OVERRIDE of it. That is a different
kind of file from everything else the layer carries: a layout variant is inert until a
paragraph's `Template` field names it, whereas a file at a stock render path takes
effect the moment the layer is on disk. The override is therefore kept byte-minimal -
**seven inserted lines and zero modified stock lines**, verified by diff against the
2.4 tree:

- two booleans beside the two the stock file already computes and then never uses -
  `hidePrice` and `hideAddToCart`, spelled exactly as `Swift-v2_ProductPrice.cshtml`
  and `Swift-v2_ProductAddToCart.cshtml` spell them, so the three files read as one
  idiom;
- `@if (!hidePrice)` around the contents of the price cell;
- `@if (!hideAddToCart)` around the cart form, because the same gate's other half is
  the third copy of the figure - the form's hidden `ProductPrice` input - and the PDP
  buy panel already hides its cart anonymously, so the row now matches it.

Both cells KEEP their `<td>`. The table's header row is unconditional, and a dropped
cell shifts every column after it. Suppressing contents and not the cell is what the
stock slider card (`eCom/ProductCatalog/ProductSliderStandard/Product.cshtml`) does in
the same situation, and it is the whole of the pattern being copied.

No lock badge is rendered here. The affordance is the theme's
`Swift-v2_ProductPrice/PriceWithSignIn` variant and it is deliberately the one place
on the page that states the gate; a badge per related row would be noise and would
break the assert that counts `.td-price-lock` as exactly 1.

On an area whose `AnonymousUsers` value does not contain `price`, neither branch is
reached and the file renders byte-identical output to the stock one.

VALIDATION is the mirror, not the absence: anonymously `main [itemprop='price']` and
`main .text-price` must both be 0 on both PDPs while `.td-price-lock` and its
`__action` anchor stay at 1, and signed in both counts must be 6. A selector that
matches nothing reads the same as a subject correctly hidden, so the control is
flipping the area's `AnonymousUsers` value off and watching the anonymous count rise.

## 1.10.0

Four composition defects from the v5 round-two census, all the same shape: a
paragraph or a repository file naming something that does not exist, or omitting
something a template dereferences. None raised an error and every row count
around them was correct.

### The gallery named two asset categories and got neither (Foundry #1145)

The PDP hero gallery set `ImageAssets ["Images","Product_details"]` with
`DefaultImageFallback 0`. Both names are stock Swift's, where `Images` is a system
asset category and `Product_details` sits beside it; the Distribution's base ships
neither, so on a composed host `EcomDetailsGroup` holds one row - `Manuals`,
created by the data layer for its pdf rows - and both names filtered to nothing at
`Swift-v2_ProductMedia.cshtml:129`. The default-image fallback at `:145` could not
fire either: it requires `selectedAssetCategories.Count() == 0` and the count was
2. The component emitted its wrapper and no children - childCount 0, innerHTML
length 0, `358 x 0 px` at 390, 0 `img` page-wide at 1440, on both measured products
in both identities.

The paragraph now names one category, `Images`, and sets `DefaultImageFallback 1`.
truvio-demo creates that category and puts its 180 image rows in it - the data half
of contract (a) in the issue. `Product_details` is dropped rather than also created:
a second category holding the same rows is a second thing to keep true, and the
gallery reads one strip. The fallback flag matters independently - with it at 0 the
failure mode is an empty wrapper that paints non-zero at desktop and zero at mobile
from identical DOM, which is what made a paint-judged presence assert flip by
viewport.

surface-swift still ships no asset category of its own. A surface NAMES categories;
a data layer creates them.

### Related products shipped Fields NULL into an unguarded Count (Foundry #1146)

`Swift-v2_RelatedProductsList.cshtml` reads
`Model.Item.GetList("Fields")?.GetRawValue().OfType<string>().ToList()` and then
calls `.Count()` on it with no null guard. `GetList` returns null for a field never
written, the `?.` short-circuits the chain, and the `.Count()` after it dereferences
null. The yml carried fourteen of the item type's fifteen fields and omitted this
one, so the component emitted nothing at all -
`[data-dw-itemtype='swift-v2_relatedproductslist']` matched 0 on both PDPs, in both
identities, at both viewports - while `EcomProductsRelated` held 324 rows, 6 of them
on TCPROD0001 and 5 on TCPROD0051.

`Fields` now ships as `"[]"`, the empty list the stock composition writes for an
unselected checkbox list. Empty and not populated: `Fields` on this item type is a
DISPLAY-GROUP picker, so naming a group would bind the surface to something only a
data layer creates. Same class as #1129.

### The spec band states what the group it names must contain (Foundry #1147)

The PDP Specifications paragraph binds `DisplayGroups ["tc_specs"]`, and the group
was landing with 28 members in `EcomFieldDisplayGroupFields` against 6 names in the
denormalised `FieldDisplayGroupFieldIds` column, one of which -
`ProductCategory|tc_content|tcMedia` - is not a field on any host; the real system
name is `tcMediaSet`. No yml, item-type XML or repository file in this layer carries
that string, and no `ItemType_*` row on the measured host does either. It exists in
that one column only, residue of a seed that typed the list beside the member table
instead of deriving it. The row half is truvio-demo's.

What this layer owns is the naming, so `surface.contract-notes.json` records the
guarantees a composing data layer has to keep for the band to draw anything: the
frontend flag the paragraph's own option query filters on, the
`ProductCategory|<FieldCategoryId>|<FieldId>` reference form, the rule that the
denormalised column is WRITTEN FROM the relation rather than typed beside it, that
every name in it must resolve to a live `EcomProductCategoryField` row, and
`tcMedia -> tcMediaSet` as a known wrong name. The scope note is the part that is
easy to get backwards: `tc_specs` spans four categories and a product renders only
the fields it holds a value for, so seven of twenty-eight on one product is correct
behaviour - the remedy is spreading values, never shortening the group.

### The PLP rail gets attribute facets (Foundry #1149)

`Products.index` set `SkipCategoryFields True`, so the index carried no
`ProductCategory|...` field while the database held 28 category fields with 420
values, and no attribute facet could be added at all. The rail rendered Group (24
values) and Price (2 of its 4 declared bands) against marine's three, the third
being a real attribute facet.

Four changes, and they only work together - a facet is decorative unless the Field
is a SystemName in the index, the QueryParameter is a Parameter in the query with a
`MatchAny` expression in the prunable group, and the Facet is declared in the facets
file:

- `SkipCategoryFields` **True -> False**, or every `ProductCategory|` Source resolves
  empty.
- `SkipDetailImages` **True -> False**: an asset-category gallery and a hover
  alternative image are detail-image rows, and an index that skips them cannot serve
  either to a list surface. This is the index leg of #1145.
- **Four attribute fields**, sourced in the qualified form -
  `tc_data_models|tcMaterialClass`, `tc_commerce|tcDeliveryLeadTime`,
  `tc_content|tcLanguageCoverage`, `tc_users|tcAccountTerms` - measured at 5, 5, 5
  and 4 distinct values over the fifteen products each category owns.
- **The Manufacturer facet is dropped.** It bound a field that resolves and indexes
  nothing: `EcomManufacturers` is empty and `ProductManufacturerId` is NULL on every
  row. `Condition HasValue` suppressed it, so the file declared three facets and the
  rail drew two. The index field and the query parameter STAY - a passed parameter
  with no expression filters to nothing - so a catalogue that ships manufacturers
  restores the facet in four lines.

Four attribute facets and not one because this catalogue PARTITIONS its products
across its four field categories: each owns fifteen products and has no value on the
other forty-five. `Condition HasValue` then does the honest work per listing. A
catalogue with catalogue-wide attributes ships one facet here; the count follows the
data, never the file.

### The replace manifest lists what is on disk, exactly

`replace-manifest.json` carried 294 files for `content/area-3` while 292 exist: eight
entries under `Customer center/CSR/grid-row-1|2|3` with no file behind them, and six
files under `Customer center/Overview/grid-row-6|7` named nowhere. Paragraph numbers
21-24 match across the two spellings and the grid-row indices shift by five, so this
is rename residue - two rows moved pages, the manifest kept the old names and never
learned the new ones. The manifest is the deploy inventory, so eight entries pointed
at nothing and six files were never staged, silently, in both directions at once.

**The two Overview rows have never been staged by any deploy of this layer**, so the
next run is the first on which they render. That is composition which has not been
seen, not composition that regressed, and it wants one look.
## 1.9.1

The Features and FAQ section heads get their bodies (V5-PLAN round two, item 3).

1.8.0 shipped `<h2 id="features">` and `<h2 id="faq">` as `Swift-v2_Text` paragraphs with
an empty `Text` field, on the stated understanding that the data half would fill them. It
does, here. Both are product-independent copy on the shared detail page, which is how
marine's own five-question FAQ works, so they live in the paragraph rather than on a
product row.

Features is six lines, and every one of them names something the page beside it actually
draws: the unit the quantity is calculated in, the account price against list, the
quantity ladder, the stock position, the documents table, the option selectors. FAQ is
six questions answering what a B2B shopper asks when a price is hidden until sign-in and
a row is orderable at zero stock.

A stranded section head is the defect the parity report named on marine's flagship page -
`RelationType='related'` over an empty div - and these two were the last of them on this
PDP.

## 1.9.0

Five PDP sections rendered a head over nothing. `Swift-v2_ProductLongDescription`,
`ProductFieldDisplayGroups`, `ProductMediaTable`, `ProductBom` and `RelatedProductsList`
emitted no markup at all on the flagship detail page - no gridcolumn, no wrapper, no
empty div - while their `h2[id]` anchors and the anchor nav above them all rendered
(Foundry #1136).

### One column slot holds one paragraph

The 1.8.0 skeleton paired each section head with its component in **column 1 of the same
`1Column` row**. A Swift grid row emits one `gridcolumn` per column, so the second
paragraph of the pair is dropped silently - the grid column binding law of #749, and the
same shape as #636. The proof was on the page: the two rows holding a `Swift-v2_Text`
alone (Features, FAQ) rendered their bodies, and the `2Columns` media row rendered both
of its paragraphs.

Each of the five sections is now **two rows**: the head keeps its own `1Column` row and
the component gets a `1Column` row of its own directly beneath it. Fifteen rows on the
page instead of ten, resequenced 1..15, with the head row's `bottomSpacing` dropped to 0
and the component row carrying the section's closing `bottomSpacing: 4`, so the vertical
rhythm is what it was. No paragraph identity changes: the five component paragraphs keep
their `paragraphUniqueId` and their fields, and only the row they hang off is new.

The alternative - a `2Columns` row per section - was rejected: it puts the head beside
its content rather than above it, which is not the measured marine shape.

**This changes content ymls.** A host built on 1.8.x needs a surface-swift Replace to
pick the new rows up; a data-only re-run will not move a paragraph between grid rows.

## 1.8.0

Density parity, structure half (V5-PLAN round two, item 1). The PLP row and the PDP are
rebuilt against the measured marine inventory. What this release ships is the SHAPE and
the COMPONENT CHOICES; what fills them is the data layer's half, and several sections
below will render empty until it lands. That is deliberate: an empty section that is
present, anchored and selectable is measurable, and a section that does not exist is a
gate entry that passes by finding nothing.

### The PLP card is one row, not four

The Product List Card shipped four components in four separate `1ColumnFlex` rows. The
measured marine card is ONE `12ColumnsFlex` / `Swift-v2_RowFlex` row with seven populated
columns and five empty, which is what makes a list row readable at 124px and assertable
per element instead of per stack.

Seven columns now, in marine's order: default image (120px, alternative-image hover),
`Swift-v2_ProductNumber`, the `h2.h6` header, `Swift-v2_ProductShortDescription`,
`Swift-v2_ProductStock` with the inventory count visible, `Swift-v2_ProductPrice`, and
`Swift-v2_ProductAddToCart`. Stock is NOT gated for anonymous visitors - marine gates
price and cart and nothing else - and the cart component's own stock band is suppressed,
because the stock column owns that line and two of them on one row read as a bug.

### The PDP has ten rows

Breadcrumb and the gallery/buy-panel row are unchanged. The gallery was already
configured for multiple assets (`ImageAssets: ["Images","Product_details"]`, thumbnails
bottom, `ShowOnlyPrimaryImage: false`) and needed no change to carry a real image set.
Then: an anchor strip, Overview, Specifications, Documents, Package contents, Related
products, Features, FAQ.

Overview and Specifications keep their existing components and gain a `Swift-v2_Text`
head each carrying the section's `<h2 id>`; both bodies get `HideTitle: true`, so the
heading is emitted once, by the element that owns the anchor.

Component choices, each from the Swift 2.4 vocabulary the parity report maps:

| section | component | binding |
|---|---|---|
| Documents | `Swift-v2_ProductMediaTable` | `ImageAssets: ["Manuals"]`, `HideThumbnails: true` - an `EcomDetailsGroup` system name, not a product file field |
| Package contents | `Swift-v2_ProductBom` | `ListComponentSource: "39"`, the Product List Card, so a BOM line renders as the same seven-component row the PLP renders |
| Related products | `Swift-v2_RelatedProductsList` | `SourceType: "related-products"`, service page 47 |
| Features, FAQ | `Swift-v2_Text` | heading in `Title`, body empty - the item fields the data layer fills |

Relations are the list renderer and NOT `Swift-v2_ProductComponentSlider`. The report
measures marine's own carousel rendering zero items on the aurora and leaving its section
head stranded; a list degrades to a visible empty list instead of an empty div inside a
slider shell, and the `Related products list` service page this layer repaired in 1.5 is
already wired for it.

### The anchor strip has a renderer, and fills itself

`TC_AnchorNav` has shipped as an unused item type since 1.6. It now has a paragraph on
the PDP and, for the first time, `Templates/Designs/Swift-v2/Paragraph/TC_AnchorNav.cshtml`.

Swift stores a repeater as an item-list id, so a serialized layer can ship the paragraph
but not its `TC_AnchorNav_Item` children - `AnchorNav_Items` is `0` and always would be.
The template emits its shell either way, and the theme's `default_custom.js` builds the
links from `main h2[id]` in document order when the list is empty. An editor who fills
the repeater overrides the discovered list entirely. Both paths emit the current path in
front of the fragment, because Dynamicweb's sitewide `<base href>` sends a bare
`#overview` to the front page.

### Manifest registration

Every paragraph added here is registered in `replace/replace-manifest.json`. So is
`Product Info (right side)/grid-row-2/paragraph-c1-3.yml`, the `Swift-v2_ProductPriceTable`
orphaned since 1.7.0: the file has been on disk and absent from the manifest, so the
deserializer never created it and the PDP has never had a quantity-break table even
though this layer ships one. An unregistered paragraph file fails silently and reads as a
content bug, which is why this is checked rather than remembered.

Known residual drift, unchanged here and named so it is not lost: six
`Customer center/Overview` files on disk are still unregistered, and nine
`Customer center/CSR` manifest paths still name files that do not exist. Both are
recorded in 1.7.0. Registering the first six would create two rows on the customer-center
overview that have never rendered, which is a behaviour change this release has no
measurement for.

### Selectors this release makes assertable

The gate binds to rendered markup, so here is what each addition emits. Swift stamps
`data-dw-itemtype` with the lowercased item-type system name on the grid column, which is
the stable half of every selector below.

PLP row, inside `main .product-list article.product[data-product-id]`:

| element | selector |
|---|---|
| image | `[data-dw-itemtype="swift-v2_productdefaultimage"] img` |
| SKU | `[data-dw-itemtype="swift-v2_productnumber"]`, `[itemprop="sku"]` |
| name | `[data-dw-itemtype="swift-v2_productheader"] h2` |
| short description | `[data-dw-itemtype="swift-v2_productshortdescription"]` |
| stock | `[data-dw-itemtype="swift-v2_productstock"]` |
| price | `[data-dw-itemtype="swift-v2_productprice"]`; signed out, `.td-price-lock` |
| add to cart | `[data-dw-itemtype="swift-v2_productaddtocart"]` |

PDP:

| section | selector |
|---|---|
| anchor strip | `main nav.td-anchornav[data-td-anchornav]`, links `.td-anchornav__link` |
| Overview | `main h2#overview`; body `[data-dw-itemtype="swift-v2_productlongdescription"]`, `[itemprop="description"]` |
| Specifications | `main h2#specifications`; body `[data-dw-itemtype="swift-v2_productfielddisplaygroups"]` |
| Documents | `main h2#documents`; table `[data-dw-itemtype="swift-v2_productmediatable"]` |
| Package contents | `main h2#package-contents`; `[data-dw-itemtype="swift-v2_productbom"]` |
| Related products | `main h2#related`; `[data-dw-itemtype="swift-v2_relatedproductslist"]` |
| Features | `main h2#features` |
| FAQ | `main h2#faq` |
| price lock, detail | `main .td-price-lock--pdp`, its anchor `.td-price-lock__action` |

Two dead selector arms the report names are now worth retiring rather than fixing:
`swift-v2_productname` and `swift-v2_productdescription` name item types that do not
exist in Swift 2.4, and never matched anything.

## 1.7.1

Two measurements from the closing round of the v5 end-to-end on DW 10.28.10, both of the same
family: a value that is one escape level too deep, and a gate that reads a field nobody declared.

**The PDP spec band threw on every product, because `DisplayGroups` carried three backslashes.**
`Shop/Product Details/grid-row-6/paragraph-c1-10.yml` wrote the field as
`"[\\\"tc_specs\\\"]"`. YAML resolves `\\` to one backslash and `\"` to one quote, so what
landed in the item table was `[\"tc_specs\"]` — a literal backslash where JSON expects a quote —
and Swift's parse of the field raised
`System.Text.Json.JsonException: "'\' is an invalid start of a value"` into a `dw-error` on the
detail page of every product in the catalogue. The band rendered nothing and the exception rendered
instead.

The value is now `"[\"tc_specs\"]"`, which lands as `["tc_specs"]`. That is the encoding the other
JSON-array fields in this content tree already use and always used —
`Product Details/grid-row-2/paragraph-c1-7.yml` writes `"ImageAssets": "[\"Images\",\"Product_details\"]"`
and both checkout pages write `"DisabledWeekdays": "[\"6\",\"0\"]"`. This paragraph was the only
file in the tree carrying the deeper form, which is why nothing else on the site threw.

**Five gates across four item types read fields nobody declared, so five shipped paragraphs
rendered nothing and said nothing.** The PLP renders five product rows and none of them carried a SKU
(Foundry 1115). The `Swift-v2_ProductNumber` paragraph on the Product List Card is present, active,
bound to a real grid column and pointed at a product whose `ProductNumber` is populated; the stock
template emits `itemprop="sku"`. The only gate past `product is object` is
`Model.Item.GetBoolean("HideProductNumber")` — and `ItemType_Swift-v2_ProductNumber.xml` declared
`Title` and `HorizontalAlignment` and nothing else, which the host item table confirms column for
column. No exception, no `dw-error`: the cell simply did not render and Swift dropped the empty grid
column.

`HideProductNumber` is now declared on the item type, `System.Boolean` with a `CheckboxEditor` and
`defaultValue="False"`, copied verbatim from `ItemType_Swift-v2_EmailProductCatalog.xml`, which has
carried the identical declaration all along — the two templates read the same field and only one
half of the pair was ever declared.

A sweep of the whole surface then asked whether anything else gates the same way. Every
`Item.GetBoolean("…")` call site in the Swift 2.4 design tree — 222 in all, of which 148 read the
current paragraph's own item and the rest read runtime loop objects no item type governs — was
mapped to its owning item type and checked against this layer's XML. Four more were undeclared, and
all four are the same silent shape:

| item type | field | what did not render |
|---|---|---|
| `Swift-v2_ProductStock` | `HideStockState` | the stock state band (`!hideStock`) |
| `Swift-v2_ProductMediaTable` | `DefaultImageFallback` | the default-image fallback path |
| `Swift-v2_ProductMediaTable` | `ShowOnlyPrimaryImage` | the primary-image-only asset path |
| `Swift-v2_ProductComponentSlider` | `Autoplay` | slider autoplay, on the shared `ProductSliderComponent` partial |

All four are declared now, each copied verbatim from the sibling item type in this layer that
already declares it — the label, description, editor and default are not authored here, they are the
ones the surface already ships. `AutoplayInterval` comes with `Autoplay` because autoplay without
its interval is half a feature and `ProductSliderComponent.cshtml` reads both. The sweep is clean at
zero: no template in the tree gates on a field its own item type does not declare.

The shared partials needed their caller traced rather than their path parsed.
`Components/Specifications/*` renders on `Model` from `Swift-v2_ProductFieldDisplayGroups` and its
accordion sibling; `ProductListFacets/*` on the facets paragraph; `OrderDeliveryDate.cshtml` on the
`Swift-v2_CheckoutApp` paragraph; and `ProductSliderComponent.cshtml` on whichever paragraph posted
its own `Model.ID` as the `ParagraphId` form field — which is how `Autoplay` was found: the partial is
shared with `Swift-v2_ProductGroupSlider`, which declares the field, and the naive path-to-item-type
mapping reads the call site as satisfied because *some* item type declares it. Two call sites in
`Components/VariantSelector.cshtml` pass a variable rather than a literal field name and cannot be
checked statically at all; they are recorded here rather than silently counted as clean.

Both fixes are authored against measured host state — the item tables read off `sys.columns` on the
10.28.10 e2e host, the escape levels read off the landed item row — and their rendered proof is one
re-run away.

## 1.7.0

**The PLP row had no SKU, because the paragraph that renders it was never deployed.** The
branded PLP renders five rows and the design leg's `PLPROW-01` found no product number on any
of them. The cause is not a template gap and not an app setting: Swift 2.4 composes the PLP
card out of paragraphs on a component page, the card already carries a
`Swift-v2_ProductNumber` paragraph (`header: SKU`, `sourceParagraphId 22301`) on disk, and the
stock `Swift-v2_ProductNumber.cshtml` already emits `itemprop="sku"`. The file was simply
absent from `replace/replace-manifest.json`, so the deserializer never created it - and
reported `979 created, 0 failed` while not creating it. The paragraph-id gap in the rendered
page says the same thing: 22305, 22306, *22308*.

`Product List Card/grid-row-2/paragraph-c1-2.yml` is now registered, and so are the two
`grid-row-4` files (the row and its `Swift-v2_ProductAddToCart` paragraph) that had drifted out
of the manifest with it. No template ships and no content changes - the three files were
already authored.

**The PDP spec band is back, with the data it needs behind it.** 1.5.0 removed the
`Swift-v2_ProductFieldDisplayGroupsAccordion` band because no layer shipped an
`EcomFieldDisplayGroups` row, so it rendered empty on every deserialize. That was the right
call for the composition as it stood; it is no longer the composition. `truvio-demo` now seeds
the `tc_specs` display group over its 28 category fields, so the band has something to name.

It comes back as the always-visible variant rather than the accordion:
`Swift-v2_ProductFieldDisplayGroups` with `Layout: table`, titled *Specifications*, on a new
full-width row (`grid-row-6`, sortOrder 4) under the Overview band on `Shop/Product Details`.
`HideFieldsWithZeroValue` and `HideGroupHeaders` are on, so a product renders only the fields
it carries a value for and one group serves all four product categories. The accordion item
type stays available and unused; it depends on
`Swift-v2_ProductFieldDisplayGroupsLayoutSelector`, which this layer does not ship.

A composition without `truvio-demo` seeds no display group and the band renders empty, exactly
as it did before 1.5.0 - but `base-swift`, the only such composition that carries this page,
pins `EcomProducts 0`, so there is no product to open it on.

**`replace/_content/templates.manifest.yml` had drifted.** It declared neither
`Swift-v2_ProductNumber` nor `Swift-v2_ProductLongDescription`, and listed
`Swift-v2_ProductAddToCart` against `Product Info (right side)` only. All three now match the
content tree, alongside the new `Swift-v2_ProductFieldDisplayGroups` entry.

Known remaining drift, not touched here: `replace-manifest.json` still omits six
`Customer center/Overview` files and `Product Info (right side)/grid-row-2/paragraph-c1-3.yml`,
and still lists nine paths that no longer exist. A regeneration is the clean fix and is a
change of its own.

## 1.6.1

**The area now carries its own head include (Foundry 1031).** On a freshly deserialized site the
area item field `Swift-v2_Master.CustomHeadInclude` measured as the empty string, so
`default_custom.css` and its render-critical token block were absent from every rendered page while
the three Style-asset sheets linked normally. Nothing failed and the one-shot proof reported green,
because a missing stylesheet is not an error — it is a site that looks slightly wrong.

The field was in this layer's `excludeFieldsByItemType` for `Swift-v2_Master`, sitting in a list of
genuinely per-solution values (tag-manager id, favicon, verification meta, social ids). It does not
belong there: those are a customer's own values and this one is a path into a file the distribution
itself ships. While it was excluded, no serialized content could carry it and there was nowhere else
for the binding to live. It is removed from the exclusion list in the layer config and both mode
manifests, and both `area.yml` files now set
`/Files/Templates/Designs/Swift-v2/Custom/DefaultHeadInclude.cshtml`.

The second half of the finding is a warning for anyone repointing this field: it holds **one** path,
and `default_custom.css` is registered from *inside* `DefaultHeadInclude.cshtml`. Pointing the field
at a customer head include therefore unloads the theme's first tier silently — the customer include
must call `AddStylesheet` on `default_custom.css` first and its own sheet second.

## 1.6.0

**A repository this distribution owns, and the Shop paragraph bound to it (V5-PLAN 2.4).**
`repositories/TruvioCommerce/{Products.index, Products.query, Products.facets}`, staged before host
start the way `surface-headless` stages its own `Headless/` set, and the Shop page's
`Swift-v2_App` repointed from `/Files/System/Repositories/ProductsFrontend/` to it on both the
`IndexQuery` and the `FacetGroups` path.

Why not keep binding `ProductsFrontend`: it is host-supplied — the base contract records it as
`provisionedByGate: false`, no layer ships it — and its facet file still declares facets for the
design package's own demo catalogue, which are dead on any catalogue this distribution composes. A
facet whose field has no values is worse than a missing facet: it renders, takes a slot in the rail
and filters nothing. The host's files are **not** overwritten; the base contract carries no
file-path ownership rule, so two layers on one path would be an unguarded seam.

The three files are deliberately minimal and base-schema only — group, price range and manufacturer,
no category-field bindings, because the base ships no category fields. Each carries the fill-in
recipe for adding one, and the recipe names all three files, because a facet added to one of them
and not the other two is decorative. `Products.facets` also records the failure mode worth knowing:
a repository that is missing at request time returns **HTTP 200** with an in-page Lucene error, so a
repository is never asserted by status code.

**`TC_AnchorNav` and `TC_AnchorNav_Item`** join `itemtypes/`: an in-page jump strip as a real item
type, unused until a row adds it. It exists because the thing a site reaches for instead is a Text
paragraph holding hand-authored `<nav>` markup and an inline `<script>` — content no serializer
round-trips and no editor can safely edit. The child ships no field defaults on purpose: an empty
default renders visibly empty, where a realistic one renders plausible content for a field that
never arrived.

`layer.json` `placeholders[]` declares all five.

## 1.5.2

Patch: the layer ships the Swift version stamp — `files/System/Truvio/swift.stamp.json`,
overlaid to `wwwroot/Files/System/Truvio/swift.stamp.json`:

```json
{ "tag": "v2.4.0", "version": "2.4.0" }
```

A running site has had **no Swift marker at all**: the design package leaves nothing on disk
that names the release it came from, so a session (or a gate) could read the DW version and the
installed AppStore app versions off the host but had to *ask* which Swift it was looking at.
That is the one version axis of the v5 spine (V5-PLAN §2.2) with no observable artifact, and
this file is it. The preflight reads it by path; `tag` is the `dynamicweb/Swift` release tag,
`version` the same release in the 3-digit form this layer's `swiftVersion` already carries.

Declared in `layer.json` `files[]` like every other disk-overlay path this layer owns, so the
activation overlay copies and MD5-verifies it with the 32 design templates. Patch bump: no
content, no SQL, no item type and no template changes — one new inert file on disk.

## 1.5.1

Patch: the serializer config `swift-content-2.4.json` renames its output-subfolder keys onto
the 0.9.0 engine names (`replaceOutputSubfolder` / `mergeOutputSubfolder`); the 0.8.x names
are dead keys the loader ignores while silently defaulting both values. Output paths are
unchanged (the defaults matched). Foundry #561.

## 1.5.0

Four defects the layer shipped since the base split: a dead PDP band, an open CSR gate, two
service pages with no renderer, and no design-template overlay at all.

- **The PDP field-display-group band is gone.** `Product Components/Product Info (right side)/`
  `grid-row-5` held one `Swift-v2_ProductFieldDisplayGroupsAccordion` paragraph naming
  `FieldDisplayGroups: ["MainFeatures","All_specs"]`. No layer in this Distribution ships an
  `EcomFieldDisplayGroup` table, so neither group has ever resolved and the band rendered empty
  on every fresh deserialize, in every edition. The paragraph was the row's only occupant, so
  the row goes with it rather than leaving an empty band under a live heading. Wiring display
  groups to a customer data model is a re-skin step, not something the shipped PDP asserts.
  `templates.manifest.yml` drops the now-unreferenced
  `Swift-v2_ProductFieldDisplayGroupsAccordion` entry.
- **The CSR customer-center subtree is gated, not deny-listed.** `Customer center/CSR/page.yml`
  denied three named groups (Account Admin, Customers, Anonymous) and granted the CSR group,
  with no `AuthenticatedFrontend` entry, while the parent `Customer center` grants
  `AuthenticatedFrontend` read. A signed-in user in none of the denied groups matched no rule,
  inherited the blanket read, and could open `/csr/accounts` and see another company's account
  grid. Deny-listing named groups does not gate a page. The CSR page now carries an explicit
  `AuthenticatedFrontend -> none` alongside its `CSR -> all` grant, and the four CSR-only child
  pages (`Accounts`, `Carts`, `Orders`, `Users`), which previously carried no permission block
  at all, carry the same explicit pair instead of inheriting.
- **The two related-product service pages have a renderer.** `Service Pages/Related products list`
  (tag `RelatedProductsListService`) and `Service Pages/Related products slider_grid` (tag
  `ProductSliderService`) shipped as bare `page.yml` records with zero grid rows and zero
  paragraphs, so the POST `swift.PageUpdater` sends them returned HTTP 200 and 0 bytes and every
  `Swift-v2_ProductComponentSlider` on the site painted nothing, including the stock "Others also
  bought" slider. Each page now carries a `1Column` grid row and one `Swift-v2_App` paragraph
  running `eCom_ProductCatalog` against
  `/Files/System/Repositories/ProductsFrontend/Products.query`, with `ProductListTemplate` set to
  the template the injector expects: `ProductSlider.cshtml` on the slider page (it dispatches on
  the `ProductListPartial` request parameter to `ProductSliderComponent` / `ProductGridComponent`)
  and `RelatedProductsList.cshtml` on the list page. Both pages also gain
  `layout: Swift-v2_PageClean.cshtml`, matching the sibling service pages that already work and
  matching the `LayoutTemplate` the injector posts. `FacetGroups` and `QueryConditions` are left
  empty so the posted `SourceType` / `MainProductId` / `ProductVariantId` / `isVariant`
  parameters govern the result; `PageSize` is 30, the service-page ceiling a consuming
  paragraph's own count overrides. New ids follow the layer convention: fresh GUIDs,
  `sourceParagraphId` 90004 / 90005 in the reserved 90000+ band, item-instance ids 100700-100703
  above the base contract's `intIdentityFloor`.
- **The layer ships a `files/` overlay: the 32 design templates Swift added between v2.3.0 and
  v2.4.0.** surface-swift shipped 128 Swift v2.4.0 item-type XMLs, four of them
  `Swift-v2_Dashboard_{Chart,List,Number,Product}`, and no design templates whatsoever, so a host
  whose Swift design package is v2.3-vintage resolved no template for the four Dashboard item
  types and rendered the v2.4 sign-in user picker, the customer-center Favorites set and the post
  pagination as missing regions behind an HTTP 200. The overlay is the exact v2.3.0 -> v2.4.0
  added-file set, computed by diffing the two tags' `Files/Templates/Designs/Swift-v2/` trees and
  fetched blob by blob from `v2.4.0`, each one verified by recomputing its git blob SHA-1 from
  the bytes and matching it to the tag's tree entry. Declared path by path in `layer.json`
  `files[]`, the convention `theme-default` already uses. Nothing under `Custom/` is touched, so
  the theme layer's disk footprint stays disjoint.

  Known gap: 66 further templates changed content between v2.3.0 and v2.4.0 and are **not**
  overlaid. A v2.3-vintage host keeps its older copies of those. The layer ships only what was
  added, because a missing template is the failure this closes and overwriting a template a
  customer may have edited is not something this layer has a mandate to do.

## 1.4.0

Fresh-deserialize presentability pass. Everything below was visible to a prospect on a
clean composition of this surface, and all of it lived in the layer source.

- **Swift eco-lorem removed from item-type defaults.** Ten of the most-used item types
  (`Text`, `Poster`, `VideoPoster`, `TextAndImage`, `Card`, `Feature`, `Blockquote`,
  `Accordion_Item`, `Slider_Item`, `Logo`) carried Swift's upstream nature/eco demo copy
  in their field `defaultValue` attributes, so every paragraph a demo builder created
  arrived pre-filled with it — and it returned after every re-save. Prose and branding
  defaults blanked (`Logo.LogoName` shipped the literal string "Swift"); generic
  scaffolding defaults kept (button labels, `Poster.Height`, `Logo.LogoWidth`).
- **Home `grid-row-6` authored.** Three side-by-side `Swift-v2_Feature` paragraphs
  ("Bulk ordering made easy" / "Competitive wholesale pricing" / "Dedicated account
  support") all carried the verbatim `Feature` default body, so three different B2B
  promises were each explained by the same sentence about caring for the planet.
- **Footer policy links are page references.** `PrivacyPolicyLink` /
  `CookiePolicyLink` were literal `/swift-2/...` paths while `AreaUrlName` shipped
  empty, so the segment was host-derived and both links 404 wherever culture drives the
  prefix. Now `Default.aspx?ID=224` / `Default.aspx?ID=232`, the link form the rest of
  the surface already uses. `AreaUrlName` is pinned to `swift-2` so the segment is
  deterministic on every consumer host — which is what makes the edition's
  `criticalPaths` a claim this layer can keep. (Foundry #439)
- **Desktop header stops overflowing the viewport.** `Desktop Header/grid-row-4` is a
  `2ColumnsFlex` row with `flexibleColumns: "0,0"` — flex-basis 0 on both columns, so
  the mega-menu and the search field both sized to content and neither could shrink.
  Now `"1,0"`. (Foundry #438)
- **Three empty home-page bands removed**, each of which sat under a live heading: the
  "Our products" slider (`Items: 323`), the "Latest travel guides" post list plus its
  button, and the "Frequently asked questions" accordion (`Accordion_Items: 324`). No
  `Slider_Item` / `Accordion_Item` child rows exist in any layer and none can be
  authored here — the serializer's fragment manifests carry only `Content` and
  `SqlTable` provider entries, and no layer ships a serialized ItemList table.
- **PDP "Similar styles" band removed.** Its `ProductComponentSlider` used
  `RelationType: "most-sold"`, which is empty on a host with no order history, and an
  empty relation makes the component render its whole source page inline. Its heading
  ("Similar styles") also disagreed with its own title ("Others also bought").
- **Alt text authored** on all six content-bearing image paragraphs. The surface
  previously shipped `AltText` set on zero paragraphs.
- **Category description copy is no longer hidden.** `Shop/Product List/grid-row-2`
  shipped `HideGroupDescription: true`, so group merchandising copy rendered nowhere
  site-wide; the sibling instance under `Product Components` already shipped `false`.

- **Every demo-facing string is now a function-descriptive placeholder.** The surface
  shipped a full B2B-distributor storyline (hero headline, feature copy, vanity stats,
  About-page mission and values, Contact copy, employee intro) plus leftover
  mountain-bike editorial in the mega-menu ("Lost Lake starts at its namesake
  trailhead", "the classic Downieville downhill route", two Merida press photos), the
  literal word "Swift" as the header/footer wordmark, and a "DynamicWeb Inc." copyright
  line. All of it is replaced with `Placeholder — <function>` copy naming the slot it
  fills, e.g. `Placeholder — hero headline (customer value proposition)`. The literal
  word `Placeholder` is deliberate: it is the machine-detectable marker a design gate
  scans for (`/placeholder/i`), so anything left un-replaced at build time fails
  loudly instead of shipping. 143 field writes across 58 files.
- **`Page presets/` neutralized too - it is the reinfection vector.** The Home preset is
  a full mirror of the Home page, so a builder cloning it re-creates every string the
  live page just had removed. Same failure class as the item-type `defaultValue`s above:
  fix the live instance only and the copy walks straight back in.
- **Image references that resolve nowhere are blanked** rather than left as broken
  `<img>`: `environment-2.jpg` (the home hero), `details-8.jpg`, both Merida press
  photos and `video-1.mp4` on the About page ship in no layer `files/` payload and are
  absent from the gate host too. Alt text carries the slot description.
- **PDP spec accordion display groups pruned.** `FieldDisplayGroups` listed `Engine`,
  `Battery`, `Equipment`, `Bike_spec`, `Clothing_spec` and `Short_clothes_info` - a bike
  and apparel data model. Reduced to the two generic names, `MainFeatures` and
  `All_specs`. (No layer in the distribution ships an `EcomFieldDisplayGroup` table, so
  none of the eight ever resolved; a customer data model has to supply them.)

Minor bump: item-type XMLs change and shipped rows are removed, but no page, item type
or field is added or renamed, and no consumer-facing id moves. Both fragment manifests'
`files` lists are updated in lockstep with the removals. Deep deserialize proof
(row-count parity, strict-mode) runs in the Foundry gate — see the PR body.

## 1.3.0

Newsletter-email shells fix (P18 B2B email-pack fold, marine-demo evidence 2026-07-18).
The Swift 2.4 serialization shipped the OOTB newsletter-email page SHELLS with no body
(page.yml only) — near-useless on a fresh deserialize. This authors generic-Swift bodies
for the two OOTB shells so demos start from designed emails:

- **`Swift - Newsletter - Announcement Email`** (Dark) — 5 `1ColumnEmail` rows:
  Header / Heading / Article / Button / Footer, brand-neutral announcement copy.
- **`Swift - Newsletter - Sale Email`** (Light) — 6 `1ColumnEmail` rows: Header / Heading /
  Article / **Product Catalog** / Button / Footer. The product rail references the real
  sample-data catalog SKUs (`FIXT0002/0004/0006/0010`), `Layout: "2"` (numeric-string column
  count — a non-numeric value crashes the template with DivideByZero), `HideProductPrice: False`
  (a Sale shows prices). `EmailButton` link targets left blank (Swift page ids are assigned at
  deserialize and are not stable to hardcode).

Data-only serialized content in the `merge/_content` tree, registered in `merge-manifest.json`;
new row/paragraph ids are fresh GUIDs with `sourceParagraphId: 0`, item-instance `fields.Id` in
the reserved `100600+` band (base-contract `intIdentityFloor`). `templates.manifest.yml` updated
to reference the new `Swift-v2_Email*` item types + `1ColumnEmail` rows. Item-type XMLs unchanged.
Minor bump — additive content only. Deep deserialize proof (row-count parity, strict-mode) runs
in the Foundry gate — see the PR body.

## 1.2.1

Raw page-id link hygiene (runtime E2E deserialize sweep, DW 10.27.6, risewell-e2e). A sweep
of the merge/replace trees for raw page-id link references (`Default.aspx?ID=<n>`, page
`shortCut`, and bare page-reference item fields) found every such link resolves to an
in-tree page **except one casing outlier**:

- **`About us` page shortcut** (`Navigation/Footer Navigation/About the shop/About us`):
  `"shortCut": "Default.aspx?Id=165"` → `"Default.aspx?ID=165"`. Every other link in the
  surface uses the canonical `ID=` casing; the lowercase `Id=` risked being skipped by the
  serializer's case-sensitive page-id remap, leaving a raw source id on the target. 165 is
  the in-tree `About` page (sourcePageId 165), so the target is unambiguous.

Data-only, one serialized-content line changed; item-type XMLs and the rest of the merge
tree unchanged. Patch bump. Deep deserialize proof (strict-mode, row-count parity) runs in
the Foundry gate — see the PR body.

## 1.2.0

Multi-language reshape (RUN-SWIFT-MULTILANGUAGE, P3 — Foundry plan). Drops the Dutch
content leg now that nld is removed from the Distribution shop languages (base 3.1.0):

- **Removes the `Swift 2 Nederlands` (area 27) content area** and its feature coupling —
  the entire NL `replace/_content` mirror and its manifest entry. The Distribution now ships
  the single `Swift 2` (en-US, area 3) content area.
- Composes on base 3.1.0 (en-US sole shop default). Data-only serialized content; deep
  deserialize proof (row-count parity, strict-mode) runs in the Foundry gate — see the PR body.

Minor bump — content-area removal, item-type XMLs + merge tree unchanged.

## 1.1.0

Theme fresh-pass fold-in — product-page composition (marine-demo evidence, 2026-07-18).
Ships the two product-description partials that the enriched catalog already carries but
nothing rendered:

- **`Swift-v2_ProductShortDescription`** added to the buy panel (`Product Components/
  Product Info (right side)`), directly under the product title. Renders the product teaser
  under the header, above price.
- **`Swift-v2_ProductLongDescription`** added as a full-width **"Overview"** section on the
  `Shop/Product Details` page (new 1-column row at `sortOrder 3`, between the media/buy-panel
  row and the "Similar products" row; the trailing rows shift down one; title `Overview`,
  `TitleFontSize: h4`, `TextReadability: max-width-on`).

Scoped to the `Swift 2` (en-US) content area only — the `Swift 2 Nederlands` (area 27)
mirror is intentionally omitted because that area is being deleted by the parallel
multi-language change (nld dropped from the Distribution). Data-only serialized content
(`replace/_content/**`), registered in `replace-manifest.json`; new paragraph/row ids are
fresh GUIDs, `sourceParagraphId` in a reserved 90000+ band. Deep deserialize proof
(row-count parity, strict-mode) runs in the Foundry gate — see the PR body.

## 1.0.1

Learnings triage fix (RUN-TRIAGE-20260713 in the Foundry):

- **LRN-uipass-03:** both areas wired `AreaColorSchemeGroupId: swift` /
  `AreaTypographyId: fonts` / `AreaButtonStyleId: buttons` — style-asset pairs that
  no layer (and no Swift release: `Files/System/Styles/` ships `ColorScheme.config`
  only) provides. `TryGet*Style` fails silently and the storefront renders with
  serif fallbacks. All three ids in both areas (replace AND merge trees) now point
  at `default`, which `theme-default` ships as `ColorSchemes/Buttons/Typography
  default.{json,css}`. Gate assert: after composing an edition with theme-default,
  the main area's three style ids resolve to files under `files/System/Styles/`,
  and the home `<head>` carries the three `Styles/` `<link>`s.
- **Config predicate-mode migration (LRN-base232-03):** `config/swift-content-2.4.json`
  predicate modes migrated `Deploy`→`Replace` (×2) and `Seed`→`Merge` (×9), matching the
  already-migrated base config. Engine `0.9.0-beta`'s `SerializerSettings` query validates
  predicate modes strictly (`ConfigLoader.ValidatePredicates`: only `Replace`/`Merge`) and
  returned HTTP 500 on the retired `Deploy`/`Seed` enums — the harness probes that query
  before deserializing, so the WHOLE surface content-deserialize aborted (no Swift areas
  created). With the modes migrated, the surface deserializes and persists the area.yml
  `properties` (incl. the four style columns) as intended. Output split (`replace/`+`merge/`
  dirs, `deployOutputSubfolder`/`seedOutputSubfolder` keys) unchanged.

## 1.0.0

Born in the Swift 2.4 base split (RUN-SWIFT-24; FOLLOWUP bump plan). The Swift
storefront content surface, extracted from `base` 2.4.1 when the base became
framework-only 3.0.0:

- `replace/_content`: both areas (3 "Swift 2" EN + 27 "Swift 2 Nederlands" NL) — the
  curated, brand-neutral structural trees incl. Customer Center per-role permissions.
- `merge/_content`: the ENTIRE former base merge tree (bootstrap content, both areas).
- `replace/_sql/UrlPath`: the friendly-URL redirect row — decision + rationale in
  `surface.contract-notes.json` and README.md (friendly URLs → pages ⇒ surface-owned).
- `itemtypes/`: 128 `ItemType_Swift-v2_*.xml` definitions from the OFFICIAL Swift
  v2.4.0 design package — the surface is self-contained (gate overlays them itself).
- `config/swift-content-2.4.json`: Site framework + 10 seed content predicates +
  UrlPath + the content-scoped exclude maps.
- `surface.contract-notes.json`: content anchors, per-environment Area exclusions,
  protected Swift item types, navDepth + title rules (moved from base.contract.json).

**Proven on DW 10.28.1-PreRelease** (stable re-prove due when DW 10.28 lands stable
on NuGet). Composed by `editions/swift-demo.json`.
