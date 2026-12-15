#Requires -Version 7.0
<#
Truvio Commerce Distribution: the release review of the deploy core (pipelines/core).

Dot-sourced by DeployCore.psm1. A delivery overwrites what the release owns: every document of the
replace tree, every setting on the approved list, every file it ships. On a host people work on, some
of that has been changed since the last delivery. The review finds those places BEFORE anything is
written, and turns them into a short list of decisions a person can take:

  * The last delivery leaves a record on the host (System/Truvio/Deploy): the replace tree it
    delivered, the settings it applied and the hash of every file it pushed.
  * The review runs the Serializer's dry run twice: once with that recorded tree, which names what
    the host changed since the last delivery, and once with the new release, which names what this
    delivery would change. The Serializer compares in its own canonical form, so nothing is parsed
    or guessed here.
  * A document the host changed and the release would write is a decision. A document only the
    release changed is an update and needs none. A document that exists only on the host is never
    touched: a delivery does not delete.
  * Decisions are grouped by what a person recognises (a page, a table, a folder, a setting), never
    one per row or field.
  * A decision is 'release' (the release's version replaces the host's) or 'keep' (the host's version
    stays; the document is delivered with ownership.onExisting keep, a setting or file is left out).
    'keep' stands until it is removed. 'release' is tied to the exact difference it was taken for, so
    a later change on the host asks again.
#>

# Tables a person knows by another name. A table not listed is shown by its own name.
$script:ReviewTableLabels = @{
    EcomShippings = 'Shipping methods'; EcomPayments = 'Payment methods'; EcomMethodCountryRelation = 'Countries per payment and shipping method'
    EcomCurrencies = 'Currencies and exchange rates'; EcomCountries = 'Countries'; EcomCountryText = 'Country names'
    EcomLanguages = 'Languages'; EcomVatGroups = 'VAT groups'; EcomVatCountryRelations = 'VAT rates per country'
    EcomShops = 'Shops'; EcomShopLanguageRelation = 'Languages per shop'; EcomShopGroupRelation = 'Product groups per shop'
    EcomStockLocation = 'Stock locations'; EcomStockLocationCategory = 'Stock location categories'; EcomStockLocationTranslations = 'Stock location names'
    EcomProductGroupField = 'Product group fields'; EcomProductCategory = 'Product categories'; EcomProductCategoryTranslation = 'Product category names'
    EcomDetailsGroupTranslation = 'Asset category names'; EcomOrderFlow = 'Order flows'; EcomOrderStates = 'Order states'; EcomOrderStateRules = 'Order state rules'
    AccessUser = 'User groups'; UrlPath = 'Redirects and URL paths'; EcomNumbers = 'Number counters'
    EcomValidationGroups = 'Checkout validation groups'; EcomValidationGroupsTranslation = 'Checkout validation group names'
    EcomValidations = 'Checkout validations'; EcomValidationRules = 'Checkout validation rules'; EcomCompletionRules = 'Completeness rules'
}
$script:DeployStateDirectory = 'System/Truvio/Deploy'
# The first Serializer whose dry run reports nothing on a host that already is as the tree says, and that knows onExisting keep.
$script:ReviewSerializerFloor = '1.1.0'

function Get-ReviewHash {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text, [int]$Length = 10)
    $sha = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Text))
    return ([System.Convert]::ToHexString($sha)).ToLowerInvariant().Substring(0, $Length)
}

