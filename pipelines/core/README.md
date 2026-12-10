# core: the deploy script

`Deploy-Edition.ps1` delivers a Distribution edition, and optionally a solution repository on top of
it, onto a Dynamicweb 10 host reached by its address and an Admin API key. `DeployCore.psm1` holds
its functions. PowerShell 7.2 or newer; nothing else is installed or downloaded except the Swift
release files and the Serializer package the base contract names.

The model, the layout of a solution repository and the order of a run are in
[../README.md](../README.md). This page is the reference of the script.

## Use

```powershell
# The key: an environment variable, or a file. There is no parameter that takes the key itself.
$env:DW_API_KEY = (Get-Content C:\keys\acme-test.dw-apikey -Raw).Trim()

# PIM only, onto a blank host.
pwsh pipelines/core/Deploy-Edition.ps1 -HostUrl https://acme-test.example.com -Edition base-only

# The same with the solution's own configuration, files and settings on top.
pwsh pipelines/core/Deploy-Edition.ps1 -HostUrl https://acme-test.example.com -Edition base-only -SolutionRoot C:\src\acme

# What would be delivered; nothing is sent.
pwsh pipelines/core/Deploy-Edition.ps1 -HostUrl https://acme-test.example.com -Edition base-only -Stage plan
```

The key is created in the admin under Settings > System > Developer > Api Keys. It is held in
memory, sent as a bearer header and never written to a log, the report or a URL.

## Parameters

| Parameter | Meaning |
|---|---|
| `-HostUrl` | The host's address, `https://...`, without a path. |
| `-Edition` | An edition under `editions/`. Default `base-only`, the PIM-only composition. |
| `-Environment` | `test` (default), `acceptance` or `production`. Decides whether demo data may be delivered. |
| `-SolutionRoot` | A solution repository in the layout of [../README.md](../README.md). |
| `-ExtraLayer` | Layer folders from outside the Distribution, delivered after the edition's layers. |
| `-ApiKeyFile` | A file holding the key. Without it the key is read from `DW_API_KEY`. |
| `-Stage` | `all` (default) or any of `plan`, `probe`, `apps`, `review`, `hostfiles`, `layerfiles`, `settings`, `content`, `index`, `verify`. |
| `-Review` | `auto` (default), `gate`, `report` or `off`: the release review, below. |
| `-DecisionsFile` | The decisions the review reads. Default `release-decisions.json` in `-SolutionRoot`. |
| `-ResendFiles` | Send every file again, also the ones the release did not change since the last delivery. |
| `-HostFiles` | `auto` (default), `full`, `repositories` or `none`: how much of the Swift release is pushed. `auto` is `full` for an edition with a surface or a theme and `repositories` otherwise. |
| `-Restart` | `control-file` (default), `command` or `none`. See below. |
| `-RestartCommand` | A PowerShell command line that recycles the application, for `-Restart command`. |
| `-AreaId` | The website the edition's content area lands on. Default 1, the website the stock setup wizard creates. |
| `-WorkDir` | Downloads, the composition, logs and reports. Default `.deploy` under the current directory. |
| `-RunName` | Names this invocation's report and log folder, for a pipeline that runs the stages as separate steps. |
| `-DryRun` | Plan, probe and compose only. Nothing that changes the host is sent. |
| `-NonStrict` | Deserialize with strict mode off. An exception to name in the run's record. |

Environment variables: `DW_API_KEY` (the key) and, on a test environment, `DW_PERSONA_PASSWORD`
(the password the sample personas get; without it they have none and the report says so).

## The release review

People work on a host between two releases. A delivery overwrites what the release owns: every
page and row of the replace tree, every setting it applies, every file it ships. The review finds
the places where that would undo a change made on the host, before anything is written, and asks
about each place once.

How it knows:

- Every delivery leaves a record on the host, in `/Files/System/Truvio/Deploy`: the replace tree it
  delivered, the value it gave each setting, and the hash of every file it sent.
- The review runs the Serializer's dry run twice, once with the recorded tree (what the host
  changed since) and once with the new release (what this delivery would write), reads each setting
  the delivery applies, and reads back the files the release changed.
- A page, row, setting or file the host changed and the release would write is a decision. One the
  release alone changed is an update and needs none. Whatever exists only on the host (products,
  prices, customers, orders, pages and rows people added) is not part of a release and is never
  touched.

