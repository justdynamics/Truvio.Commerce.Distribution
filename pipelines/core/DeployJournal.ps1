# A journal belongs to one physical site. All writers, including review (which stages trees),
# take this lock. The file must live on persistent storage shared by the site's deploy agents.
function Initialize-MergeJournal {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][uri]$HostUrl)
    if (-not [IO.Path]::IsPathFullyQualified($Path)) { throw 'Use an absolute journal path.' }
    $site = $HostUrl.GetLeftPart([UriPartial]::Authority)
    $initial = [ordered]@{ schema = 'deploy-journal/v1'; site = $site; active = ''; last = ''; releases = @{} }
    $stream = [IO.File]::Open($Path, 'CreateNew', 'Write', 'None')
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($initial | ConvertTo-Json -Compress))
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
    } finally { $stream.Dispose() }
}

function Open-MergeJournal {
    param([string]$Path, [Parameter(Mandatory)][uri]$HostUrl, [string]$ReleaseId)
    if (-not [IO.Path]::IsPathFullyQualified($Path) -or -not [IO.File]::Exists($Path)) {
        throw 'Set -MergeJournal to the absolute path of the existing, shared journal for this site. See Initialize-MergeJournal.'
    }
    if ($ReleaseId -cnotmatch '^[a-zA-Z0-9][a-zA-Z0-9._/-]{0,190}$') { throw 'Supply an immutable -ReleaseId (a tag or commit, never a build number).' }
    $lock = [IO.File]::Open("$Path.lock", 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $state = [IO.File]::ReadAllText($Path) | ConvertFrom-Json -AsHashtable -Depth 32
        if ($state.schema -cne 'deploy-journal/v1' -or $state.site -ne $HostUrl.GetLeftPart([UriPartial]::Authority) -or
            $state.releases -isnot [Collections.IDictionary] -or !$state.Contains('active') -or !$state.Contains('last')) {
            throw 'Invalid journal or target mismatch. Check the site and restore its journal.'
        }
        foreach ($ref in $state.active, $state.last) {
            if ($ref -and !$state.releases.Contains($ref)) { throw 'Missing release record. Restore the journal.' }
        }
        if ($state.active -and $state.active -cne $ReleaseId) { throw "Resume unfinished release '$($state.active)' first." }
        return @{ path = $Path; lock = $lock; state = $state; id = $ReleaseId }
    } catch { $lock.Dispose(); throw }
}

function Save-MergeJournal {
    param($Journal)
    if (!$Journal.lock.CanWrite) { throw 'Journal lock lost.' }
    $temp = "$($Journal.path).$([guid]::NewGuid().ToString('N')).tmp"
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Journal.state | ConvertTo-Json -Depth 32 -Compress))
    $stream = [IO.File]::Open($temp, 'CreateNew', 'Write', 'None')
    try {
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
    } finally { $stream.Dispose() }
    [IO.File]::Move($temp, $Journal.path, $true)
}