function Get-TreeHash {
    <# Relative path (forward slashes) -> sha256 of every file under a folder. Line endings are not normalised: the tree is what is delivered. #>
    param([Parameter(Mandatory)][string]$Root, [scriptblock]$Exclude)
    $map = [ordered]@{}
    if (-not (Test-Path -LiteralPath $Root -PathType Container)) { return $map }
    $full = (Resolve-Path -LiteralPath $Root).Path
    foreach ($f in (Get-ChildItem -LiteralPath $full -Recurse -File | Sort-Object FullName)) {
        if ($Exclude -and (& $Exclude $f)) { continue }
        $map[$f.FullName.Substring($full.Length).TrimStart('\', '/').Replace('\', '/')] = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    return $map
}

# ---------------------------------------------------------------------------------------------
# The catalogue of a composed mode tree: what each document is, in words a person uses.
# ---------------------------------------------------------------------------------------------
function Get-DocumentCatalog {
    <#
    Every document of a composed mode tree, keyed the way the Serializer's log names it:
      content   the GUID of the page, paragraph or grid row     -> page path, kind, label
      rows      '<Table>|<file name without .yml>'              -> table, label
    Returns @{ byGuid; rows; files } where files maps the relative path to its catalogue entry.
    #>
    param([Parameter(Mandatory)][string]$ModeRoot)
    $byGuid = @{}; $rows = @{}; $files = @{}; $keyColumns = @{}
    if (-not (Test-Path -LiteralPath $ModeRoot -PathType Container)) { return @{ byGuid = $byGuid; rows = $rows; files = $files } }
    $root = (Resolve-Path -LiteralPath $ModeRoot).Path
    $head = { param([string]$Path, [int]$Lines = 14) $m = @{}; foreach ($line in (Get-Content -LiteralPath $Path -TotalCount $Lines -Encoding utf8)) { if ($line -match '^"?(?<k>[A-Za-z]+)"?:\s*(?<v>.*)$') { if (-not $m.ContainsKey($Matches['k'])) { $m[$Matches['k']] = $Matches['v'].Trim().Trim('"') } } }; return $m }
    $pageOf = {
        param([System.IO.DirectoryInfo]$Dir)
        # The folder path under _content/<area>/, up to the nearest folder that holds a page.yml.
        $d = $Dir
        while ($d -and $d.FullName.Length -gt $root.Length -and -not (Test-Path -LiteralPath (Join-Path $d.FullName 'page.yml'))) { $d = $d.Parent }
        if (-not $d -or $d.FullName.Length -le $root.Length) { return '' }
        $rel = $d.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
        $parts = @($rel -split '/')
        if ($parts.Count -ge 2 -and $parts[0] -eq '_content') { return ($parts | Select-Object -Skip 2) -join ' / ' }
        return $rel
    }
    foreach ($f in Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.yml') {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
        if ($rel -match '^_sql/(?<t>[^/]+)/(?<n>.+)\.yml$') {
            $table = $Matches['t']; $name = $Matches['n']; $fileName = $name
            if ($name -eq '_meta') { continue }
            # The Serializer names a row by its key column values joined with $$ (SHIP9$$ENU), the key columns taken in
            # alphabetical order whatever order the table's _meta.yml lists them in; the file is named after the
            # row's name column, or after its key in the order of _meta.yml.
            if (-not $keyColumns.ContainsKey($table)) {
                $keys = @(); $meta = Join-Path $f.Directory.FullName '_meta.yml'
                if (Test-Path -LiteralPath $meta -PathType Leaf) {
                    $inKeys = $false
                    foreach ($line in (Get-Content -LiteralPath $meta -Encoding utf8)) {
                        if ($line -match '^"?keyColumns"?:') { $inKeys = $true; continue }
                        if ($inKeys) { if ($line -match '^\s*-\s*"?(?<c>[^"]+?)"?\s*$') { $keys += $Matches['c'] } else { break } }
                    }
                }
                $keyColumns[$table] = $keys
            }
            $identity = $name; $first = ''
            if (@($keyColumns[$table]).Count -eq 0) {
                # No table description in the tree: the Serializer names the row by its primary key, which is the first column of the document.
                foreach ($line in (Get-Content -LiteralPath $f.FullName -Encoding utf8 -TotalCount 12)) { if ($line -match '^"?(?<k>[A-Za-z0-9_]+)"?:\s*(?<v>.+)$') { $first = $Matches['v'].Trim().Trim('"'); break } }
            }
            if (@($keyColumns[$table]).Count -gt 0) {
                $values = [ordered]@{}
                foreach ($line in (Get-Content -LiteralPath $f.FullName -Encoding utf8)) { if ($line -match '^"?(?<k>[A-Za-z0-9_]+)"?:\s*(?<v>.*)$' -and -not $values.Contains($Matches['k'])) { $values[$Matches['k']] = $Matches['v'].Trim().Trim('"') } }
                $declared = $name
                if (@($keyColumns[$table] | Where-Object { -not $values.Contains($_) }).Count -eq 0) {
                    $sorted = [string[]]@($keyColumns[$table]); [Array]::Sort($sorted, [System.StringComparer]::OrdinalIgnoreCase)
                    $identity = @($sorted | ForEach-Object { $values[$_] }) -join '$$'
                    $declared = @($keyColumns[$table] | ForEach-Object { $values[$_] }) -join '$$'
                }
                # A file named after its key says little to a reader: take the row's first name column instead.
                $nameKey = $values.Keys | Where-Object { $_ -match 'Name$' -and $values[$_] } | Select-Object -First 1
                if ($name -in $identity, $declared -and $nameKey) { $name = "$($values[$nameKey])" }
            }
            $entry = [pscustomobject]@{ kind = 'row'; file = $rel; table = $table; label = $name; page = ''; area = '' }
            $rows["$table|$identity"] = $entry
            foreach ($alias in @($name, $fileName, $first)) { if ($alias -and -not $rows.ContainsKey("$table|$alias")) { $rows["$table|$alias"] = $entry } }
            $files[$rel] = $entry
            continue
        }
        $h = & $head $f.FullName
        $parts = @($rel -split '/'); $area = if ($parts.Count -ge 2 -and $parts[0] -eq '_content') { $parts[1] } else { '' }
        $kind = switch -Regex ($f.Name) { '^area\.yml$' { 'area' } '^page\.yml$' { 'page' } '^grid-row\.yml$' { 'row-of-page' } '^paragraph-' { 'paragraph' } default { 'document' } }
        $guid = ''
        foreach ($k in 'pageUniqueId', 'paragraphUniqueId', 'uniqueId', 'gridRowUniqueId', 'id', 'areaUniqueId') { if ($h.ContainsKey($k) -and $h[$k] -match '^[0-9a-fA-F-]{36}$') { $guid = $h[$k].ToLowerInvariant(); break } }
        $label = switch ($kind) {
            'page' { if ($h.ContainsKey('menuText') -and $h['menuText']) { $h['menuText'] } elseif ($h.ContainsKey('name')) { $h['name'] } else { $f.Directory.Name } }
            'paragraph' { if ($h.ContainsKey('header') -and $h['header']) { $h['header'] } elseif ($h.ContainsKey('itemType')) { $h['itemType'] } else { $f.BaseName } }
            'area' { if ($h.ContainsKey('name')) { $h['name'] } else { $area } }
            default { $f.BaseName }
        }
        $entry = [pscustomobject]@{ kind = $kind; file = $rel; table = ''; label = "$label"; page = (& $pageOf $f.Directory); area = $area }
        $files[$rel] = $entry
        if ($guid) { $byGuid[$guid] = $entry }
    }
    return @{ byGuid = $byGuid; rows = $rows; files = $files }
}

function Get-MergeDocumentKey {
    <# Every document of a composed merge tree, by the id the dry run names it with: the GUID of a page, paragraph or grid row, '<Table>|<row identity>' for a row. #>
    param([Parameter(Mandatory)][string]$ModeRoot)
    $catalog = Get-DocumentCatalog -ModeRoot $ModeRoot
    return @(@($catalog.byGuid.Keys) + @($catalog.rows.Keys) | Sort-Object -Unique)
}

# ---------------------------------------------------------------------------------------------
# The Serializer's dry-run log, as findings.
# ---------------------------------------------------------------------------------------------
function ConvertFrom-DryRunLog {
    <#
    One finding per document the dry run would create, change or (a merge) fill:
      @{ kind = content|row; action = create|update|fill; id; table; details = string[] }
    Unchanged and kept documents are counted, not returned. 'present' says where the host already holds
    documents of the tree: the tables with a row of it, and whether any of its pages is there.
    Lines are the log's own:
      [2026-12-10 00:00:00.000] [DRY-RUN] UPDATE <guid>:         followed by one indented line per field
      [..] [DRY-RUN] CREATE page <guid> ('<menu text>')
      [..] Deserializing 17 rows into EcomShippings (isDryRun=True)
      [..]   Updated <row identity>      /   Created <row identity>   /   Skipped <row identity> (unchanged)
    and of a merge, for a document the host already has:
      [..] [DRY-RUN] Merge-fill: page <guid> (ID=12) - 2 would-fills          followed by one line per value:
      [..]   would fill [col=MetaTitle]: target=<unset> -> fill='About us'
      [..] [DRY-RUN] Merge-fill: paragraph <guid> (ID=34) - 1 scalar(s) would be filled, 6 left; ...
      [..]     would fill [EcomNumbers.NumberPrefix]: target=<unset> -> fill='ORD'   before the row they belong to:
      [..]   [DRY-RUN] Merge-fill: [EcomNumbers].10 - 1 would-fill
    #>
    param([AllowEmptyCollection()][string[]]$Line = @())
    $findings = [System.Collections.Generic.List[object]]::new(); $counts = @{ unchanged = 0; kept = 0; filled = 0 }
    $table = ''; $current = $null; $presentTables = @{}; $presentContent = $false
    $rowFills = [System.Collections.Generic.List[string]]::new()
    $new = { param($kind, $action, $id, $tableName) [pscustomobject]@{ kind = $kind; action = $action; id = $id; table = $tableName; details = [System.Collections.Generic.List[string]]::new() } }
    # A fill as the review words it. Through Serializer 1.1.0-beta a page that is switched off counts as holding nothing.
    # A fill that puts nothing in is no change: an empty text, or a flag or number that is off or zero on both sides.
    $empty = { param([string]$Value) $Value -in '', 'False', '0' }
    $fill = { param([string]$Column, [string]$Value) if ($Column -eq 'Active') { "Active: 'False' -> '$Value'" } elseif ($Column -eq 'Sort') { "Sort: '0' -> '$Value'" } else { "${Column}: nothing -> '$Value'" } }
    foreach ($raw in $Line) {
        $stamped = $raw -match '^\[\d{4}-\d{2}-\d{2} [0-9:.]+\] ?'
        $l = if ($stamped) { $raw -replace '^\[\d{4}-\d{2}-\d{2} [0-9:.]+\] ?', '' } else { $raw }
        if (-not $stamped -and $current -and $current.action -ne 'fill' -and $l -match '^\s+\S') { $current.details.Add($l.Trim()); continue }   # a field line of the UPDATE above
        # A merge: the values it would fill on a row (before the row's own line) and on a page, paragraph or grid row (after it).
        if ($l -match "^\s+would (?<o>fill|raise) \[(?<t>[^.\]=]+)\.(?<c>[^\],:]+)(?:, (?<x>[^\]]+))?\](?:: target=.*? -> (?:fill=)?'(?<v>.*)')?\s*$") {
            # A counter a delivery only ever raises is not something a person set lower.
            if ($Matches['o'] -eq 'fill' -and ($Matches['x'] -or -not (& $empty $Matches['v']))) { $rowFills.Add($(if ($Matches['x']) { "$($Matches['c']): nothing -> $($Matches['x'])" } else { & $fill $Matches['c'] $Matches['v'] })) }
            continue
        }
        if ($l -match "^\s*\[DRY-RUN\] Merge-fill: \[(?<t>[^\]]+)\]\.(?<id>.+?) - \d+ would-fill\s*$") {
            $presentTables[$Matches['t']] = $true
            if ($rowFills.Count -gt 0) { $f = & $new 'row' 'fill' $Matches['id'] $Matches['t']; foreach ($d in $rowFills) { $f.details.Add($d) }; $findings.Add($f) } else { $counts.unchanged++ }
            $rowFills.Clear(); $current = $null; continue
        }
        if ($current -and $current.action -eq 'fill' -and $l -match "^\s+would (?<d>.+)$") {
            $d = $Matches['d']
            if ($d -match "^fill \[col=(?<c>[^\]]+)\]: target=.*? -> fill='(?<v>.*)'$") { if (-not (& $empty $Matches['v'])) { $current.details.Add((& $fill $Matches['c'] $Matches['v'])) } } else { $current.details.Add($d) }
            continue
        }
        $current = $null
        if ($l -match '^Deserializing \d+ rows into (?<t>\S+)') { $table = $Matches['t']; $rowFills.Clear(); continue }
        if ($l -match '^\s*Merge-fill: \[(?<t>[^\]]+)\]\.') { $presentTables[$Matches['t']] = $true; $rowFills.Clear(); $counts.unchanged++; continue }
        if ($l -match '^\[DRY-RUN\] Merge-fill: (?<what>page|paragraph|grid row) (?<g>\S+) \(ID=\d+\) - (?<n>\d+) (?<kind>would-fills|scalar)') {
            $presentContent = $true; $counts.filled++
            $current = & $new 'content' 'fill' $Matches['g'].ToLowerInvariant() ''
            if ($Matches['kind'] -eq 'scalar' -and [int]$Matches['n'] -gt 0) { $current.details.Add("$($Matches['n']) of its own settings that are empty here") }
            $findings.Add($current); continue
        }
        if ($l -match '^\[DRY-RUN\] UPDATE (?:page |paragraph )?(?<g>[0-9a-fA-F]{8}-[0-9a-fA-F-]{27})(?<rest>.*)$') {
            $current = [pscustomobject]@{ kind = 'content'; action = 'update'; id = $Matches['g'].ToLowerInvariant(); table = ''; details = [System.Collections.Generic.List[string]]::new() }
            $rest = $Matches['rest'].Trim().TrimStart(':').Trim(); if ($rest) { $current.details.Add($rest) }
            $findings.Add($current); continue
        }
        if ($l -match '^\[DRY-RUN\] UPDATE grid row (?<g>\S+) \(ID=\d+\):\s*(?<d>.*)$') {
            $current = [pscustomobject]@{ kind = 'content'; action = 'update'; id = $Matches['g'].ToLowerInvariant(); table = ''; details = [System.Collections.Generic.List[string]]::new() }
            $current.details.Add($Matches['d']); $findings.Add($current); continue
        }
        if ($l -match '^\[DRY-RUN\] UPDATE area (?<g>\S+)(?<rest>.*)$') {
            $current = [pscustomobject]@{ kind = 'content'; action = 'update'; id = "area:$($Matches['g'])"; table = ''; details = [System.Collections.Generic.List[string]]::new() }
            $rest = $Matches['rest'].Trim().TrimStart(':').Trim(); if ($rest) { $current.details.Add($rest) }
            $findings.Add($current); continue
        }
        if ($l -match '^\[DRY-RUN\] CREATE (?<what>page|paragraph|grid row|area) (?<g>\S+)(?<rest>.*)$') {
            $f = [pscustomobject]@{ kind = 'content'; action = 'create'; id = $Matches['g'].ToLowerInvariant(); table = ''; details = [System.Collections.Generic.List[string]]::new() }
            $f.details.Add("$($Matches['what'])$($Matches['rest'])".Trim()); $findings.Add($f); continue
        }
        if ($l -match '^\[DRY-RUN\] SKIP ') { $counts.unchanged++; $presentContent = $true; continue }
        if ($l -match '^(\[DRY-RUN\] )?KEPT ') { $counts.kept++; $presentContent = $true; continue }
        if ($table -and $l -match '^\s+(?<o>Created|Inserted|Updated)\s+(?<id>.+?)\s*$') {
            if ($Matches['o'] -eq 'Updated') { $presentTables[$table] = $true }
            $findings.Add([pscustomobject]@{ kind = 'row'; action = $(if ($Matches['o'] -eq 'Updated') { 'update' } else { 'create' }); id = $Matches['id']; table = $table; details = [System.Collections.Generic.List[string]]::new() }); continue
        }
        if ($table -and $l -match '^\s+Skipped\s') { $counts.unchanged++; $presentTables[$table] = $true; continue }
        if ($table -and $l -match '^\s+Kept\s') { $counts.kept++; $presentTables[$table] = $true; continue }
    }
    if (@($findings | Where-Object { $_.kind -eq 'content' -and $_.action -eq 'update' }).Count -gt 0) { $presentContent = $true }
    # A line that names no difference is not one: the same value on both sides, or one that differs in case only
    # ('True' and 'true'), and the note that permissions would be applied again. An update left with nothing is unchanged.
    $real = [System.Collections.Generic.List[object]]::new()
    foreach ($f in $findings) {
        if ($f.kind -eq 'content' -and $f.action -eq 'update') {
            $kept = [System.Collections.Generic.List[string]]::new()
            foreach ($d in $f.details) {
                if ($d -match '^Would apply \d+ permission') { continue }
                if ($d -match "^[^:]+:\s*'(?<a>.*)'\s*->\s*'(?<b>.*)'$" -and $Matches['a'] -ieq $Matches['b']) { continue }
                $kept.Add($d)
            }
            if ($kept.Count -eq 0 -and $f.details.Count -gt 0) { $counts.unchanged++; continue }
            $f.details = $kept
        }
        # A document a merge would fill nothing on is as the host has it.
        if ($f.action -eq 'fill' -and $f.details.Count -eq 0) { $counts.unchanged++; continue }
        $real.Add($f)
    }
    return [pscustomobject]@{ findings = @($real.ToArray()); counts = $counts; present = [pscustomobject]@{ tables = @($presentTables.Keys); content = $presentContent } }
}

function Remove-ReviewResidue {
    <#
    Take out of a list of findings what the Serializer still reported right after the last delivery: a difference
    that was there when the host had just been written is not a change made on the host. A document reported with
    more than it was then keeps only what is new.
    #>
    param([AllowEmptyCollection()][object[]]$Finding = @(), [AllowEmptyCollection()][object[]]$Residue = @())
    if (@($Residue).Count -eq 0) { return @($Finding) }
    $index = @{}; foreach ($r in $Residue) { if ($r) { $index["$($r.k)"] = @($r.d) } }
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($f in $Finding) {
        $k = "$($f.kind)|$($f.table)|$($f.id)|$($f.action)"
        if (-not $index.ContainsKey($k)) { $out.Add($f); continue }
        $new = @($f.details | Where-Object { $index[$k] -notcontains $_ })
        if ($new.Count -eq 0) { continue }
        $d = [System.Collections.Generic.List[string]]::new(); foreach ($x in $new) { $d.Add($x) }
        $out.Add([pscustomobject]@{ kind = $f.kind; action = $f.action; id = $f.id; table = $f.table; details = $d })
    }
    return @($out.ToArray())
}

function ConvertTo-ReviewResidue {
    <# Findings in the compact form the host's record keeps. #>
    param([AllowEmptyCollection()][object[]]$Finding = @())
    return @($Finding | ForEach-Object { [ordered]@{ k = "$($_.kind)|$($_.table)|$($_.id)|$($_.action)"; d = @($_.details) } })
}

function Get-ReviewSerializerFloor { return $script:ReviewSerializerFloor }

function Test-SerializerVersion {
    param([string]$Version)
    # The floor names the numeric release. The Distribution pins its beta packages.
    $parsed = $null
    if (-not [semver]::TryParse($Version, [ref]$parsed)) { return $false }
    return $parsed -ge [semver]"$(Get-ReviewSerializerFloor)-beta"
}

function Get-DwAppVersion {
    <# The version of an installed app, read from its folder under /Files/System/AddIns/Installed; '' when it is not there. #>
    param([Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)][string]$Id)
    $q = "DirectoryPath=$([uri]::EscapeDataString('/Files/System/AddIns/Installed'))&IncludeFiles=false&Recursive=false"
    $r = Invoke-DwApi -HostUrl $HostUrl -Path "/Admin/Api/DirectoryAll?$q" -ApiKey $ApiKey -TimeoutSec 120
    try { $names = @($r.Json.model.directories | ForEach-Object { "$($_.name)" }) } catch { return '' }
    $versions = @($names | Where-Object { $_ -like "$Id.*" -and $_.Substring($Id.Length + 1) -match '^\d' } | ForEach-Object { $_.Substring($Id.Length + 1) })
    if ($versions.Count -eq 0) { return '' }
    # The newest folder may not be the assembly the server loaded. Never guess.
    if ($versions.Count -gt 1) { throw "Multiple installed versions of $Id. Verify the active installation before deployment." }
    return $versions[0]
}

# ---------------------------------------------------------------------------------------------
# Decisions: a file in the solution repository, read here and matched against the review.
# ---------------------------------------------------------------------------------------------
function Read-ReleaseDecision {
    <#
    release-decisions.json: { "decisions": [ { "environment": "production", "id": "table:EcomCurrencies",
    "decision": "keep", "by": "<name>", "why": "<reason>" }, { ..., "decision": "release", "fingerprint": "ab12cd34ef" } ] }
    Returns the entries of one environment, and the problems that make the file unusable.
    #>
    param([string]$Path, [Parameter(Mandatory)][string]$Environment)
    $out = [System.Collections.Generic.List[object]]::new(); $problems = [System.Collections.Generic.List[string]]::new()
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return [pscustomobject]@{ decisions = @(); problems = @(); path = '' } }
    try { $doc = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json } catch { return [pscustomobject]@{ decisions = @(); problems = @("$Path is not valid JSON: $($_.Exception.Message)"); path = $Path } }
    if (-not $doc.PSObject.Properties['decisions']) { return [pscustomobject]@{ decisions = @(); problems = @("$Path carries no 'decisions' list"); path = $Path } }
    foreach ($d in @($doc.decisions)) {
        $get = { param($n) if ($d.PSObject.Properties[$n]) { "$($d.$n)".Trim() } else { '' } }
        $env = & $get 'environment'; $id = & $get 'id'; $decision = (& $get 'decision').ToLowerInvariant()
        if (-not $id -or $decision -notin 'keep', 'release') { $problems.Add("a decision needs an id and a decision of 'keep' or 'release' (found id '$id', decision '$decision')"); continue }
        if (-not (& $get 'by') -or -not (& $get 'why')) { $problems.Add("decision '$id' needs 'by' (who decided) and 'why' (the reason)"); continue }
        if ($decision -eq 'release' -and $id.EndsWith('*')) { $problems.Add("decision '$id' covers a family of places and can only be 'keep': a 'release' is taken for one difference at a time"); continue }
        if ($decision -eq 'release' -and -not (& $get 'fingerprint')) { $problems.Add("decision '$id' is 'release' and needs the fingerprint the review printed: it covers that difference and no later one"); continue }
        if ($env -and $env -ne $Environment) { continue }
        $out.Add([pscustomobject]@{ id = $id; decision = $decision; fingerprint = (& $get 'fingerprint'); by = (& $get 'by'); why = (& $get 'why') })
    }
    return [pscustomobject]@{ decisions = @($out.ToArray()); problems = @($problems.ToArray()); path = $Path }
}

# ---------------------------------------------------------------------------------------------
# The review itself: two lists of findings in, groups of decisions out.
# ---------------------------------------------------------------------------------------------
function New-ReleaseReview {
    <#
    -HostChanged   findings of the dry run with the recorded tree: what the host changed since the last delivery.
                   $null when the host carries no record (the first delivery through this pipeline).
    -ReleaseWrites findings of the dry run with the new release: what this delivery would create or change.
    -ReleaseDiffers relative paths of documents that differ between the recorded tree and the new one.
    -Items         settings and files, already classed by the caller: @{ group; groupLabel; item; class; details; key }
    -Present       where the host already holds documents of the replace tree: @{ tables; content } (the dry run's own count).
    -MergeWrites   findings of the dry run with the new release's merge tree: what a merge would add, and what it
                   would fill on a document the host already has. -MergeCatalog and -MergePresent belong to that tree.
    -MergeDelivered the merge documents earlier deliveries brought, by the id the dry run names them with; $null when
                   the host's record does not list them.

    A merge seeds once. Without -MergeDelivered the delivery is the backfill: the merge fills what is empty and adds
    what is missing, and the review asks where that changes something a person may have done (merge-fill, absent).
    With it, a merge only adds what the host never received: every merge document the host has is delivered with
    onExisting keep, and one that was delivered before and is gone from the host is left out. Neither is a question.
    The unit is the page: a page that was delivered before gets no new paragraph or row either. A document the
    replace tree carries too belongs to the release, which writes it first; it is merged as before.
    More new pages or rows than -SeedPageLimit or -SeedRowLimit on a host that was seeded before is one question:
    a release that adds a feature brings a few, a lost record or another edition brings many.
    -RaiseOnlyTable names the merge tables with a counter a delivery only ever raises (the Serializer's
    raiseOnlyColumns). Their rows are merged as before: a counter is not something a person sets lower, and a
    release that ships higher numbers has to be able to raise it.
    Classes of an item:
      host-change     the host changed it, the release did not: delivering undoes the host's change
      host-removed    the last delivery put it there and it is gone from the host: delivering puts it back
      both-changed    the host changed it and so did the release
      unknown-origin  it differs and there is no record of the last delivery to say who changed it
      unseen          the Serializer reports the row as different after every delivery, so a change on the host cannot be seen
      unwatched       every delivery writes it and the dry run does not report it (a website's own name and settings)
      absent          it is not on the host, beside pages or rows of the release that are, and no record says whether
                      the release is new there or somebody removed it
      merge-fill      the backfill would fill a value on a document the host already has (a text somebody emptied;
                      through Serializer 1.1.0-beta also a page that was switched off)
      merge-seed      starter content the host never received, more of it than a new feature brings
      update          only the release changed it (no decision)
      new             the release adds it (no decision)
    #>
    param($HostChanged, [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$ReleaseWrites, [Parameter(Mandatory)]$Catalog,
          [AllowEmptyCollection()][string[]]$ReleaseDiffers = @(), [AllowEmptyCollection()][object[]]$Items = @(), [AllowEmptyCollection()][object[]]$Decisions = @(),
          $Present, [AllowEmptyCollection()][object[]]$MergeWrites = @(), $MergeCatalog, $MergeDelivered, $MergePresent,
          [int]$SeedPageLimit = 10, [int]$SeedRowLimit = 100, [AllowEmptyCollection()][string[]]$RaiseOnlyTable = @())
    $hasRecord = ($null -ne $HostChanged)
    # Is a document the host lacks missing beside others of its kind that are there? Only then can it have been removed.
    $beside = { param($w, $present) if (-not $present) { $false } elseif ($w.kind -eq 'row') { @($present.tables) -contains $w.table } else { [bool]$present.content } }
    $hostIndex = @{}; foreach ($f in @($HostChanged)) { if ($f) { $hostIndex["$($f.kind)|$($f.table)|$($f.id)"] = $f } }
    $differs = @{}; foreach ($p in $ReleaseDiffers) { $differs[$p] = $true }
    $all = [System.Collections.Generic.List[object]]::new()
    $mergeKnown = if ($null -ne $MergeDelivered) { $index = @{}; foreach ($k in @($MergeDelivered)) { $index["$k"] = $true }; $index } else { $null }
    $mergeEntry = { param($w) if (-not $MergeCatalog) { $null } elseif ($w.kind -eq 'row') { $MergeCatalog.rows["$($w.table)|$($w.id)"] } else { $MergeCatalog.byGuid["$($w.id)"] } }
    $under = { param([string]$path, $set) foreach ($p in @($set.Keys)) { if ($path -eq $p -or $path.StartsWith("$p / ", [System.StringComparison]::Ordinal)) { return $true } }; return $false }
    # Documents both trees carry: the replace tree writes them first, so they are the release's and are merged as before.
    $inBoth = @{}; $mergeTwin = @{}
    if ($MergeCatalog -and $Catalog) {
        foreach ($k in @($MergeCatalog.byGuid.Keys)) { if ($Catalog.byGuid.ContainsKey($k)) { $inBoth[$MergeCatalog.byGuid[$k].file] = $true; $mergeTwin[$Catalog.byGuid[$k].file] = $MergeCatalog.byGuid[$k].file } }
        foreach ($k in @($MergeCatalog.rows.Keys)) { if ($Catalog.rows.ContainsKey($k)) { $inBoth[$MergeCatalog.rows[$k].file] = $true; $mergeTwin[$Catalog.rows[$k].file] = $MergeCatalog.rows[$k].file } }
    }
    # Seed once: the merge documents earlier deliveries brought (a page with its paragraphs and rows, also ones the
    # release added to it since), which of them the merge would create again, and the pages among those.
    $knownFiles = @{}; $knownPages = @{}; $wouldCreate = @{}; $removedPages = @{}
    if ($mergeKnown -and $MergeCatalog) {
        foreach ($k in @($MergeCatalog.byGuid.Keys)) { if ($mergeKnown.ContainsKey("$k")) { $e = $MergeCatalog.byGuid[$k]; $knownFiles[$e.file] = $true; if ($e.kind -eq 'page' -and $e.page) { $knownPages[$e.page] = $true } } }
        foreach ($k in @($MergeCatalog.rows.Keys)) { if ($mergeKnown.ContainsKey("$k")) { $knownFiles[$MergeCatalog.rows[$k].file] = $true } }
        foreach ($f in @($MergeCatalog.files.Keys)) { $e = $MergeCatalog.files[$f]; if ($e.kind -in 'paragraph', 'row-of-page' -and $e.page -and $knownPages.ContainsKey($e.page)) { $knownFiles[$f] = $true } }
        foreach ($w in @($MergeWrites)) {
            if (-not $w -or $w.action -ne 'create') { continue }
            $e = & $mergeEntry $w; if (-not $e) { continue }
            $wouldCreate[$e.file] = $true
            if ($e.kind -eq 'page' -and $e.page -and $knownFiles.ContainsKey($e.file)) { $removedPages[$e.page] = $true }
        }
    }
    $held = 0
    foreach ($w in @(@($ReleaseWrites | ForEach-Object { [pscustomobject]@{ w = $_; merge = $false } }) + @($MergeWrites | ForEach-Object { [pscustomobject]@{ w = $_; merge = $true } }))) {
        $isMerge = $w.merge; $w = $w.w; $from = if ($isMerge) { $MergeCatalog } else { $Catalog }
        $entry = if (-not $from) { $null } elseif ($w.kind -eq 'row') { $from.rows["$($w.table)|$($w.id)"] } else { $from.byGuid["$($w.id)"] }
        $file = if ($entry) { $entry.file } else { '' }
        if ($w.kind -eq 'row') {
            $group = "table:$($w.table)"; $groupLabel = if ($script:ReviewTableLabels.ContainsKey($w.table)) { $script:ReviewTableLabels[$w.table] } else { $w.table }
            $shown = "$($w.id)" -replace '\$\$', ' / '
            $item = if ($entry -and "$($w.id)" -ne $entry.label) { "$($entry.label) ($shown)" } else { $shown }
        } else {
            $page = if ($entry -and $entry.page) { $entry.page } elseif ($entry -and $entry.kind -eq 'area') { '(website settings)' } else { '(not in the release tree)' }
            $group = "page:$page"; $groupLabel = "Page: $page"
            $item = if (-not $entry) { "$($w.id)" } elseif ($entry.kind -eq 'page') { 'the page itself' } elseif ($entry.kind -eq 'area') { "website '$($entry.label)'" } else { "$($entry.kind -replace 'row-of-page', 'row') '$($entry.label)'" }
        }
        $hostKey = "$($w.kind)|$($w.table)|$($w.id)"
        $class = if ($isMerge) {
                     $known = [bool]($mergeKnown -and (($file -and $knownFiles.ContainsKey($file)) -or $mergeKnown.ContainsKey($(if ($w.kind -eq 'row') { "$($w.table)|$($w.id)" } else { "$($w.id)" }))))
                     if ($file -and $inBoth.ContainsKey($file)) { '' }                           # the replace tree carries it too
                     elseif ($w.action -eq 'fill' -and $mergeKnown -and -not ($w.kind -eq 'row' -and $RaiseOnlyTable -contains $w.table)) { $held++; '' }   # seeded before: stays as it is here
                     elseif ($w.action -eq 'fill') { 'merge-fill' }                              # the backfill: ask
                     elseif ($w.action -ne 'create') { '' }
                     elseif ($known -and $file) { '' }                                           # seeded before and gone here: stays gone
                     elseif ($known) { 'host-removed' }                                          # ... but no document to leave out was found
                     elseif ($entry -and $entry.page -and (& $under $entry.page $removedPages)) { '' }   # new under a page that stays gone
                     elseif (-not $mergeKnown -and (& $beside $w $MergePresent)) { 'absent' }
                     else { 'new' }
                 }
                 elseif ($w.action -eq 'create' -and $hasRecord -and $hostIndex.ContainsKey($hostKey) -and $hostIndex[$hostKey].action -eq 'create') { 'host-removed' }   # the last delivery put it there; it is gone now
                 elseif ($w.action -eq 'create' -and -not $hasRecord -and (& $beside $w $Present)) { 'absent' }
                 elseif ($w.action -eq 'create') { 'new' }
                 elseif (-not $hasRecord) { 'unknown-origin' }
                 elseif (-not $hostIndex.ContainsKey("$($w.kind)|$($w.table)|$($w.id)")) { 'update' }
                 elseif ($file -and $differs.ContainsKey($file)) { 'both-changed' }
                 else { 'host-change' }
        if (-not $class) { continue }
        $all.Add([pscustomobject]@{ group = $group; groupLabel = $groupLabel; item = $item; class = $class; details = @($(if ($w.action -ne 'create') { $w.details })); key = $file; source = $(if ($isMerge) { 'merge' } else { 'database' })
                                    path = $(if ($w.kind -ne 'row' -and $entry) { "$($entry.page)" } else { '' }); isPage = [bool]($entry -and $entry.kind -eq 'page') })
    }
    # A page that is missing with everything under it is one question, asked at the topmost missing page.
    $missing = @($all | Where-Object { $_.class -in 'absent', 'host-removed' -and $_.isPage -and $_.path } | ForEach-Object { $_.path } | Sort-Object { $_.Length } -Unique)
    foreach ($i in @($all | Where-Object { $_.class -in 'absent', 'host-removed' -and $_.path })) {
        $top = $missing | Where-Object { $i.path -eq $_ -or $i.path.StartsWith("$_ / ", [System.StringComparison]::Ordinal) } | Select-Object -First 1
        if (-not $top -or $top -eq $i.path) { continue }
        $i.item = "$($i.path.Substring($top.Length + 3)): $($i.item)"; $i.group = "page:$top"; $i.groupLabel = "Page: $top"
    }
    # A host that was seeded before and is about to receive much starter content it never had: one question.
    if ($mergeKnown) {
        $fresh = @($all | Where-Object { $_.source -eq 'merge' -and $_.class -eq 'new' })
        if (@($fresh | Where-Object isPage).Count -gt $SeedPageLimit -or @($fresh | Where-Object { -not $_.path }).Count -gt $SeedRowLimit) {
            foreach ($i in $fresh) {
                $i.item = if ($i.isPage) { $i.path } elseif ($i.path) { "$($i.path): $($i.item)" } else { "$($i.groupLabel): $($i.item)" }
                $i.class = 'merge-seed'; $i.group = 'merge:seed'; $i.groupLabel = 'Starter content this host has not received before'
            }
        }
    }
    foreach ($i in $Items) { if ($i) { $all.Add($i) } }

    $decisionIndex = @{}; foreach ($d in $Decisions) { $decisionIndex[$d.id] = $d }
    $families = @($Decisions | Where-Object { "$($_.id)".EndsWith('*') })
    $usedIds = @{}
    $groups = [System.Collections.Generic.List[object]]::new()
    foreach ($g in ($all | Group-Object group)) {
        $open = @($g.Group | Where-Object { $_.class -in 'host-change', 'both-changed', 'unknown-origin', 'host-removed', 'unseen', 'unwatched', 'absent', 'merge-fill', 'merge-seed' })
        if ($open.Count -eq 0) { continue }
        $fingerprint = Get-ReviewHash -Text ((@($open | ForEach-Object { "$($_.item)|$($_.class)|$($_.details -join ';')" }) | Sort-Object) -join "`n")
        $decision = if ($decisionIndex.ContainsKey($g.Name)) { $decisionIndex[$g.Name] } else { $families | Where-Object { $g.Name.StartsWith("$($_.id)".TrimEnd('*'), [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1 }
        if ($decision) { $usedIds[$decision.id] = $true }
        $state = if (-not $decision) { 'open' }
                 elseif ($decision.decision -eq 'keep') { 'keep' }
                 elseif ($decision.fingerprint -eq $fingerprint) { 'release' }
                 else { 'stale' }      # taken for an earlier difference; the host changed again since
        $groups.Add([pscustomobject]@{ id = $g.Name; label = $open[0].groupLabel; source = $open[0].source; items = $open; fingerprint = $fingerprint; state = $state; decision = $decision })
    }
    $unused = @($Decisions | Where-Object { -not $usedIds.ContainsKey($_.id) })
    $keepKeys = [System.Collections.Generic.List[object]]::new()
    foreach ($i in @($groups | Where-Object state -eq 'keep' | ForEach-Object { $_.items } | Where-Object { $_.key })) {
        $omit = ($i.class -in 'host-removed', 'absent', 'merge-seed')
        $keepKeys.Add([pscustomobject]@{ source = $i.source; key = $i.key; omit = $omit; seeded = $false })
        # A kept page or row of the replace tree that the merge tree carries too is kept there as well.
        if ($i.source -eq 'database' -and $mergeTwin.ContainsKey($i.key)) { $keepKeys.Add([pscustomobject]@{ source = 'merge'; key = $mergeTwin[$i.key]; omit = $omit; seeded = $false }) }
    }
    # Seed once: what the host has stays as it is, what it removed stays removed, and only what it never received is added.
    $seeded = [pscustomobject]@{ kept = 0; removed = 0; held = $held }
    if ($mergeKnown -and $MergeCatalog) {
        foreach ($f in @($MergeCatalog.files.Keys | Sort-Object)) {
            $e = $MergeCatalog.files[$f]
            if ($e.kind -notin 'page', 'paragraph', 'row-of-page', 'row' -or $inBoth.ContainsKey($f)) { continue }
            # The dry run names a page it would create, not what is on it: those documents are gone with their page.
            $gone = $wouldCreate.ContainsKey($f) -or [bool]($e.page -and (& $under $e.page $removedPages))
            if ($gone -and -not $knownFiles.ContainsKey($f)) { continue }       # never delivered here: the release adds it
            if (-not $gone -and $e.kind -eq 'row' -and $RaiseOnlyTable -contains $e.table) { continue }   # its counter keeps rising
            $keepKeys.Add([pscustomobject]@{ source = 'merge'; key = $f; omit = $gone; seeded = $true })
            if ($gone) { $seeded.removed++ } else { $seeded.kept++ }
        }
    }
    return [pscustomobject]@{
        hasRecord = $hasRecord
        groups    = @($groups | Sort-Object @{ e = { switch ($_.state) { 'open' { 0 } 'stale' { 0 } 'release' { 1 } default { 2 } } } }, source, label)
        updates   = @($all | Where-Object class -eq 'update')
        created   = @($all | Where-Object class -eq 'new')
        unused    = $unused
        # A keep is carried out on a document, setting or file. An item that matched none cannot be kept, and a
        # delivery that went on would overwrite it: the caller stops on these whatever the policy.
        unkept    = @($groups | Where-Object state -eq 'keep' | ForEach-Object { $g = $_; $_.items | Where-Object { -not $_.key } | ForEach-Object { [pscustomobject]@{ id = $g.id; label = $g.label; item = $_.item } } })
        keepKeys  = @($keepKeys.ToArray())
        seeded    = $seeded
        open      = @($groups | Where-Object { $_.state -in 'open', 'stale' })
    }
}

function Format-ReleaseReview {
    <# The review as Markdown a person reads before approving: decisions first, then what needs none. #>
    param([Parameter(Mandatory)]$Review, [Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][string]$Environment, [string]$Release = '', [int]$MaxItems = 8, [int]$MaxGroups = 25, [AllowEmptyCollection()][string[]]$Note = @())
    $sb = [System.Text.StringBuilder]::new()
    $line = { param([string]$t = '') [void]$sb.AppendLine($t) }
    $plural = { param([int]$n, [string]$one, [string]$many) if ($n -eq 1) { "1 $one" } else { "$n $many" } }
    $describe = { param($i) switch ($i.class) { 'host-change' { 'changed here since the last delivery; the release would put its own version back' } 'both-changed' { 'changed here and changed in this release' } 'host-removed' { 'removed here since the last delivery; the release would put it back' } 'unwatched' { 'every delivery writes the website''s name, language, currency, shop, layout and master settings, and the dry run does not report them, so a change made here would go unseen' } 'absent' { 'not on this host; either it is new in this release or it was removed here, and no earlier delivery recorded which. The release would add it' } 'merge-fill' { if (@($i.details | Where-Object { $_ -match '^Active:' }).Count) { 'switched off here; the delivery would switch it on again' } else { 'empty here where the release has a starting value; the delivery would fill it in' } } 'merge-seed' { 'starter content this host has not received before; the delivery would add it' } default { 'differs from the release, and no earlier delivery recorded it, so it cannot be told who changed it' } } }
    $open = @($Review.open); $decided = @($Review.groups | Where-Object { $_.state -in 'keep', 'release' })
    & $line "# Release review: $Environment"
    & $line
    & $line "Host: $HostUrl$(if ($Release) { "  `nRelease: $Release" })"
    & $line
    if ($open.Count -eq 0) { & $line "**No decision is open.** $(if ($decided.Count) { "$(& $plural $decided.Count 'earlier decision applies' 'earlier decisions apply'). " })The delivery can go ahead." }
    else { & $line "**$(& $plural $open.Count 'decision is' 'decisions are') open.** The delivery to $Environment waits for $(if ($open.Count -eq 1) { 'it' } else { 'them' }): each one is a place where the release would change what is on this host now." }
    if (-not $Review.hasRecord) { & $line; & $line "This host carries no record of an earlier delivery through this pipeline, so the review cannot tell a change made here from a difference the release brings. Every difference is listed once; after this delivery only real changes on the host are." }
    if ($open.Count -gt 0) {
        & $line; & $line '## Decisions'
        $n = 0
        foreach ($g in @($open | Select-Object -First $MaxGroups)) {
            $n++
            & $line; & $line "### $n. $($g.label)"
            & $line
            $unseen = @($g.items | Where-Object class -eq 'unseen'); $seen = @($g.items | Where-Object { $_.class -notin 'unseen', 'merge-seed' })
            $fresh = @($g.items | Where-Object class -eq 'merge-seed')
            if ($fresh.Count -gt 0) {
                $pages = @($fresh | Where-Object isPage); $rows = @($fresh | Where-Object { -not $_.path })
                $what = @(@($(if ($pages.Count) { & $plural $pages.Count 'page' 'pages' }), $(if ($rows.Count) { & $plural $rows.Count 'row' 'rows' })) | Where-Object { $_ }) -join ' and '
                & $line "- **$what** of starter content (such as $(@(@($pages) + @($rows) | ForEach-Object { $_.item } | Select-Object -Unique | Select-Object -First 4) -join ', ')) that no earlier delivery brought to this host. Starter content is added once and belongs to this host from then on. A release that adds a feature brings a few pages; this many usually means the record of earlier deliveries is gone or another edition is being delivered. The delivery would add all of it."
            }
            # Items that say what differs are listed one by one; the rest are told per kind of difference, in one line.
            $plain = @($seen | Group-Object class | Where-Object { $_.Count -gt 3 -and @($_.Group | Where-Object { @($_.details | Where-Object { $_ }).Count -gt 0 }).Count -eq 0 })
            $listed = @($seen | Where-Object { $_.class -notin @($plain | ForEach-Object Name) })
            foreach ($i in @($listed | Select-Object -First $MaxItems)) {
                $detail = @($i.details | Where-Object { $_ } | Select-Object -First 3 | ForEach-Object { if ($_ -match '^(?<f>[^:]{1,60}):\s*(?<a>.+?)\s+->\s+(?<b>.+)$') { "$($Matches['f']): here $($Matches['a']), in the release $($Matches['b'])" } else { $_ } }) -join '; '
                & $line "- **$($i.item)**: $(& $describe $i)$(if ($detail) { ". $($detail.Substring(0, [Math]::Min(220, $detail.Length)))" })"
            }
            if ($listed.Count -gt $MaxItems) { & $line "- and $($listed.Count - $MaxItems) more in the same place" }
            foreach ($c in $plain) { & $line "- **$($c.Count) items** (such as $(@($c.Group | ForEach-Object { $_.item } | Select-Object -Unique | Select-Object -First 4) -join ', ')): $(& $describe $c.Group[0])" }
            if ($unseen.Count -gt 0) { & $line "- **$(& $plural $unseen.Count 'row' 'rows') that cannot be compared**: the Serializer reports $(if ($unseen.Count -eq 1) { 'it' } else { 'them' }) as different after every delivery, changed or not, so a change made here would go unseen. Such as $(@($unseen | ForEach-Object { $_.item } | Select-Object -Unique | Select-Object -First 4) -join ', ')." }
            & $line
            if ($g.state -eq 'stale') { & $line "An earlier decision to take the release was made for a different change; this one is new." }
            if (@($g.items | Where-Object { $_.class -notin 'absent', 'merge-fill', 'merge-seed' }).Count -eq 0) { & $line "Decide: ``keep`` (this host stays as it is here; the rest of the release is still delivered) or ``release`` (the delivery does what is described above).  " }
            else { & $line "Decide: ``keep`` (what is on this host stays; the rest of the release is still delivered) or ``release`` (the release's version replaces it).  " }
            & $line "Id ``$($g.id)``, fingerprint ``$($g.fingerprint)``"
        }
        if ($open.Count -gt $MaxGroups) {
            & $line; & $line "### And $($open.Count - $MaxGroups) more"
            & $line
            & $line 'So many places differ that listing each in full would not help. The rest, by id (the JSON beside this file has every detail):'
            & $line
            foreach ($g in @($open | Select-Object -Skip $MaxGroups)) { & $line "- ``$($g.id)`` ($(& $plural $g.items.Count 'item' 'items'), fingerprint ``$($g.fingerprint)``)" }
            & $line
            & $line 'One entry can keep a whole family: an id that ends in `*` covers every id that starts the same way, such as `page:Shopping cart*` or `table:*`.'
        }
        & $line; & $line '### How to record a decision'
        & $line
        & $line 'Add an entry to `release-decisions.json` in the solution repository and run the pipeline again:'
        & $line
        & $line '```json'
        & $line "{ `"decisions`": [ { `"environment`": `"$Environment`", `"id`": `"$($open[0].id)`", `"decision`": `"keep`", `"by`": `"<your name>`", `"why`": `"<the reason>`" } ] }"
        & $line '```'
        & $line
        & $line 'A `keep` stands for later releases too. A `release` needs the fingerprint above and covers this difference only.'
    }
    & $line; & $line '## No decision needed'
    & $line
    foreach ($g in $decided) {
        & $line "- $($g.label): $(if ($g.state -eq 'keep') { "kept as it is on this host ($(& $plural $g.items.Count 'item' 'items'))" } else { "the release's version is delivered ($(& $plural $g.items.Count 'item' 'items'))" }), decided by $($g.decision.by): $($g.decision.why)"
    }
    $byGroup = { param($items) @($items | Group-Object groupLabel | Sort-Object Count -Descending | Select-Object -First 6 | ForEach-Object { "$($_.Name) ($($_.Count))" }) -join ', ' }
    if (@($Review.updates).Count) { & $line "- Updates this release brings to places nobody changed here: $(@($Review.updates).Count). $(& $byGroup $Review.updates)" }
    if (@($Review.created).Count) { & $line "- New in this release: $(@($Review.created).Count). $(& $byGroup $Review.created)" }
    if ($Review.PSObject.Properties['seeded'] -and ($Review.seeded.kept + $Review.seeded.removed) -gt 0) {
        & $line "- Starter content is added once and not delivered again: $(& $plural $Review.seeded.kept 'page part or row that is' 'pages, page parts and rows that are') on this host $(if ($Review.seeded.kept -eq 1) { 'stays' } else { 'stay' }) as $(if ($Review.seeded.kept -eq 1) { 'it is' } else { 'they are' }) here$(if ($Review.seeded.removed) { ", and $($Review.seeded.removed) that an earlier delivery brought and that $(if ($Review.seeded.removed -eq 1) { 'is' } else { 'are' }) gone from this host $(if ($Review.seeded.removed -eq 1) { 'stays' } else { 'stay' }) away" })$(if ($Review.seeded.held) { ". $(& $plural $Review.seeded.held 'of them has' 'of them have') a value that is empty or switched off here where the release has one; that stays as it is here" })."
    }
    if (-not $open.Count -and -not $decided.Count -and -not @($Review.updates).Count -and -not @($Review.created).Count) { & $line '- The release changes nothing on this host.' }
    & $line '- Whatever exists only on this host (products, prices, customers, orders, pages and rows people added) is not part of a release and is never touched: a delivery does not delete.'
    foreach ($x in $Note) { & $line "- $x." }
    foreach ($u in @($Review.unused)) { & $line "- The decision ``$($u.id)`` ($($u.decision)) matched nothing this time." }
    return $sb.ToString()
}

function Set-DocumentKeep {
    <# Give one composed document the ownership header that leaves an existing one on the host exactly as it is. #>
    param([Parameter(Mandatory)][string]$Path, [ValidateSet('replace', 'merge')][string]$Mode = 'replace')
    $text = [System.IO.File]::ReadAllText($Path)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    if ($text -match '^"?ownership"?:\s*\r?\n(?<body>(?:[ \t]+\S.*\r?\n)+)') {
        $body = $Matches['body']; $whole = $Matches[0]
        $indent = if ($body -match '^(?<i>[ \t]+)') { $Matches['i'] } else { '  ' }
        $quoted = $body -match '^\s*"'
        $newBody = (@($body -split '\r?\n' | Where-Object { $_ -and $_ -notmatch '^\s*"?onExisting"?\s*:' }) -join $nl) + $nl + $indent + $(if ($quoted) { '"onExisting": "keep"' } else { 'onExisting: keep' }) + $nl
        $text = ($whole -replace '(?s)^("?ownership"?:\s*\r?\n).*$', '$1') + $newBody + $text.Substring($whole.Length)
    } else {
        $text = "ownership:$nl  mode: $Mode$nl  onExisting: keep$nl" + $text
    }
    [System.IO.File]::WriteAllText($Path, $text, [System.Text.UTF8Encoding]::new($false))
}

# ---------------------------------------------------------------------------------------------
# The host side: the record of the last delivery, the staged trees and the dry-run log.
# ---------------------------------------------------------------------------------------------
function Get-DwHostFile {
    <#
    Download one file of the host's Files folder into -OutFile. $true when it was written, $false when the host
    has no such file. -Listed says the caller already saw the file in the directory's listing.
    #>
    param([Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)][AllowEmptyString()][string]$Directory, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$OutFile, [switch]$Listed)
    $dir = ConvertTo-FilesDirectory $Directory
    if (-not $Listed -and (Test-DwFilePresent -HostUrl $HostUrl -ApiKey $ApiKey -Directory $dir -Name $Name) -ne $true) { return $false }
    $headers = @{ Authorization = "Bearer $([System.Net.NetworkCredential]::new('', $ApiKey).Password)" }
    # The command takes the directory and, as ids, the full path of each file; one id answers with the file itself.
    $body = [ordered]@{ DirectoryPath = "/Files/$dir"; Ids = @("/Files/$(if ($dir) { "$dir/" })$Name") } | ConvertTo-Json -Compress
    if (Test-Path -LiteralPath $OutFile) { Remove-Item -LiteralPath $OutFile -Force }
    try { Invoke-WebRequest -Uri "$($HostUrl.TrimEnd('/'))/Admin/Api/FileDownload" -Method POST -Headers $headers -Body $body -ContentType 'application/json' -OutFile $OutFile -TimeoutSec 600 -MaximumRedirection 0 -ErrorAction Stop | Out-Null }
    catch { return $false }
    return ((Test-Path -LiteralPath $OutFile -PathType Leaf) -and (Get-Item -LiteralPath $OutFile).Length -gt 0)
}

function Get-DwFileNames {
    <# The file names of one directory under Files; an empty list when it does not exist. #>
    param([Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)][AllowEmptyString()][string]$Directory)
    $dir = ConvertTo-FilesDirectory $Directory
    $q = "DirectoryPath=$([uri]::EscapeDataString("/Files/$dir"))&IncludeFiles=true&Recursive=false"
    $r = Invoke-DwApi -HostUrl $HostUrl -Path "/Admin/Api/DirectoryAll?$q" -ApiKey $ApiKey -TimeoutSec 120
    try { return @($r.Json.model.files.data | ForEach-Object { "$($_.name)" }) } catch { return @() }
}

function Get-DeployState {
    <# The record the last delivery left on the host: @{ found; settings; files; release; deliveredAtUtc }. #>
    param([Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)]$Report)
    $local = Join-Path $Report.workDir 'host-record'; New-Item -ItemType Directory -Force -Path $local | Out-Null
    $file = Join-Path $local 'delivered.json'
    $state = [ordered]@{ found = $false; settings = @{}; files = @{}; residue = @(); merge = $null; hasTree = $false; release = ''; deliveredAtUtc = '' }
    if (-not (Get-DwHostFile -HostUrl $HostUrl -ApiKey $ApiKey -Directory $script:DeployStateDirectory -Name 'delivered.json' -OutFile $file)) { return $state }
    try { $doc = Get-Content -LiteralPath $file -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable } catch { return $state }
    if ($doc -isnot [System.Collections.IDictionary] -or "$($doc['schema'])" -ne 'truvio-deploy-record/v1') { return $state }
    $state.found = $true
    foreach ($k in 'settings', 'files') { if ($doc.ContainsKey($k) -and $doc[$k] -is [System.Collections.IDictionary]) { $state[$k] = $doc[$k] } }
    if ($doc.ContainsKey('residue') -and $null -ne $doc['residue']) { $state.residue = @($doc['residue'] | ForEach-Object { [pscustomobject]@{ k = "$($_['k'])"; d = @($_['d']) } }) }
    # The merge documents the last delivery brought. A record written before the review covered merge has no such list.
    if ($doc.ContainsKey('merge') -and $null -ne $doc['merge']) { $state.merge = @($doc['merge'] | ForEach-Object { "$_" }) }
    $state.hasTree = [bool]$doc['hasTree']
    $state.release = "$($doc['release'])"; $state.deliveredAtUtc = "$($doc['deliveredAtUtc'])"
    return $state
}