What a person gets: `release-review.md` in `-WorkDir` (in Azure Pipelines also on the run's summary
page), with one entry per page, table, folder or setting, never one per row or field:

```text
### 2. Shipping methods
- Standard ground (SHIP9$$ENU): changed here since the last delivery; the release would put its own version back
- Express (SHIP11$$ENU): changed here and changed in this release
Decide: keep (what is on this host stays; the rest of the release is still delivered) or release (the release's version replaces it).
Id table:EcomShippings, fingerprint a30b1b8ad5
```

The answer goes into `release-decisions.json` in the solution repository, so it is reviewed and
versioned like the release itself:

```json
{ "decisions": [
  { "environment": "production", "id": "table:EcomShippings", "decision": "keep", "by": "Ann de Vries", "why": "Customer service owns the shipping names" },
  { "environment": "production", "id": "page:Shopping cart / Cart", "decision": "release", "fingerprint": "2247fb46f4", "by": "Ann de Vries", "why": "The release has the agreed menu text" }
] }
```

- `keep`: what is on the host stays, in this delivery and in later ones, until the entry is taken
  out. The rest of the release is delivered. An id that ends in `*` keeps a family
  (`page:Customer center*`).
- `release`: the release's version replaces the host's. It needs the fingerprint the review printed
  and covers that difference only; a later change in the same place asks again.
- Every entry names who decided and why. An entry without them, or a `release` without a
  fingerprint, stops the run.

| `-Review` | Open decisions |
|---|---|
| `auto` | stop a delivery to `production`; are reported as warnings on `test` and `acceptance` |
| `gate` | stop the run on every environment |
| `report` | never stop the run |
| `off` | no review and no record: a run behaves as version 1.0.0 did and overwrites without listing |

A stopped run has changed nothing on the site: it uploaded the Serializer's configuration and the
trees to compare, and ran dry runs.

Files follow the same rule without a question where none is needed: a file the release did not
change since the last delivery is not sent again, so an edit made to it on the host stays, and only
files the release changed are compared with the host.

### Starter content is added once

A layer delivers content in one of two ways. What it delivers in `replace` mode is the release's:
every delivery writes it, and the review above asks before that undoes a change made on the host.
What it delivers in `merge` mode is starter content: pages, texts and rows a site starts with and
its people then own.

A merge on a site somebody works on changes it all the same. It fills what is empty there, so a
heading that was emptied on purpose comes back, and it creates again what was removed there. So a
merge seeds once:

- **The first delivery is the backfill.** The merge adds what the host lacks and fills what is
  empty on what it has. The review asks where that could undo something a person did: a value it
  would fill on a page or row the host has, and a page or row that is missing beside others of the
  release that are there.
- **Every delivery after it only adds what the host never received.** The record on the host lists
  the starter documents each delivery brought. From then on a page, paragraph or row the host has
  is delivered with `onExisting: keep` and stays exactly as it is, one that an earlier delivery
  brought and that is gone from the host is left out of the delivery and stays away, and neither
  is a question. A page a later release adds, for a new feature, is created once and listed from
  then on.
- **The unit is the page.** A page that was delivered before belongs to the host whole: a
  paragraph or row a later release adds to it is not delivered.
- **Much new starter content on a seeded host is one question** (`merge:seed`): more than 10 pages
  or 100 rows the host never received. A release that adds a feature brings a few; that many
  usually means the record is gone or another edition is being delivered. `release` adds them,
  `keep` leaves them all out.
- **A document both trees carry is the release's.** The replace tree writes it on every delivery
  and the merge fills it after, as before; the review of the replace tree covers it, and a `keep`
  on such a page keeps it in both trees.

- **A counter keeps rising.** A row with a column the Serializer only ever raises (number
  counters) is merged as before: a counter is not something a person sets lower, and a release
  that ships higher numbers has to be able to raise it.

What follows from it: a release cannot improve a starter text or add a field value on a page a
host already has. Content a release has to keep owning belongs in a `replace` tree. The rule needs the review (`-Review off` merges as 1.0.0 did)
and a host that carries a record written by 1.2.0 or later; a record written by 1.1.0 lists no
starter documents, so the first delivery through 1.2.0 is the backfill for them.