# Hash the composed payload before host-specific keep/omit decisions. The composer stamps
# writtenAtUtc afresh on each invocation. Never treat that timestamp as a payload change.
function Get-SerializedInventory {
    param($Composition)
    $inventory = [ordered]@{}
    if (!$Composition) { return $inventory }
    foreach ($mode in 'replace', 'merge') {
        $root = Join-Path $Composition.root $mode
        $manifest = Join-Path $root "$mode-manifest.json"
        if (!(Test-Path -LiteralPath $manifest -PathType Leaf)) { continue }
        $doc = Read-JsonFile $manifest
        $hashes = Get-TreeHash -Root $root
        $hashes.Remove("$mode-manifest.json")
        $seen = @{}
        foreach ($entry in $doc.entries) {
            $unit = "$mode/$($entry.entryId)"
            if (!$inventory.Contains($unit)) { $inventory[$unit] = [ordered]@{} }
            $items = $inventory[$unit]
            $metadata = $entry | Select-Object -Property * -ExcludeProperty files
            $metaHash = Get-ReviewHash -Length 64 -Text ($metadata | ConvertTo-Json -Depth 32 -Compress)
            $items['@definition'] = "$($items['@definition'])$metaHash"
            foreach ($name in $entry.files) {
                $path = $name.Replace('\','/')
                if (!$hashes.Contains($path)) { throw "Missing serialized file $mode/$path" }
                $items[$path] = $hashes[$path]
                $seen[$path] = $true
            }
        }
        $extra = [ordered]@{}
        foreach ($path in $hashes.Keys) { if (!$seen[$path]) { $extra[$path] = $hashes[$path] } }
        $meta = $doc | Select-Object -Property * -ExcludeProperty entries,writtenAtUtc
        $extra['@manifest'] = Get-ReviewHash -Length 64 -Text ($meta | ConvertTo-Json -Depth 32 -Compress)
        $extra['@order'] = Get-ReviewHash -Length 64 -Text (@($doc.entries | ForEach-Object entryId) -join "|")
        $inventory["$mode/@composition"] = $extra
    }
    if (Test-Path -LiteralPath $Composition.config -PathType Leaf) {
        $inventory['config'] = @{ 'Serializer.config.json' = (Get-FileHash -LiteralPath $Composition.config).Hash }
    }
    return $inventory
}

function Get-SerializedChange {
    param($Before, $After)
    foreach ($unit in @(@($Before.Keys) + @($After.Keys) | Sort-Object -Unique)) {
        $old = if ($Before.Contains($unit)) { $Before[$unit] } else { @{} }
        $new = if ($After.Contains($unit)) { $After[$unit] } else { @{} }
        foreach ($name in @(@($old.Keys) + @($new.Keys) | Sort-Object -Unique)) {
            $action = if (!$old.Contains($name)) { 'Added' } elseif (!$new.Contains($name)) { 'Removed' }
                      elseif ($old[$name] -cne $new[$name]) { 'Changed' } else { continue }
            [pscustomobject]@{ unit = $unit; action = $action; document = $name }
        }
    }
}

function Write-SerializedChanges {
    param($Journal, $Inventory, $Report)
    $state = $Journal.state
    $id = $Journal.id
    $existing = $state.releases[$id]
    if ($null -ne $existing) {
        if ($existing.id -cne $id -or $existing.inventory -isnot [Collections.IDictionary] -or
            $existing.done -isnot [Collections.IDictionary] -or !$existing.Contains('pending') -or
            (!$existing.complete -and $state.active -cne $id)) { throw 'Invalid release record. Restore the journal.' }
        if (@(Get-SerializedChange $existing.inventory $Inventory).Count) { throw "Release '$id' has changed. Use a new immutable release id." }
    }
    $base = if ($existing) { $existing.base } else { $state.last }
    $before = if ($base) { $state.releases[$base].inventory } else { @{} }
    if ($before -isnot [Collections.IDictionary]) { throw 'Missing serialized baseline.' }
    $changes = @(Get-SerializedChange $before $Inventory)
    $summary = [ordered]@{ site = $state.site; release = $id; baseline = $base; changes = $changes }
    $summary | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $Report.workDir 'serialized-changes.json') -Encoding utf8NoBOM
    $md = Join-Path $Report.workDir 'serialized-changes.md'
    $lines = @(
        "# Serialized changes in $id"
        ''
        "Site $($state.site). Compared with $(if ($base) { $base } else { 'an empty inventory (first recorded delivery)' })."
        'This lists release files before keep decisions. Removing a file from the release leaves the site copy in place.'
        ''
        if (!$changes.Count) { 'No serialized changes.' }
        foreach ($group in $changes | Group-Object unit) {
            "## $($group.Name)"
            foreach ($item in $group.Group) { "- $($item.action) " + [Net.WebUtility]::HtmlEncode($item.document) }
            ''
        }
    )
    $lines | Set-Content -LiteralPath $md -Encoding utf8NoBOM
    Add-DeployRow $Report 'serialized-changes' 'PASS' "$($changes.Count) serialized changes for $id. See serialized-changes.md."
    if ($existing -and $existing.pending) {
        throw "Unknown outcome for '$($existing.pending)' in '$id'. Verify the target and reconcile before resuming."
    }
}

function Start-ContentDelivery {
    param($Journal, $Inventory)
    $state = $Journal.state
    $id = $Journal.id
    if (!$state.releases.Contains($id)) {
        $state.active = $id
        $state.releases[$id] = [ordered]@{
            id = $id; base = $state.last; inventory = $Inventory
            done = @{}; pending = ''; complete = $false
        }
        Save-MergeJournal $Journal
    }
}