function Save-DeployState {
    <# Merge what this run delivered into the host's record. -Settings, -Files and -MergeKeys are added to what is there; -ReplaceZip replaces the recorded tree. #>
    param([Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)]$Report,
          [System.Collections.IDictionary]$Settings, [System.Collections.IDictionary]$Files, [string]$ReplaceZip, $Residue, [string]$Release = '', $MergeKeys)
    $state = Get-DeployState -HostUrl $HostUrl -ApiKey $ApiKey -Report $Report
    # The names differ from the parameters on purpose: PowerShell variables are case-insensitive.
    $allSettings = @{}; foreach ($k in $state.settings.Keys) { $allSettings["$k"] = "$($state.settings[$k])" }
    $allFiles = @{}; foreach ($k in $state.files.Keys) { $allFiles["$k"] = "$($state.files[$k])" }
    if ($Settings) { foreach ($k in $Settings.Keys) { $allSettings["$k"] = "$($Settings[$k])" } }
    if ($Files) { foreach ($k in $Files.Keys) { $allFiles["$k"] = "$($Files[$k])" } }
    $hasTree = $state.hasTree -or ($ReplaceZip -and (Test-Path -LiteralPath $ReplaceZip -PathType Leaf))
    $doc = [ordered]@{ schema = 'truvio-deploy-record/v1'; deliveredAtUtc = [datetime]::UtcNow.ToString('o'); release = $(if ($Release) { $Release } else { $state.release }); hasTree = [bool]$hasTree
                       settings = $allSettings; files = $allFiles; residue = @($(if ($null -ne $Residue) { $Residue } else { $state.residue })) }
    # A merge document stays on the list once it was delivered: one removed on the host and kept removed is still known.
    if ($null -ne $MergeKeys -or $null -ne $state.merge) { $doc['merge'] = @(@(@($state.merge) + @($MergeKeys)) | Where-Object { $_ } | Sort-Object -Unique) }
    $dir = Join-Path $Report.workDir 'host-record-out'; New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $path = Join-Path $dir 'delivered.json'
    $doc | ConvertTo-Json -Depth 6 -Compress | Set-Content -LiteralPath $path -Encoding utf8NoBOM
    $send = @($path)
    if ($ReplaceZip -and (Test-Path -LiteralPath $ReplaceZip -PathType Leaf)) { $copy = Join-Path $dir 'delivered-replace.zip'; Copy-Item -LiteralPath $ReplaceZip -Destination $copy -Force; $send += $copy }
    return (Send-DwFiles -HostUrl $HostUrl -ApiKey $ApiKey -Directory $script:DeployStateDirectory -FilePath $send -Report $Report -Label 'deploy-record' -MaxBytes 512MB)
}