Limits, each named in the review itself when it applies:

- The first delivery through this version has no record, so it cannot tell a change made on the
  host from a difference the release brings. It lists every difference once, and on `production`
  each needs a decision like any other. A delivery that stops on open decisions compares every
  file of the release with the host that one time; afterwards only the files a release changed.
  A page or row the host does not have, beside pages or rows of the release that it does have, may
  be new in the release or may have been removed on the host. That first time it is a decision
  too: `keep` leaves it out of the delivery, `release` adds it. A page that is missing with
  everything under it is one decision. Where the host holds nothing of the release yet (a table
  without one of its rows, a website without one of its pages) nothing can have been removed, and
  the release adds what it brings without asking.
- The review of pages and rows needs Truvio.Commerce.Serializer 1.1.0-beta or later on the host: an
  older one reports differences that are not there and does not know the header that keeps a
  document. The apps stage installs the version the edition pins on a host that runs an older one;
  until then pages and rows are not reviewed, and the review says so. A review that runs before
  the apps stage (the review stage of the Azure template) covers settings and files on such a host;
  the delivery's own review, after the apps stage, covers the rest before anything is written.
- Every delivery writes the name and the settings of the website it lands on (language, currency,
  shop, layout, master settings), and the Serializer's dry run does not report them. So the review
  asks one decision for a website the host already has (`website:1`): `keep` leaves its name and
  settings as they are on the host, in this delivery and later ones.
- On the backfill, what the merge dry run names depends on the Serializer on the host. Through
  1.1.0-beta it counts a page that is switched off as empty and says so, which makes a
  switched-off page a decision; it fills other flags of a page (hidden, in the sitemap, clickable,
  searchable) and the fields of a paragraph without naming them, so the backfill fills those
  unseen. From the version after 1.1.0-beta a flag or a number is never filled and the dry run
  names every text it would fill. After the backfill none of this applies: nothing is filled.
- The Serializer names a changed row but not its columns, so the review can say which shipping
  method differs, not which field.
- Rows the Serializer reports as different right after writing them (in the Swift edition:
  currencies, one redirect) cannot be compared, so a change made to them on the host would go
  unseen. Each such table is one decision, taken once: `keep` leaves its rows on the host alone,
  `release` lets the release write them.

## Restarts

Item types, repositories and settings are read when the application starts, so a run restarts the
host after it pushed files that need it and after it changed a setting.

| `-Restart` | How | For |
|---|---|---|
| `control-file` | Uploads `recycle.txt` into `System/CloudHosting`. The restart counts only when the platform consumed the file; a file that is still there after three minutes is reported as a restart owed, and the run stops. | Dynamicweb Cloud |
| `command` | Runs `-RestartCommand` on the machine the script runs on. | An IIS server (`appcmd recycle apppool`), an Azure App Service (`az webapp restart`) |
| `none` | Never restarts. A step that needs one reports it as owed and the run stops; restart the application and run again. | A host only its operator may restart |

## What a run leaves behind

`release-review.md` and `release-review.json` in `-WorkDir` when the review ran, and on the host the
record of the delivery in `/Files/System/Truvio/Deploy` (`delivered.json`, `delivered-replace.zip`).

`deploy-report.json` in `-WorkDir`: the facts of the run (host, edition, layers with versions, the
Distribution commit, the Dynamicweb version) and one row per step with `PASS`, `FAIL`, `OWED`,
`SKIP` or `WARN` and what was read back. `logs/` holds the host's answer to every request. The
script exits 1 when a row reads `FAIL` or `OWED`.

A status code is never taken as the evidence: an upload counts when the host lists every file of
the batch, a setting when it reads back, a deserialize when it reports no failure and no escalated
warning, an index when a build stamped after the request reports success.

## Tests

`tests/DeployCore.Tests.ps1` (Pester) resolves the plan of the editions, composes them into one
tree per mode and exercises the solution layout and its refusals. `tests/DeployReview.Tests.ps1`
covers the review: the Serializer's dry-run log as findings, the grouping into decisions, the
decisions file, the list a person reads and the upload that leaves unchanged files alone. Neither
needs a host; both run in the repository's validation workflow on Linux. The delivery itself is proven against a live host.
