# Changelog: pipelines/core

## 2.0.0 (2026-12-15)

Requires an immutable release id and a shared journal per target. Records merge progress, blocks ambiguous writes and publishes serialized changes per release. Blank-host delivery pending.

The apps stage checks the Serializer version even with review off. Before staging linked content
or splitting a merge across SQL tables, the content stage requires one verified Serializer
1.1.0-beta or newer. Earlier builds could overwrite an editor's paragraph title or heading during
a new release. Refs #226.

## 1.2.0 (2026-12-10)

Starter content is added once. Refs #216.

A layer's `merge` tree is content a site starts with and its people then own. A merge on a site
somebody works on changed it all the same: it filled what was empty there and created again what
was removed there, so a page switched off on production came back on and a deleted page came back.

- **A merge seeds once.** The record on the host lists the starter documents each delivery
  brought. On a host that has that list, a page, paragraph or row the host has is delivered with
  `ownership.onExisting: keep` and stays exactly as it is; one that an earlier delivery brought and
  that is gone from the host is left out and stays away. Neither is a question. A page a later
  release adds is created once. The unit is the page: a paragraph a release adds to a page the
  host already has is not delivered.
- **The first delivery is the backfill, and it asks.** Without that list the merge fills and adds
  as before, and the review, which now runs the merge dry run too, lists what that could undo: a
  value the merge would fill on a page or row the host has, and a page or row that is missing
  beside others of the release that are there. `keep` leaves it as it is or leaves it out.
- **On a first delivery, what the replace tree adds beside what the host has is a decision too.**
  Without a record a page or row that is not on the host is either new in the release or was
  removed there. It was added without asking, with a count in the list. A page missing with
  everything under it is one decision.
- **Much new starter content on a seeded host is one question** (`merge:seed`): more than 10
  pages or 100 rows the host never received usually means a lost record or another edition.
- **A document both trees carry stays the release's**: it is merged as before, and a `keep` on
  such a page now keeps it in both trees.
- The list words a decision that only adds or fills as such, and no longer says the release changes
  nothing while decisions are open.

- **A number counter keeps rising**: a row with a column the Serializer only ever raises is merged
  as before.

What follows: a release cannot change starter content a host already has. Content a release keeps
owning belongs in a `replace` tree.

Measured on a Swift site as production (2026-12-10), with the released Serializer 1.1.0-beta on it,
four deliveries of base-swift, the last two with the layer feature-b2b-comms added:

- Backfill: a starter page was switched off and another deleted before the first delivery. Its
  review listed both among 10 decisions, and with `keep` both were as left after it.
- After it, a starter page was switched off, another deleted, a third taken out of the sitemap and
  set to not clickable and not searchable with its description emptied, and a heading on it
  emptied. The next review asked about none of them, and after the delivery every one was as
  production had left it. Serializer 1.1.0-beta fills such flags and such a heading without naming
  them; under this rule it is not given the chance.
- A release that adds a feature: the six dealer email pages of feature-b2b-comms, which the site
  did not have, were created by the third delivery without a question. One of them was then
  switched off and another deleted; the fourth delivery left both alone and created nothing.
- A number counter set back to 5 on the site was raised to the release's 3002 again.

A review took 67 to 89 seconds and a whole delivery 171 to 255. The `merge:seed` question is
covered by unit tests only: no site was given more than ten starter pages it never had.

Not covered: the backfill with Serializer 1.1.0-beta and older fills flags of a starter page other
than switched-off, and the fields of a paragraph, without the dry run naming them (see the
README). The pages both trees carry (in the Swift edition four folders of the menu) are still
written by the merge on every delivery.

## 1.1.0 (2026-12-10)

The release review: a delivery no longer overwrites what people changed on the host without asking.

- **A new stage, `review`, before anything is written.** It lists what this release would overwrite
  of the changes made on the host since the last delivery: one entry per page, table, folder or
  setting, with a `keep` or `release` decision each. Open decisions stop a delivery to production
  (`-Review auto`, the default); on test and acceptance they are reported. The list is
  `release-review.md` in the work folder and, in Azure Pipelines, on the run's summary page.
- **Decisions are a file in the solution repository**, `release-decisions.json`: `keep` leaves what
  is on the host and stands for later releases, `release` takes the release's version for the
  difference it was made for. Each names who decided and why. A kept page or row is delivered with
  `ownership.onExisting: keep`; a row or page the host removed and a decision keeps removed is left
  out of the delivery; a kept setting or file is not written.
- **Every delivery leaves a record on the host** (`/Files/System/Truvio/Deploy`): the replace tree it
  delivered, the settings it applied, the hash of each file it sent and what the Serializer still
  reports as different right after the delivery. The next review compares with it.
- **Files the release did not change are not sent again.** An edit made on the host to a shipped
  file stays until the release changes that file, and then the review asks. `-ResendFiles` sends
  everything.