function Invoke-ReviewDryRun {
    <#
    Stage one tree on the host (upload, unzip) and run the Serializer's dry run over it, in the tree's own mode. Returns
    @{ ok; findings; counts; present; detail }: the documents the dry run would create, change or fill, read from its log.
    Nothing in the database changes. The tree stays staged in the Serializer's folder until the next one replaces it.
    #>
    param([Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)]$Report,
          [string]$ZipPath, [Parameter(Mandatory)][string]$Label, [ValidateSet('replace', 'merge')][string]$Mode = 'replace')
    # Without -ZipPath the dry run reads the tree the host has staged already.
    if ($ZipPath) {
        $stageDir = Join-Path $Report.workDir 'review-stage'; New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
        $staged = Join-Path $stageDir "$Mode.zip"      # PackageUnzip reads the mode from the name it was uploaded under
        Copy-Item -LiteralPath $ZipPath -Destination $staged -Force
        $up = Send-DwFiles -HostUrl $HostUrl -ApiKey $ApiKey -Directory 'System/Serializer/Upload' -FilePath @($staged) -Report $Report -Label "review-zip-$Label" -MaxBytes 512MB
        if (-not $up.ok) { return @{ ok = $false; findings = @(); counts = @{}; present = $null; detail = $up.detail } }
        $unzip = Invoke-DwApi -HostUrl $HostUrl -Path '/Admin/Api/PackageUnzip' -Method POST -ApiKey $ApiKey -Body ([ordered]@{ FilePath = "/Files/System/Serializer/Upload/$Mode.zip"; Mode = $Mode }) -LogPath (Get-NextLog $Report "review-unzip-$Label")
        $judge = Test-CommandResponse -Response $unzip -Verb 'PackageUnzip'
        if (-not $judge.ok) { return @{ ok = $false; findings = @(); counts = @{}; present = $null; detail = $judge.detail } }
    }
    $before = @(Get-DwFileNames -HostUrl $HostUrl -ApiKey $ApiKey -Directory 'System/Serializer/Log')
    $resp = Invoke-DwApi -HostUrl $HostUrl -Path "/Admin/Api/Deserialize?mode=$Mode&quarantineUnresolvableLinks=true&strictMode=false&isDryRun=true" -Method POST -ApiKey $ApiKey `
        -Body ([ordered]@{ Mode = $Mode; QuarantineUnresolvableLinks = $true; StrictMode = $false; IsDryRun = $true }) -LogPath (Get-NextLog $Report "review-dry-run-$Label") -TimeoutSec 3600
    if ($resp.Code -lt 200 -or $resp.Code -ge 300) { return @{ ok = $false; findings = @(); counts = @{}; present = $null; detail = "the dry run answered HTTP $($resp.Code): $(Get-Short $resp.Body)" } }
    $message = if ($resp.Json -and $resp.Json.PSObject.Properties['message']) { "$($resp.Json.message)" } else { "$($resp.Body)" }
    $name = if ($message -match 'Log Viewer > (?<n>[^\s]+\.log)') { $Matches['n'] } else { '' }
    if (-not $name) { $name = @(Get-DwFileNames -HostUrl $HostUrl -ApiKey $ApiKey -Directory 'System/Serializer/Log' | Where-Object { $before -notcontains $_ -and $_ -match '(?i)deserialize' } | Sort-Object | Select-Object -Last 1) -join '' }
    if (-not $name) { return @{ ok = $false; findings = @(); counts = @{}; present = $null; detail = "the dry run named no log file: $(Get-Short $message)" } }
    $local = Join-Path $Report.logDir "serializer-dry-run-$Label.log"
    if (-not (Get-DwHostFile -HostUrl $HostUrl -ApiKey $ApiKey -Directory 'System/Serializer/Log' -Name $name -OutFile $local)) { return @{ ok = $false; findings = @(); counts = @{}; present = $null; detail = "the dry-run log $name could not be downloaded" } }
    $parsed = ConvertFrom-DryRunLog -Line @(Get-Content -LiteralPath $local -Encoding utf8)
    return @{ ok = $true; findings = $parsed.findings; counts = $parsed.counts; present = $parsed.present; detail = "$name`: $(Get-Short $message 200)" }
}

