# Edition release versions (Distribution #220). Dot-source; needs Bacpac.ps1 for Get-EditionReleaseVersion.
#
# An edition's release version lives in tools/ci/Bacpac.ps1 (Get-EditionReleaseVersion) and its tag is
# editions/<name>/<version>. A tag names one edition file: once the tag exists, editions/<name>.json must
# be the file that tag holds. A change to the file (a layer pin, a check, a count) needs a new version, or
# the old tag goes on naming content that is no longer what a site of that release gets. Between 2026-10-20
# and 2026-12-14 swift-demo stayed 5.5.0 through five composition changes because nothing checked this.

function Test-EditionReleaseVersion {
    <#
    Returns rows @{ ok; msg }.
      * every edition named in Get-EditionReleaseVersion has an editions/<name>.json;
      * when the tag editions/<name>/<version> is present in this clone, editions/<name>.json equals the
        file at that tag. A difference means the edition changed without a new release version.
    A tag that is not in the clone (a new version, or a shallow clone without tags) is not checked here.
    #>
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [Parameter(Mandatory)][hashtable]$EditionVersion
    )
    $rows = [System.Collections.Generic.List[object]]::new()
    $add = { param($ok, $msg) $rows.Add([pscustomobject]@{ ok = [bool]$ok; msg = "$msg" }) }
    foreach ($name in @($EditionVersion.Keys | Sort-Object)) {
        $ver = "$($EditionVersion[$name])"
        $rel = "editions/$name.json"
        if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot $rel) -PathType Leaf)) {
            & $add $false "edition $name has release version $ver in tools/ci/Bacpac.ps1 but no $rel"
            continue
        }
        $tag = "editions/$name/$ver"
        $tagCommit = "$(& git -C $RepoRoot rev-parse -q --verify "refs/tags/$tag^{commit}" 2>$null)".Trim()
        if (-not $tagCommit) { continue }
        & git -C $RepoRoot diff --quiet $tagCommit -- $rel 2>$null
        $same = ($LASTEXITCODE -eq 0)
        & $add $same "$rel equals the file of its released tag $tag$(if (-not $same) { ': the edition changed since that release, so raise its version in tools/ci/Bacpac.ps1 Get-EditionReleaseVersion' })"
    }
    return $rows.ToArray()
}