- **The apps stage installs the pinned Serializer on a host that runs one older than 1.1.0-beta**
  when the review is on: an older one reports differences that are not there and cannot keep a
  document.
- **A website the host already has is one decision** (`website:<id>`): every delivery writes its
  name and settings and the Serializer's dry run does not report them.
- **A keep that cannot be carried out stops the run**, whatever the policy: a kept row the review
  found no document for would otherwise be overwritten.
- **The verify stage warns, and does not fail, on the address of a page a decision keeps**: a page
  renamed on the host has another address there than the edition names.
- `-Review off` gives the behaviour of 1.0.0: no review, no record, everything overwritten.

Measured on two Swift sites built for the test (Dynamicweb 10.30, Azure DevOps, a self-hosted
agent), a staging and a production one, with a production site its people had worked on between
releases (products, prices, customers, orders, exchange rates, shipping and payment methods, VAT,
order states, redirects, pages, templates, settings; 43 edits, then two more waves):

- 1.0.0 delivered a release onto that site green and undid 23 of the 43 edits. The 20 it left were
  the site's own data: products, prices, stock, customers, orders, discounts and what was made
  there.
- 1.1.0, first delivery (no record on the host): the review stage stopped the run before the
  approval with 2 settings, then 5 folders of files (all 1,486 files of the release compared with
  the host in 66 seconds), and the delivery's own review, after it had upgraded the Serializer
  from 1.0.8-beta, with 17 pages, tables and the website: 24 decisions for 220 differences. With
  15 kept and 9 released the delivery went through, and a comparison of the whole database and
  every file before and after showed each kept place as it was and each released place as the
  release has it, with one exception that is fixed here (a kept row whose key columns the
  Serializer joins in another order than the table description lists them).
- 1.1.0, second delivery (a record on the host, a release with two feature layers, a second wave
  of edits): 7 decisions, each classed as changed on the host, changed on both sides or removed on
  the host. Four of the nine edits needed none: standing keeps covered them. After the delivery
  every edit of the wave was as its people left it and the release's own additions had arrived.
- Unchanged files are no longer sent: the file stage of an unchanged release took 10 seconds where
  1.0.0 took 120.

Not covered: a row the Serializer reports as different after every delivery (currencies and one
redirect in the Swift edition) cannot be compared; each such table is one decision, taken once,
instead of a silent overwrite. The Serializer names a changed row but not its columns. The first
delivery through this version has no record: it cannot tell who changed what, lists every
difference once, and cannot tell a row removed on the host from a new one (it is added, and the
review says so). A keep covers its whole page, table or folder, and later changes there. Pages of
a merge unit are not reviewed, and a page of one that was switched off on the host is switched on
again: the Serializer's merge fills a flag that is false as if it were not set (measured on two
pages in the last run; Serializer issue 79, Distribution issue 216).
## 1.0.0 (2026-11-27)

The first release. `Deploy-Edition.ps1` delivers an edition, and a solution repository on top of it,
onto a Dynamicweb 10 host reached by address and Admin API key: plan, probe, apps, host files, layer
and solution files, settings, database configuration, indexes, verification.

Measured on blank Dynamicweb 10.30.8 hosts (stock setup wizard, Swift files removed, no Serializer),
restarted by command:

- `base-only`, the PIM-only composition: Serializer 1.0.8-beta installed, the back-office product
  repository pushed, 740 rows created across 23 replace entries and 6 updated in the merge entry,
  the product index built on both instances. The eleven row counts the edition declares read back
  from the database as declared. A second run created nothing and passed.
- `base-only` with `examples/pim-solution`: the solution's index file, its setting (read back) and
  its four completeness rules arrived, in that order.

- `swift-demo`, the storefront with sample data: 1,455 Swift release files and the layers' 494
  files pushed, 1,066 rows and documents created in the replace pass and 2,514 in the merge pass
  with none failed, the three sample personas given a password, three product indexes built. The
  database read back 97 products, 21 groups and 96 countries, as the edition declares; the five
  critical paths answered 200 and the shop page listed products.

Fixed before the release, found by the first Azure DevOps run (2026-12-09, `pipelines/azure`):
the content stage restarts a storefront host once after its deserialize, unless setting the persona
passwords already did. Without `DW_PERSONA_PASSWORD` the pages the deserialize created were not
routable until the next start, and `/en-us/home` answered 404 at verify. The 2026-11-27 measurement
had set the passwords, so it restarted for them. A PIM-only composition is unchanged. Proven on a
fresh host by the Swift example in Azure DevOps (`swift-demo`, critical paths 200).

Not measured in this release: a restart through the Dynamicweb Cloud control file, and a delivery
from a Linux agent (the plan and the composition are unit-tested on Linux).