function Get-MergeUnit {
    param($Composition)
    $path = Join-Path $Composition.root 'merge/merge-manifest.json'
    if (!(Test-Path -LiteralPath $path)) { return }
    $entries = @((Read-JsonFile $path).entries)
    if (!$entries.Count) { return }
    # Linked trees share frames, website settings and link resolution. Never submit overlapping
    # scopes. When the payload is entirely SQL, one scope owns all contributions to a table.
    if (@($entries | Where-Object { $_.providerType -ne 'SqlTable' -or !$_.table }).Count) {
        return @{ name = 'composition'; table = '' }
    }
    $seen = @{}
    foreach ($entry in $entries) {
        if ($seen.Contains($entry.table)) { continue }
        $seen[$entry.table] = $true
        @{ name = "sql/$($entry.table)"; table = $entry.table }
    }
}

function Assert-MergeSerializer {
    param([array]$Units, [string]$HostUrl, [securestring]$ApiKey)
    # A single SQL table needs no split. Linked content needs destination-wins
    # paragraph fields and header preservation even when the review is disabled.
    if (!$Units.Count -or ($Units.Count -eq 1 -and $Units[0].table)) { return }
    $installed = Get-DwAppVersion -HostUrl $HostUrl -ApiKey $ApiKey -Id 'Truvio.Commerce.Serializer'
    if (!(Test-SerializerVersion $installed)) {
        throw "Linked content and multi-table merges require a verified Serializer $(Get-ReviewSerializerFloor)-beta or later. Run the apps stage first."
    }
}

function Invoke-MergeUnit {
    param($Journal, $Unit, [hashtable]$Arguments)
    $record = $Journal.state.releases[$Journal.id]
    $name = $Unit.name
    if ($record.pending) { throw "Unknown outcome for '$($record.pending)'. Reconcile before resuming." }
    if ($record.done.Contains($name)) {
        Add-DeployRow $Arguments.Report "merge:$name" 'SKIP' "Already applied for $($Journal.id)."
        return $true
    }
    if ($record.complete -or $Journal.state.active -cne $Journal.id) { throw "Unrecorded unit '$name' on a closed release." }
    if (!(Invoke-Deserialize @Arguments -Mode merge -Table $Unit.table -DryRun)) { return $false }
    # Once this marker is durable, even a killed worker or missing HTTP reply cannot cause
    # automatic replay. An exception, timeout or strict failure leaves pending intact.
    $record.pending = $name
    Save-MergeJournal $Journal
    if (!(Invoke-Deserialize @Arguments -Mode merge -Table $Unit.table)) { return $false }
    $record.done[$name] = [datetime]::UtcNow.ToString('o')
    $record.pending = ''
    Save-MergeJournal $Journal
    Add-DeployRow $Arguments.Report "merge:$name" 'PASS' "Recorded for $($Journal.id)."
    return $true
}

function Complete-ContentDelivery {
    param($Journal, [array]$Units)
    $state = $Journal.state
    $record = $state.releases[$Journal.id]
    if ($record.pending) { throw 'A merge is still pending.' }
    foreach ($unit in $Units) {
        if (!$record.done.Contains($unit.name)) { throw "Unfinished merge $($unit.name)." }
    }
    if (!$record.complete) {
        $record.complete = $true
        $state.last = $Journal.id
        $state.active = ''
        Save-MergeJournal $Journal
    }
}

# No reset or automatic resend. The operator must verify all effects (and repair missing ones)
# before attesting completion of this specific in-flight unit.
function Confirm-MergeReconciled {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][uri]$HostUrl,
          [Parameter(Mandatory)][string]$ReleaseId, [Parameter(Mandatory)][string]$Unit,
          [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Evidence)
    $journal = Open-MergeJournal $Path $HostUrl $ReleaseId
    try {
        $record = $journal.state.releases[$ReleaseId]
        if ($journal.state.active -cne $ReleaseId -or $record.pending -cne $Unit -or $record.complete -or !$Evidence.Trim()) {
            throw 'The release and unit must match the pending request and evidence is required.'
        }
        if ($PSCmdlet.ShouldProcess("$HostUrl $ReleaseId $Unit", 'Confirm verified and repaired merge')) {
            $record.done[$Unit] = @{ verifiedAt = [datetime]::UtcNow.ToString('o'); evidence = $Evidence }
            $record.pending = ''
            Save-MergeJournal $journal
        }
    } finally { $journal.lock.Dispose() }
}