function Get-SettingToApply {
    <# The settings a delivery applies as plain replacements, in order: the base contract's, the Swift default of a full host-files push, the solution's and the layers' <Features> leaves. #>
    param([Parameter(Mandatory)]$Plan, [Parameter(Mandatory)][string]$HostFilesMode)
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($s in @($Plan.requiredSettings)) { $list.Add([pscustomobject]@{ path = "$($s.path)"; value = "$($s.value)"; from = 'the base contract' }) }
    if ($HostFilesMode -eq 'full') { $list.Add([pscustomobject]@{ path = '/Globalsettings/Settings/Designs/DoNotIncludeBaseHref'; value = 'True'; from = 'the Swift release' }) }
    foreach ($s in @($Plan.solutionSettings)) { $list.Add([pscustomobject]@{ path = "$($s.path)"; value = "$($s.value)"; from = 'the solution' }) }
    foreach ($leaf in @(Get-SettingsFragmentLeaf -Plan $Plan | Where-Object { $_.allowed -and $_.rule -eq 'replace' })) { $list.Add([pscustomobject]@{ path = "$($leaf.key)"; value = "$($leaf.value)"; from = "layer $($leaf.layer)" }) }
    return $list.ToArray()
}

function Invoke-ReleaseReview {
    <#
    Review what this release would overwrite on the host, before anything is written. Writes release-review.md
    and release-review.json into the work folder and returns @{ ok; review; reason }.
      -Policy gate    open decisions fail the run
              report  they are reported as warnings and the run goes on
              auto    gate on production, report on every other environment
    #>
    param(
        [Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)]$Report,
        [Parameter(Mandatory)]$Plan, [Parameter(Mandatory)][string]$Environment, [Parameter(Mandatory)][string]$HostFilesMode,
        $Composition, $FileMap, [ValidateSet('auto', 'gate', 'report')][string]$Policy = 'auto', [string]$DecisionsFile, [string]$Release = '', [int]$AreaId = 0
    )
    $outJson = Join-Path $Report.workDir 'release-review.json'; $outMd = Join-Path $Report.workDir 'release-review.md'
    foreach ($p in $outJson, $outMd) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    $decisions = Read-ReleaseDecision -Path $DecisionsFile -Environment $Environment
    if ($decisions.problems.Count -gt 0) { foreach ($p in $decisions.problems) { Add-DeployRow $Report 'review:decisions' 'FAIL' $p }; return @{ ok = $false; review = $null; reason = 'the decisions file has problems' } }
    $state = Get-DeployState -HostUrl $HostUrl -ApiKey $ApiKey -Report $Report
    # auto: production stops on an open decision, on a first delivery too; every other environment reports and goes on.
    $hasReplace = [bool]($Composition -and (Test-Path -LiteralPath (Join-Path $Composition.root 'replace/replace-manifest.json') -PathType Leaf))
    $Gate = ($Policy -eq 'gate') -or ($Policy -eq 'auto' -and $Environment -eq 'production')

    # ---- settings: read each one the delivery would write -----------------------------------------------------
    $items = [System.Collections.Generic.List[object]]::new()
    foreach ($s in @(Get-SettingToApply -Plan $Plan -HostFilesMode $HostFilesMode)) {
        $current = Get-DwGlobalSettingValue -HostUrl $HostUrl -ApiKey $ApiKey -Key $s.path
        if ($null -eq $current -or $current -eq $s.value) { continue }
        $recorded = if ($state.settings.ContainsKey($s.path)) { "$($state.settings[$s.path])" } else { $null }
        $class = if ($null -eq $recorded) { if ($state.found -or $current -ne '') { 'unknown-origin' } else { 'new' } }
                 elseif ($recorded -eq $s.value) { 'host-change' }
                 elseif ($current -eq $recorded) { 'update' }
                 else { 'both-changed' }
        if (-not $state.found -and $class -eq 'unknown-origin' -and $current -eq '') { $class = 'new' }
        $leaf = ($s.path -split '/')[-1]
        $items.Add([pscustomobject]@{ group = "setting:$($s.path)"; groupLabel = "Setting: $leaf"; item = $s.path; class = $class; details = @("on this host '$current', $($s.from) sets '$($s.value)'"); key = $s.path; source = 'setting' })
    }

    # ---- files: only the ones this release changed are read from the host ------------------------------------
    $fileNote = ''
    if ($FileMap -and $FileMap.Count -gt 0) {
        $fileReview = Get-ReviewFileItem -HostUrl $HostUrl -ApiKey $ApiKey -Report $Report -FileMap $FileMap -State $state -WithoutRecord:$Gate
        foreach ($i in @($fileReview.items)) { $items.Add($i) }
        $fileNote = $fileReview.note
    }

    # ---- database configuration: the Serializer's dry run, with the recorded tree and with the new one --------
    $hostChanged = $null; $releaseWrites = @(); $differs = @(); $catalog = @{ byGuid = @{}; rows = @{}; files = @{} }; $dryRunNote = ''
    $present = $null; $mergeWrites = @(); $mergeCatalog = $null; $mergePresent = $null; $raiseOnly = @()
    $hasMerge = [bool]($Composition -and (Test-Path -LiteralPath (Join-Path $Composition.root 'merge/merge-manifest.json') -PathType Leaf))
    $newZip = ''
    if ($hasReplace -or $hasMerge) {
        $serializer = Get-SerializerState -HostUrl $HostUrl -ApiKey $ApiKey -Report $Report
        $serializerVersion = if ($serializer.present) { Get-DwAppVersion -HostUrl $HostUrl -ApiKey $ApiKey -Id 'Truvio.Commerce.Serializer' } else { '' }
        if (-not $serializer.present) { $dryRunNote = 'the host has no Serializer yet, so this is its first delivery and there is nothing on it to compare' }
        elseif (!$serializerVersion) { throw 'Could not establish the installed Serializer version for release review.' }
        elseif (!(Test-SerializerVersion $serializerVersion)) {
            # An older Serializer reports differences that are not there and does not know the header that keeps a
            # document. Such a host has no record from this version either; the apps stage brings the Serializer up.
            Add-DeployRow $Report 'review:serializer' 'WARN' "the host runs Truvio.Commerce.Serializer $serializerVersion; pages and tables are reviewed from $script:ReviewSerializerFloor on. The apps stage of a delivery installs the version the edition pins."
            $dryRunNote = "pages and tables were not reviewed: the host runs Serializer $serializerVersion"
        }
        else {
            if (Test-Path -LiteralPath $Composition.config -PathType Leaf) {
                $up = Send-DwFiles -HostUrl $HostUrl -ApiKey $ApiKey -Directory 'System/Serializer' -FilePath @($Composition.config) -Report $Report -Label 'review-serializer-config'
                if (-not $up.ok) { Add-DeployRow $Report 'review' 'FAIL' "Serializer.config.json: $($up.detail)"; return @{ ok = $false; review = $null; reason = $up.detail } }
            }
            # The merge tree: a merge leaves what the host has, but it fills what is empty there and it creates again
            # what was removed there. Both change the host. The merge dry run says where; the review asks on the
            # backfill, and after it keeps the merge from doing either (New-ReleaseReview, "seed once").
            if ($hasMerge) {
                $mergeRoot = Join-Path $Composition.root 'merge'
                $mergeCatalog = Get-DocumentCatalog -ModeRoot $mergeRoot
                $mergeZip = Join-Path $Report.workDir 'review-merge.zip'
                [void](New-ModeZip -ModeRoot $mergeRoot -Mode 'merge' -ZipPath $mergeZip)
                $third = Invoke-ReviewDryRun -HostUrl $HostUrl -ApiKey $ApiKey -Report $Report -ZipPath $mergeZip -Label 'this-release-merge' -Mode 'merge'
                if (-not $third.ok) { Add-DeployRow $Report 'review' 'FAIL' "the dry run with this release's merge tree failed: $($third.detail)"; return @{ ok = $false; review = $null; reason = $third.detail } }
                $mergeWrites = @($third.findings); $mergePresent = $third.present
                # Tables with a counter a delivery only ever raises: their rows are not kept from the merge.
                try { $raiseOnly = @((Get-Content -LiteralPath $Composition.config -Raw -Encoding utf8 | ConvertFrom-Json).predicates | Where-Object { $_.PSObject.Properties['raiseOnlyColumns'] -and @($_.raiseOnlyColumns).Count -gt 0 -and "$($_.mode)" -ieq 'merge' -and $_.PSObject.Properties['table'] } | ForEach-Object { "$($_.table)" }) } catch { $raiseOnly = @() }
            }
        }
        if ($hasReplace -and -not $dryRunNote) {
            $newRoot = Join-Path $Composition.root 'replace'
            $catalog = Get-DocumentCatalog -ModeRoot $newRoot
            $recordDir = Join-Path $Report.workDir 'host-record'; New-Item -ItemType Directory -Force -Path $recordDir | Out-Null
            $recordZip = Join-Path $recordDir 'delivered-replace.zip'
            if ($state.found -and (Get-DwHostFile -HostUrl $HostUrl -ApiKey $ApiKey -Directory $script:DeployStateDirectory -Name 'delivered-replace.zip' -OutFile $recordZip)) {
                $recordTree = Join-Path $recordDir 'replace'
                if (Test-Path -LiteralPath $recordTree) { Remove-Item -LiteralPath $recordTree -Recurse -Force }
                Expand-Archive -LiteralPath $recordZip -DestinationPath $recordTree -Force
                $first = Invoke-ReviewDryRun -HostUrl $HostUrl -ApiKey $ApiKey -Report $Report -ZipPath $recordZip -Label 'last-delivery'
                if (-not $first.ok) { Add-DeployRow $Report 'review' 'FAIL' "the dry run with the last delivery's tree failed: $($first.detail)"; return @{ ok = $false; review = $null; reason = $first.detail } }
                $hostChanged = @(Remove-ReviewResidue -Finding @($first.findings) -Residue @($state.residue))
                $old = Get-TreeHash -Root $recordTree; $new = Get-TreeHash -Root $newRoot
                $differs = @($new.Keys | Where-Object { -not $old.Contains($_) -or $old[$_] -ne $new[$_] })
            }
            $newZip = Join-Path $Report.workDir 'review-replace.zip'
            [void](New-ModeZip -ModeRoot $newRoot -Mode 'replace' -ZipPath $newZip)
            $second = Invoke-ReviewDryRun -HostUrl $HostUrl -ApiKey $ApiKey -Report $Report -ZipPath $newZip -Label 'this-release'
            if (-not $second.ok) { Add-DeployRow $Report 'review' 'FAIL' "the dry run with this release's tree failed: $($second.detail)"; return @{ ok = $false; review = $null; reason = $second.detail } }
            $releaseWrites = @(Remove-ReviewResidue -Finding @($second.findings) -Residue @($state.residue)); $present = $second.present
            $dryRunNote = "$(@($releaseWrites).Count) page part(s) and row(s) would be written, $($second.counts.unchanged) are already as the release has them"
            # A website the host already has: every delivery writes its name and settings, and the dry run is silent
            # about them. One decision for the website instead of a silent overwrite.
            $areaDoc = $catalog.files.GetEnumerator() | Where-Object { $_.Value.kind -eq 'area' } | Select-Object -First 1
            if ($AreaId -gt 0 -and $areaDoc) {
                $onHost = Invoke-DwApi -HostUrl $HostUrl -Path "/Admin/Api/GetAreaById?Id=$AreaId" -ApiKey $ApiKey -TimeoutSec 120 -LogPath (Get-NextLog $Report 'review-website')
                $hostName = try { "$($onHost.Json.model.name)" } catch { '' }
                if ($onHost.Code -eq 200 -and $hostName) {
                    $items.Add([pscustomobject]@{ group = "website:$AreaId"; groupLabel = "Website '$hostName'"; item = 'its name and settings'; class = 'unwatched'
                        details = @($(if ($hostName -ne $areaDoc.Value.label) { "Name: '$hostName' -> '$($areaDoc.Value.label)'" })); key = $areaDoc.Key; source = 'database' })
                }
            }
        }
    }

    # Rows the Serializer reports as different after every delivery, changed or not: a change made to them on the
    # host cannot be told from that standing report. Each such table is one decision instead of a silent overwrite.
    foreach ($r in @($state.residue | Where-Object { "$($_.k)" -like 'row|*' })) {
        $part = "$($r.k)" -split '\|'; $entry = if ($catalog) { $catalog.rows["$($part[1])|$($part[2])"] } else { $null }
        if (-not $entry) { continue }
        $items.Add([pscustomobject]@{ group = "table:$($part[1])"; groupLabel = $(if ($script:ReviewTableLabels.ContainsKey($part[1])) { $script:ReviewTableLabels[$part[1]] } else { $part[1] }); item = "$($entry.label)"; class = 'unseen'; details = @(); key = $entry.file; source = 'database' })
    }
    $review = New-ReleaseReview -HostChanged $hostChanged -ReleaseWrites $releaseWrites -Catalog $catalog -ReleaseDiffers $differs -Items @($items.ToArray()) -Decisions @($decisions.decisions) `
        -Present $present -MergeWrites $mergeWrites -MergeCatalog $mergeCatalog -MergeDelivered $state.merge -MergePresent $mergePresent -RaiseOnlyTable $raiseOnly
    $markdown = Format-ReleaseReview -Review $review -HostUrl $HostUrl -Environment $Environment -Release $Release -Note @(@($(if ($dryRunNote -match 'not reviewed') { "**Not reviewed: $($dryRunNote -replace '^pages and tables were not reviewed: ', 'pages and table rows, because ')**. The delivery installs the Serializer the edition pins and reviews them before it writes anything" }), $fileNote) | Where-Object { $_ -and $_ -notmatch 'were compared with the host$' })
    [System.IO.File]::WriteAllText($outMd, $markdown, [System.Text.UTF8Encoding]::new($false))
    [ordered]@{
        schema = 'truvio-release-review/v1'; reviewedAtUtc = [datetime]::UtcNow.ToString('o'); host = $HostUrl; environment = $Environment; release = $Release; hasRecord = [bool]$review.hasRecord
        open = @($review.open | ForEach-Object { [ordered]@{ id = $_.id; label = $_.label; fingerprint = $_.fingerprint; state = $_.state; items = @($_.items | ForEach-Object { [ordered]@{ item = $_.item; class = $_.class; details = @($_.details) } }) } })
        decided = @($review.groups | Where-Object { $_.state -in 'keep', 'release' } | ForEach-Object { [ordered]@{ id = $_.id; label = $_.label; decision = $_.state; by = $_.decision.by; why = $_.decision.why; items = @($_.items | ForEach-Object { $_.item }) } })
        keep = @($review.keepKeys | ForEach-Object { [ordered]@{ source = $_.source; key = $_.key; omit = [bool]$_.omit; seeded = [bool]$_.seeded } })
        seeded = [ordered]@{ kept = $review.seeded.kept; removed = $review.seeded.removed; held = $review.seeded.held }
        updates = @($review.updates).Count; created = @($review.created).Count
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $outJson -Encoding utf8NoBOM
    # Azure Pipelines shows an uploaded Markdown file on the run's summary page; other engines ignore the line.
    if ($env:TF_BUILD) {
        # The summary page titles a section after its file, and one run reviews several environments.
        $named = Join-Path $Report.workDir "Release review $Environment.md"; Copy-Item -LiteralPath $outMd -Destination $named -Force
        Write-Host "##vso[task.uploadsummary]$named"
    }

    if (@($review.unkept).Count -gt 0) {
        foreach ($u in ($review.unkept | Group-Object id)) {
            Add-DeployRow $Report "review:$($u.Name)" 'FAIL' "$($u.Group[0].label): the decision to keep it cannot be carried out for $($u.Count) item(s) ($(@($u.Group | Select-Object -First 4 | ForEach-Object { $_.item }) -join ', ')): the review found no document of the release for them, so the delivery would overwrite them. Nothing on the site was changed."
        }
        return @{ ok = $false; review = $review; reason = "$(@($review.unkept).Count) kept item(s) the delivery cannot leave alone" }
    }
    $openCount = @($review.open).Count; $decided = @($review.groups | Where-Object { $_.state -in 'keep', 'release' }).Count
    $summary = "$openCount open decision(s), $decided decided, $(@($review.updates).Count) update(s) and $(@($review.created).Count) new document(s) that need none$(if ($dryRunNote) { "; $dryRunNote" })$(if ($fileNote) { "; $fileNote" }). Read $outMd"
    if ($openCount -eq 0) { Add-DeployRow $Report 'review' 'PASS' $summary; return @{ ok = $true; review = $review; reason = '' } }
    foreach ($g in @($review.open | Select-Object -First 12)) { Add-DeployRow $Report "review:$($g.id)" $(if ($Gate) { 'FAIL' } else { 'WARN' }) "$($g.label): $(@($g.items).Count) place(s) where the release would overwrite what is on this host (fingerprint $($g.fingerprint))" }
    if (-not $Gate) { Add-DeployRow $Report 'review' 'WARN' "$summary. Not stopped: the review reports only on this run."; return @{ ok = $true; review = $review; reason = '' } }
    Add-DeployRow $Report 'review' 'FAIL' "$summary. Nothing on the site was changed. Record a decision for each in release-decisions.json and run again."
    return @{ ok = $false; review = $review; reason = "$openCount open decision(s)" }
}

function Get-ReviewKeep {
    <# What the last review of this work folder said to keep: @{ database and omit = paths in the replace tree; merge and mergeOmit = paths in the merge tree; setting = keys; file = paths under Files; seeded = how many of the merge paths are starter content that is not delivered again }. Empty when no review ran. #>
    param([Parameter(Mandatory)]$Report, [string]$HostUrl = '', [double]$MaxAgeHours = 12)
    $keep = @{ database = @(); setting = @(); file = @(); omit = @(); merge = @(); mergeOmit = @(); seeded = 0 }
    $path = Join-Path $Report.workDir 'release-review.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $keep }
    $doc = Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json
    # A review of another host, or one left in the work folder by a run long ago, says nothing about this delivery.
    if ($HostUrl -and "$($doc.host)".TrimEnd('/') -ne $HostUrl.TrimEnd('/')) { return $keep }
    if ($doc.reviewedAtUtc -and ([datetime]::UtcNow - ([datetime]$doc.reviewedAtUtc).ToUniversalTime()).TotalHours -gt $MaxAgeHours) { return $keep }
    # omit: what the host removed and a decision keeps removed is left out of the delivery; a keep header cannot do that.
    foreach ($k in @($doc.keep)) {
        if (-not $k -or "$($k.source)" -notin 'database', 'setting', 'file', 'merge') { continue }
        if ($k.PSObject.Properties['seeded'] -and $k.seeded) { $keep.seeded++ }
        if ("$($k.source)" -eq 'database' -and $k.omit) { $keep.omit += "$($k.key)" } elseif ("$($k.source)" -eq 'merge' -and $k.omit) { $keep.mergeOmit += "$($k.key)" } else { $keep["$($k.source)"] += "$($k.key)" }
    }
    return $keep
}

# ---------------------------------------------------------------------------------------------
# Files: what a delivery puts under /Files, and which of it the host already has from last time.
# ---------------------------------------------------------------------------------------------
function Get-DeliveryFileMap {
    <#
    Every file the delivery writes under /Files, in delivery order, the last writer of a path winning:
    the Swift release (by host-files mode), then each layer's files, templates, item types and repositories.
    Returns a case-insensitive map: path under Files -> @{ local; hash; from }.
    #>
    param([Parameter(Mandatory)]$Plan, [Parameter(Mandatory)][string]$HostFilesMode, [string]$SwiftFiles)
    $map = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $add = {
        param([string]$LocalRoot, [string]$RemoteRoot, [string]$From, [scriptblock]$Exclude)
        if (-not $LocalRoot -or -not (Test-Path -LiteralPath $LocalRoot -PathType Container)) { return }
        $root = (Resolve-Path -LiteralPath $LocalRoot).Path
        foreach ($f in (Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Length -gt 0 })) {
            if ($Exclude -and (& $Exclude $f)) { continue }
            $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
            $remote = (@($RemoteRoot.Trim('/'), $rel) | Where-Object { $_ }) -join '/'
            $map[$remote] = [pscustomobject]@{ local = $f.FullName; hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant(); from = $From }
        }
    }
    if ($SwiftFiles -and $HostFilesMode -eq 'full') { & $add $SwiftFiles '' "Swift $($Plan.swiftRelease.tag)" { param($f) $f.Name -like 'GlobalSettings*.config' } }
    elseif ($SwiftFiles -and $HostFilesMode -eq 'repositories') { & $add (Join-Path $SwiftFiles 'System/Repositories/ProductsBackend') 'System/Repositories/ProductsBackend' "Swift $($Plan.swiftRelease.tag)" $null }
    $treeMap = [ordered]@{ files = ''; templates = 'Templates'; itemtypes = 'System/Items'; repositories = 'System/Repositories' }
    foreach ($l in $Plan.layers) { foreach ($t in $treeMap.Keys) { if ($l.trees.Contains($t)) { & $add $l.trees[$t] $treeMap[$t] "$(if ($l.role -eq 'solution') { 'the solution' } else { "layer $($l.name)" })" $null } } }
    return $map
}

function Get-ReviewFileItem {
    <#
    The files this release changed since the last delivery, each compared with what the host has now.
    Only those are read from the host: a file the release did not change is not sent, so whatever the
    host did to it stays. Without a record there is nothing to tell which files changed: they are delivered as
    the release has them, unless -WithoutRecord asks to compare every one of them with the host first (a
    delivery that stops on open decisions does, once, on the first delivery).
    #>
    param([Parameter(Mandatory)][string]$HostUrl, [Parameter(Mandatory)][securestring]$ApiKey, [Parameter(Mandatory)]$Report,
          [Parameter(Mandatory)]$FileMap, [Parameter(Mandatory)]$State, [int]$MaxCompare = 400, [switch]$WithoutRecord)
    $items = [System.Collections.Generic.List[object]]::new()
    $known = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($k in $State.files.Keys) { $known["$k"] = "$($State.files[$k])" }
    $changed = @($FileMap.Keys | Where-Object { -not $known.ContainsKey($_) -or $known[$_] -ne $FileMap[$_].hash })
    if ($known.Count -eq 0 -and -not $WithoutRecord) { return @{ compared = $false; items = @(); changed = $changed.Count; note = "$($changed.Count) file(s) are delivered as the release has them: the host carries no record of the files of an earlier delivery to compare with" } }
    if ($changed.Count -gt $MaxCompare -and $known.Count -gt 0) { return @{ compared = $false; items = @(); changed = $changed.Count; note = "$($changed.Count) file(s) changed in this release, more than the $MaxCompare the review compares one by one: they are delivered as the release has them" } }
    $tmp = Join-Path $Report.workDir 'host-files'; New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $n = 0; $listing = @{}      # one listing per directory, however many of its files are compared
    foreach ($path in $changed) {
        $n++
        $dir = if ($path.Contains('/')) { $path.Substring(0, $path.LastIndexOf('/')) } else { '' }
        $name = $path.Substring($path.LastIndexOf('/') + 1)
        if (-not $listing.ContainsKey($dir)) { $listing[$dir] = @(Get-DwFileNames -HostUrl $HostUrl -ApiKey $ApiKey -Directory $dir) }
        $local = Join-Path $tmp "$n-$name"
        $onHost = if (($listing[$dir] -contains $name) -and (Get-DwHostFile -HostUrl $HostUrl -ApiKey $ApiKey -Directory $dir -Name $name -OutFile $local -Listed)) { (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash.ToLowerInvariant() } else { '' }
        if (Test-Path -LiteralPath $local) { Remove-Item -LiteralPath $local -Force }
        $recorded = if ($known.ContainsKey($path)) { $known[$path] } else { '' }
        $class = if (-not $onHost) { 'new' }
                 elseif ($onHost -eq $FileMap[$path].hash) { '' }                      # the host already has the release's version
                 elseif (-not $recorded) { 'unknown-origin' }                          # a file of that name is on the host and no delivery put it there
                 elseif ($onHost -eq $recorded) { 'update' }
                 else { 'both-changed' }
        if (-not $class) { continue }
        $folder = if ($dir) { $dir } else { '(the Files root)' }
        $items.Add([pscustomobject]@{ group = "files:$folder"; groupLabel = "Files in $folder"; item = $name; class = $class; details = @("shipped by $($FileMap[$path].from)"); key = $path; source = 'file' })
    }
    $what = if ($known.Count -eq 0) { "the host carries no record of the files of an earlier delivery, so all $($changed.Count) file(s) of the release were compared with the host" } else { "$($changed.Count) file(s) changed in this release and were compared with the host" }
    return @{ compared = $true; items = @($items.ToArray()); changed = $changed.Count; note = $what }
}
