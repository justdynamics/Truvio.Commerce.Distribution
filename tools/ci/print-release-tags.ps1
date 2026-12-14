<#
.SYNOPSIS
Release-tag manifest for the Distribution: the annotated provenance tags that pin each proven
layer/edition to the gate run + Swift version it was proven against.

Under the consumption contract D-CONSUME (a): consumers pin origin/main (main IS the version);
annotated tags are PROVENANCE-ONLY audit history, cut AUTOMATICALLY by CI on merge to main — not
a re-consumable frozen pin, never cut by hand.

Two modes:
  * default (PRINT)   — prints the `git tag -a` commands to stdout; executes nothing. Local
                        inspection / dry-run. Preserves the historical print-don't-run behaviour.
  * -Execute (CI)     — the actuator. Idempotently creates any MISSING annotated tag at the
                        current HEAD (main tip) and pushes it. Existing tags are left untouched
                        (safe to run on every push to main). This is what .github/workflows/
                        release-tags.yml runs post-merge.

Pipeline items (pipelines/<name>/pipeline.json) get pipelines/<name>/<semver>: deploy tooling released
from main, annotated with the proof state the item states for itself, and never a gate attestation.

Tag scheme: layers/<name>/<semver> and editions/<name>/<semver>, annotated with the gate run id
+ swiftVersion. Both the gate run id and the Swift/DW versions are READ FROM
layers/INDEX.json `gateProven` (Distribution #77) - never re-typed here. An edition absent from
gateProven.editions is unproven and gets no tag; a layer no attested edition composes gets none
either. Layer tags use the layer.json version; edition tags use the per-edition release
version (bumped when the edition FILE changed this release).

Proof key (owner ruling 2026-09-23, "proof rides with delivery"): a layer is tagged ONLY when its
tree hash here (tools/ci/Get-LayerTreeHash.ps1, layer-tree/v1) equals the hash its proving run
recorded in gateProven.proofs.<edition>.provenTree. Otherwise it is listed under "Not tagged here"
with the reason "tree differs from proving run <run>". An edition whose proof carries a layer that
no longer matches is not tagged either. An edition with no proof yet (legacy, stamped before the
key) keeps the pre-key rule, with a notice, until the next restamp fills its provenTree.

Bacpac release assets (Foundry #1422): layers/INDEX.json `bacpacs` registers the blank database
(tag databases/blank/<DW version>) and per-edition databases (on the edition tag). The blank tag is
cut here like any other provenance tag, only while its dwVersion equals gateProven.dw.version. For
every registered bacpac whose tag this manifest carries, -Execute then publishes the GitHub Release:
the Foundry has uploaded the file to a DRAFT release on that tag (tools/bacpac/Publish-BacpacDraft.ps1);
this script downloads the draft's asset, compares its sha256 with INDEX.json and only then publishes
the draft (tools/ci/Bacpac.ps1 Publish-BacpacRelease). A missing draft or a sha256 mismatch fails the
run after the tags are pushed, and leaves the release unpublished; re-run the workflow once fixed.
The print mode lists each release asset under its tag.

Release notes (Foundry #1604, owner ruling distribution-release-notes-1604; tools/ci/ReleaseNotes.ps1):
every bacpac release published from here carries a generated "What changed" section (DW version,
layer pins with their CHANGELOG entries, component versions, merged pull requests and what a consumer
must do, all against the previous release of the same line), a "Provenance" section, and the same
content as the release-notes.json asset (layers/release-notes.schema.json). The print mode prints the
notes -Execute would attach; -Execute writes the body and uploads the asset in the step that publishes
the draft, and leaves the draft unpublished when the notes cannot be generated. A published release
without release-notes.json (the four published before the rule, backfilled 2026-11-12) gains the
asset and the body; its bacpac asset, tag, title and draft state are not touched.

Usage:
  pwsh tools/ci/print-release-tags.ps1              # print the manifest and the release notes (executes nothing)
  pwsh tools/ci/print-release-tags.ps1 -ShowReleaseNotesJson   # ... and each release-notes.json
  pwsh tools/ci/print-release-tags.ps1 -IncludePublishedNotes  # ... also for the releases published before the rule
  pwsh tools/ci/print-release-tags.ps1 -CheckReleases  # dry run + verify each bacpac draft's sha256 (gh auth);
                                                       # prints the notes of the releases not published yet
  pwsh tools/ci/print-release-tags.ps1 -Execute     # CI actuator: cut + push missing tags
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path,
    [switch]$Execute,
    # Dry run only: also download each draft asset and compare its sha256 (needs gh auth); publishes nothing.
    [switch]$CheckReleases,
    # Dry run only: also print the release-notes.json each release would carry.
    [switch]$ShowReleaseNotesJson,
    # Dry run only: also print the notes of releases that -Execute leaves as they are (published before the
    # release-notes rule, or already published when -CheckReleases can see that).
    [switch]$IncludePublishedNotes,
    [string]$Repo = $(if ($env:GITHUB_REPOSITORY) { $env:GITHUB_REPOSITORY } else { 'justdynamics/Truvio.Commerce.Distribution' })
)
$ErrorActionPreference = 'Stop'

# --- Provenance comes from layers/INDEX.json, never from a literal here (Distribution #77).
# A tag message is an ATTESTATION: the Swift release, the DW milestone and the gate run a
# layer or edition was proven on. Every one of those is already recorded, by the Foundry
# publish flow, in layers/INDEX.json `gateProven` — the file CONTRIBUTING.md names as the
# single source of truth and forbids hand-authoring. Re-typing them here produced exactly
# the drift this reads them to end: a hard-coded Swift 2.4.0 and a July run-id table still
# being stamped onto September artifacts.
$indexPath = Join-Path $RepoRoot 'layers\INDEX.json'
if (-not (Test-Path $indexPath)) { throw "layers/INDEX.json missing — release-tag provenance is read from it, never re-typed here (Distribution #77)." }
$index = Get-Content $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
$gp = $index.gateProven
if (-not $gp) { throw "layers/INDEX.json carries no gateProven marker — nothing here is attested, so no provenance tag may be cut." }

$swift = "$($gp.swiftVersion)".Trim()
if ($swift -eq '') { $swift = ("$($gp.swift.tag)".Trim() -replace '^v', '') }
$dw = "$($gp.dw.version)".Trim()
if ($dw -eq '') { $dw = "$($gp.dwPlatformVersion)".Trim() }
$ring = "$($gp.dw.ring)".Trim()
if ($swift -eq '' -or $dw -eq '') { throw "layers/INDEX.json gateProven names no Swift and/or DW version — a tag cannot attest what the index does not record." }

# Proven gate runs: the gateProven.editions MAP, verbatim. An edition appears there only
# once it has PASSed, so an absent edition means unproven and gets no tag — the same rule
# INDEX.json states for itself. This is deliberately not a superset: a tag for an edition
# the current index does not attest would be a fabricated attestation.
$runs = @{}
foreach ($p in @($gp.editions.PSObject.Properties)) { $runs[$p.Name] = "$($p.Value)" }
if ($runs.Count -eq 0) { throw "layers/INDEX.json gateProven.editions is empty — no edition is attested, so no tag may be cut." }

# Per-edition RELEASE version. This one is NOT derivable: it is the edition artifact's own
# semver, bumped when the edition FILE changes, and nothing in INDEX.json records it. It is
# declared once in tools/ci/Bacpac.ps1 (Get-EditionReleaseVersion), which the bacpac register
# check reads too, and an edition absent from the map keeps its existing tag.
. (Join-Path $PSScriptRoot 'Bacpac.ps1')
$editionVersion = Get-EditionReleaseVersion

# Which proven run each LAYER rides: DERIVED from the edition compositions on disk, so a
# layer added to (or dropped from) an edition never needs a second edit here. A layer is
# proven by any attested edition that composes it; when more than one does, the first by
# edition name wins, deterministically. A layer no attested edition composes is reported as
# skipped rather than tagged against someone else's run.
$layerEditions = @{}
foreach ($ef in (Get-ChildItem (Join-Path $RepoRoot 'editions') -File -Filter '*.json' |
                 Where-Object { $_.Name -ne 'edition.schema.json' } | Sort-Object Name)) {
    $spec = Get-Content $ef.FullName -Raw -Encoding utf8 | ConvertFrom-Json
    $en = "$($spec.name)"
    if (-not $runs.ContainsKey($en)) { continue }          # unproven edition proves no layer
    $names = @()
    foreach ($r in @($spec.from) + @($spec.add) + @($spec.surfaces)) {
        if ($r -and "$r" -match '^(?<n>[a-z0-9-]+)@') { $names += $Matches['n'] }
    }
    foreach ($tn in @($spec.themes)) { if ($tn) { $names += "theme-$tn" } }
    # sampleData is a toggle, not a ref: the one sample-data layer IS what it activates.
    if ($spec.sampleData) { $names += 'sample-data' }
    foreach ($n in ($names | Select-Object -Unique)) {
        if (-not $layerEditions.ContainsKey($n)) { $layerEditions[$n] = [System.Collections.Generic.List[string]]::new() }
        $layerEditions[$n].Add($en)
    }
}

# --- The proof key: which proving run delivered THIS tree (tools/ci/ProvenTree.ps1). ------------
. (Join-Path $PSScriptRoot 'ProvenTree.ps1')
$proofStatus = @(Get-ProvenTreeStatus -RepoRoot $RepoRoot -GateProven $gp)
$legacyEditions = @($proofStatus | Where-Object state -eq 'legacy' | ForEach-Object { $_.edition })
$notices = @()
if ($legacyEditions.Count -gt 0) {
    $notices += "gateProven carries no provenTree yet for $($legacyEditions -join ', ') (legacy): those tags keep the pre-key rule until the next restamp fills it."
}

# A layer rides the first composing attested edition (by edition file name) whose provenTree hash
# equals this tree. A proof that records the layer with another tree blocks it. Only when no proof
# records the layer at all does a legacy edition carry it, as before the key.
$layerProof = @{}      # layer -> @{ run; hash }  (hash $null for a legacy tag)
$layerBlocked = @{}    # layer -> reason
foreach ($n in $layerEditions.Keys) {
    $chosen = $null; $legacy = $null; $reasons = @(); $recorded = $false
    foreach ($en in $layerEditions[$n]) {
        if ($legacyEditions -contains $en) { if (-not $legacy) { $legacy = $en }; continue }
        $row = @($proofStatus | Where-Object { $_.edition -eq $en -and $_.layer -eq $n }) | Select-Object -First 1
        if (-not $row) { $reasons += "proving run $($runs[$en]) ($en) recorded no provenTree entry for it"; continue }
        $recorded = $true
        if ($row.state -eq 'match') { $chosen = $row; break }
        $reasons += "tree differs from proving run $($row.runId) ($en, $($row.state): proven $($row.provenVersion) $($row.provenHash), here $($row.currentVersion) $($row.currentHash))"
    }
    if ($chosen)                         { $layerProof[$n] = @{ run = $chosen.runId; hash = $chosen.currentHash } }
    elseif ($legacy -and -not $recorded) { $layerProof[$n] = @{ run = $runs[$legacy]; hash = $null } }
    else                                 { $layerBlocked[$n] = ($reasons -join '; ') }
}

# --- Build the manifest: an ordered list of @{ Tag; Message } entries. ------------------------
$manifest = [System.Collections.Generic.List[object]]::new()
$skipped  = @()

foreach ($d in (Get-ChildItem (Join-Path $RepoRoot 'layers') -Directory | Sort-Object Name)) {
    $lj = Join-Path $d.FullName 'layer.json'
    if (-not (Test-Path $lj)) { continue }
    $m = Get-Content $lj -Raw | ConvertFrom-Json
    if ($layerBlocked.ContainsKey($d.Name)) { $skipped += "layers/$($d.Name)/$($m.version) ($($layerBlocked[$d.Name]))"; continue }
    if (-not $layerProof.ContainsKey($d.Name)) { $skipped += "layers/$($d.Name)/$($m.version) (no gate-proven edition in INDEX.json composes it)"; continue }
    $run = $layerProof[$d.Name].run
    $tree = if ($layerProof[$d.Name].hash) { ", tree $($layerProof[$d.Name].hash)" } else { '' }
    $manifest.Add([pscustomobject]@{
        Tag     = "layers/$($d.Name)/$($m.version)"
        Message = "layer $($d.Name) $($m.version) — proven on Swift $swift / DW $dw$(if ($ring) { " ($ring)" }), gate run $run$tree (provenance read from layers/INDEX.json gateProven)"
    })
}

foreach ($ef in (Get-ChildItem (Join-Path $RepoRoot 'editions') -File -Filter '*.json' | Where-Object { $_.Name -ne 'edition.schema.json' } | Sort-Object Name)) {
    $s = Get-Content $ef.FullName -Raw | ConvertFrom-Json
    $name = "$($s.name)"
    if (-not $runs.ContainsKey($name))           { $skipped += "editions/$name (absent from INDEX.json gateProven.editions - unproven, so no tag)"; continue }
    $run = $runs[$name]
    # The proven release is the record's (gateProven.releases, a projection of the editions record): the tag is
    # that release's, never re-typed. The release version map must agree with it, or nothing is tagged.
    $release = if ($gp.releases -and @($gp.releases.PSObject.Properties.Name) -contains $name) { "$($gp.releases.$name.tag)" } else { '' }
    if ($release) {
        if ($release -notmatch "^editions/$([regex]::Escape($name))/(?<v>[0-9]+\.[0-9]+\.[0-9]+\S*)$") { throw "gateProven.releases.$name.tag '$release' is not editions/$name/<semver>." }
        $ver = $Matches['v']
        $mapVer = if ($editionVersion.ContainsKey($name)) { "$($editionVersion[$name])" } else { '' }
        $mapNum = $null; $relNum = $null
        if ($mapVer -and [version]::TryParse(($mapVer -replace '[-+].*$', ''), [ref]$mapNum) -and
            [version]::TryParse(($ver -replace '[-+].*$', ''), [ref]$relNum) -and $mapNum -gt $relNum) {
            # A raised edition version waits for its proof (#220): the merge that raises it is not yet proven, so
            # the new tag is not cut and the old one stands; the next restamp proves the new release and tags it.
            $skipped += "editions/$name/$mapVer (raised from $ver, not proven yet: the next reprove proves and tags it)"
            continue
        }
        if ($mapVer -and $mapVer -ne $ver) {
            # Said on stdout before the throw: the error rendering differs between Windows and Linux hosts.
            Write-Output "# REFUSED edition ${name}: gateProven.releases names $release, Get-EditionReleaseVersion says $($editionVersion[$name]); no tag is cut on a mismatch."
            throw "edition ${name}: gateProven.releases names $release but tools/ci/Bacpac.ps1 Get-EditionReleaseVersion says $($editionVersion[$name]). Prove that release (the record's proven line) or set the version it proved; no tag is cut on a mismatch."
        }
    } else {
        if (-not $editionVersion.ContainsKey($name)) { $skipped += "editions/$name (file unchanged — existing tag stands)"; continue }
        $ver = $editionVersion[$name]
    }
    # A proven edition is tagged only while every layer its run delivered is still that tree.
    $edRows = @($proofStatus | Where-Object { $_.edition -eq $name -and $_.state -ne 'legacy' })
    $edOff = @($edRows | Where-Object { $_.state -ne 'match' } | ForEach-Object { "$($_.layer) $($_.state)" })
    if ($edOff.Count -gt 0) { $skipped += "editions/$name/$ver (tree differs from proving run ${run}: $($edOff -join ', '))"; continue }
    $tree = if ($edRows.Count -gt 0) { ", provenTree verified ($($edRows.Count) layers)" } else { '' }
    $manifest.Add([pscustomobject]@{
        Tag     = "editions/$name/$ver"
        Message = "edition $name $ver — proven on Swift $swift / DW $dw$(if ($ring) { " ($ring)" }), gate run $run$tree (provenance read from layers/INDEX.json gateProven)"
    })
}

# --- Blank database tag + the bacpac release plan (Foundry #1422). ---------------------------
if ($index.bacpacs -and $index.bacpacs.blank) {
    $b = $index.bacpacs.blank
    if ("$($b.dwVersion)" -eq $dw) {
        $manifest.Add([pscustomobject]@{
            Tag     = "$($b.tag)"
            Message = "blank DW10 database $($b.dwVersion), the database the stock setup wizard creates at DW $dw$(if ($ring) { " ($ring)" }), bacpac $($b.asset) sha256 $($b.sha256), proven by gate run $($b.gateRunId) (provenance read from layers/INDEX.json bacpacs)"
        })
    } else {
        $skipped += "$($b.tag) (bacpacs.blank dwVersion $($b.dwVersion) is not gateProven.dw.version $dw)"
    }
}
$manifestTags = @($manifest | ForEach-Object { $_.Tag })
$releasePlan = @(Get-BacpacReleasePlan -Index $index | Where-Object { $manifestTags -contains $_.Tag })
foreach ($r in @(Get-BacpacReleasePlan -Index $index | Where-Object { $manifestTags -notcontains $_.Tag })) {
    $skipped += "release $($r.Tag) <- $($r.Asset) (held: this manifest does not carry the tag)"
}

# --- Pipeline items (pipelines/<name>/pipeline.json, tools/ci/Pipelines.ps1). ------------------
# Deploy tooling, not content: the tag names the item's version and says in so many words that it is
# no gate attestation. Cut like every other tag: only when missing, at the current main.
. (Join-Path $PSScriptRoot 'Pipelines.ps1')
foreach ($p in @(Get-PipelineReleaseTag -RepoRoot $RepoRoot)) { $manifest.Add($p) }

# --- Emit. -----------------------------------------------------------------------------------
if (-not $Execute) {
    # PRINT mode (default): show the commands, run nothing.
    Write-Host "# === Print-don't-run: annotated provenance tags (D-CONSUME a — cut by CI on merge) ===" -ForegroundColor Cyan
    Write-Host "# Layer tags carry the layer.json version; edition tags are bumped where the file changed."
    Write-Host ""
    foreach ($e in $manifest) { Write-Host "git tag -a '$($e.Tag)' -m '$($e.Message)'" }
    Write-Host ""
    Write-Host "git push origin --tags"
    Write-Host ""
    $checked = @{}
    if ($releasePlan.Count -gt 0) {
        Write-Host "# Release assets (-Execute: download the Foundry's draft asset, verify sha256 against layers/INDEX.json, publish):" -ForegroundColor Cyan
        foreach ($r in $releasePlan) { Write-Host "gh release: '$($r.Tag)' <- $($r.Asset) sha256 $($r.Sha256) ($($r.SizeBytes) bytes) '$($r.Title)'" }
        if ($CheckReleases) {
            foreach ($r in @(Publish-BacpacRelease -Plan $releasePlan -Repo $Repo -VerifyOnly -RepoRoot $RepoRoot)) { $checked[$r.tag] = $r.result; Write-Host "#   [$($r.result)] $($r.tag): $($r.detail)" }
        }
        Write-Host ""
    }
    # The release notes -Execute attaches (body and release-notes.json), printed as they would be published.
    # -IncludePublishedNotes also covers the registered releases this manifest holds.
    $notesRows = if ($IncludePublishedNotes) { @(Get-BacpacReleasePlan -Index $index) } else { $releasePlan }
    if ($notesRows.Count -gt 0) {
        $exemptTags = @(Get-ReleaseNotesExemptTag)
        foreach ($r in $notesRows) {
            $isExempt = $exemptTags -contains $r.Tag
            $isPublished = ($checked -and $checked[$r.Tag] -eq 'present')
            if (($isExempt -or $isPublished) -and -not $IncludePublishedNotes) {
                Write-Host "# Release notes '$($r.Tag)': not printed, $(if ($isExempt) { 'published before the release-notes rule and left as it is' } else { 'already published' }) (-IncludePublishedNotes prints them)."
                continue
            }
            try {
                $n = New-BacpacReleaseNotes -RepoRoot $RepoRoot -Kind $r.Kind -Edition $r.Edition -Entry $r.Entry -Repo $Repo -Lead $r.Notes
                Write-Host "# Release notes '$($r.Tag)' ($(if ($n.PreviousTag) { "against $($n.PreviousTag)" } else { 'first release of its line' })$(if ($isExempt) { '; for reference only, -Execute leaves this release as it is' })): release body" -ForegroundColor Cyan
                Write-Host $n.Markdown
                if ($ShowReleaseNotesJson) {
                    Write-Host "# Release notes '$($r.Tag)': $(Get-ReleaseNotesAssetName) asset" -ForegroundColor Cyan
                    Write-Host $n.Json
                } else {
                    Write-Host "# Release notes '$($r.Tag)': $(Get-ReleaseNotesAssetName) asset, $([System.Text.Encoding]::UTF8.GetByteCount($n.Json)) bytes, validates against layers/release-notes.schema.json (-ShowReleaseNotesJson prints it)."
                }
            } catch {
                Write-Host "# Release notes '$($r.Tag)': [error] $($_.Exception.Message) -Execute would leave this release unpublished." -ForegroundColor Red
            }
            Write-Host ""
        }
        Write-Host ""
    }
    if ($skipped.Count -gt 0) {
        Write-Host "# Not tagged here:" -ForegroundColor Yellow
        $skipped | ForEach-Object { Write-Host "#   - $_" }
    }
    if ($notices.Count -gt 0) {
        Write-Host "# Notice:" -ForegroundColor Yellow
        $notices | ForEach-Object { Write-Host "#   - $_" }
    }
    return
}

# EXECUTE mode (CI actuator): idempotently cut + push any MISSING tag at HEAD.
Write-Host "== Distribution release-tag actuator (D-CONSUME a — provenance-only) ==" -ForegroundColor Cyan
foreach ($n in $notices) { Write-Host "::notice title=provenTree::$n" }
foreach ($s in @($skipped | Where-Object { $_ -match 'tree differs from proving run' })) { Write-Host "  [hold] $s" -ForegroundColor Yellow }
$created = @()
$present = @()
foreach ($e in $manifest) {
    $exists = & git -C $RepoRoot tag --list $e.Tag
    if ($exists) { $present += $e.Tag; Write-Host "  [skip] $($e.Tag) (already cut)"; continue }
    & git -C $RepoRoot tag -a $e.Tag -m $e.Message
    if ($LASTEXITCODE -ne 0) { throw "git tag -a failed for $($e.Tag)" }
    $created += $e.Tag
    Write-Host "  [cut ] $($e.Tag)" -ForegroundColor Green
}

if ($created.Count -eq 0) {
    Write-Host "No new tags to cut — all provenance tags for the current main already present." -ForegroundColor Green
} else {
    foreach ($t in $created) {
        & git -C $RepoRoot push origin "refs/tags/$t"
        if ($LASTEXITCODE -ne 0) { throw "git push failed for tag $t" }
        Write-Host "  [push] $t" -ForegroundColor Green
    }
    Write-Host "Cut + pushed $($created.Count) provenance tag(s): $($created -join ', ')" -ForegroundColor Green
}

# Bacpac release assets (Foundry #1422): after the tags exist, publish each registered bacpac.
if ($releasePlan.Count -gt 0) {
    Write-Host "== Bacpac release assets ($($releasePlan.Count)) ==" -ForegroundColor Cyan
    $rel = @(Publish-BacpacRelease -Plan $releasePlan -Repo $Repo -RepoRoot $RepoRoot)
    foreach ($r in $rel) {
        if ($r.result -eq 'error') { Write-Host "::error title=bacpac release $($r.tag)::$($r.detail)" }
        Write-Host "  [$($r.result)] $($r.tag): $($r.detail)" -ForegroundColor $(if ($r.result -eq 'error') { 'Red' } else { 'Green' })
    }
    if (@($rel | Where-Object result -eq 'error').Count -gt 0) {
        throw "bacpac release: $(@($rel | Where-Object result -eq 'error').Count) release(s) not published; the tags stand. Fix the draft and re-run release-tags (workflow_dispatch)."
    }
}
