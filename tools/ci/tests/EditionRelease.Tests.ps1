<#
EditionRelease.Tests.ps1: validator check 21 (tools/ci/EditionRelease.ps1, #220). Once editions/<name>/<version>
is tagged, editions/<name>.json must be the file at that tag. Observed red: an edition file changed after its
tag with the same version FAILs; raising the version passes. Builds a throwaway git repository; no network.
#>

BeforeAll {
    . (Join-Path $PSScriptRoot '..\EditionRelease.ps1')
    function New-Repo {
        $d = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Force -Path (Join-Path $d 'editions'))
        & git -C $d init -q 2>$null
        & git -C $d config user.email 'test@example.invalid'
        & git -C $d config user.name 'test'
        & git -C $d config commit.gpgsign false
        Set-Content -LiteralPath (Join-Path $d 'editions/swift-demo.json') -Value '{ "name": "swift-demo", "surfaces": ["surface-swift@1.0.0"] }' -NoNewline
        & git -C $d add -A
        & git -C $d commit -q -m 'edition 1.0.0' 2>$null
        & git -C $d tag -a 'editions/swift-demo/1.0.0' -m 'edition swift-demo 1.0.0' 2>$null
        return $d
    }
    function Get-Red($Root, $Versions) { @(Test-EditionReleaseVersion -RepoRoot $Root -EditionVersion $Versions | Where-Object { -not $_.ok }) }
}

Describe 'Edition release versions (check 21)' {
    It 'passes while the edition file is the file at its tag' {
        $d = New-Repo
        $rows = @(Test-EditionReleaseVersion -RepoRoot $d -EditionVersion @{ 'swift-demo' = '1.0.0' })
        $rows.Count | Should -Be 1
        $rows[0].ok | Should -BeTrue
    }
    It 'fails when the edition changed after its tag and kept its version' {
        $d = New-Repo
        Set-Content -LiteralPath (Join-Path $d 'editions/swift-demo.json') -Value '{ "name": "swift-demo", "surfaces": ["surface-swift@1.1.0"] }' -NoNewline
        $red = Get-Red $d @{ 'swift-demo' = '1.0.0' }
        $red.Count | Should -Be 1
        $red[0].msg | Should -Match 'raise its version'
    }
    It 'passes when the changed edition has a new version that is not tagged yet' {
        $d = New-Repo
        Set-Content -LiteralPath (Join-Path $d 'editions/swift-demo.json') -Value '{ "name": "swift-demo", "surfaces": ["surface-swift@1.1.0"] }' -NoNewline
        (Get-Red $d @{ 'swift-demo' = '1.1.0' }).Count | Should -Be 0
    }
    It 'fails when a version names an edition with no file' {
        $d = New-Repo
        $red = Get-Red $d @{ 'swift-demo' = '1.0.0'; 'gone-demo' = '1.0.0' }
        $red.Count | Should -Be 1
        $red[0].msg | Should -Match 'no editions/gone-demo.json'
    }
    It 'does not ask a demo view for the released editions (Foundry #1941)' {
        $d = New-Repo
        Remove-Item -LiteralPath (Join-Path $d 'editions/swift-demo.json')
        Set-Content -LiteralPath (Join-Path $d 'demo-local.json') -Value '{ "createdBy": "tools/vm/New-DemoSite.ps1" }' -NoNewline
        $rows = @(Test-EditionReleaseVersion -RepoRoot $d -EditionVersion @{ 'swift-demo' = '1.0.0' })
        $rows.Count | Should -Be 1
        $rows[0].ok | Should -BeTrue
        $rows[0].msg | Should -Match 'demo view'
    }
    It 'still fails a tree whose demo-local.json was not written by the demo builder' {
        $d = New-Repo
        Remove-Item -LiteralPath (Join-Path $d 'editions/swift-demo.json')
        Set-Content -LiteralPath (Join-Path $d 'demo-local.json') -Value '{ "createdBy": "someone" }' -NoNewline
        (Get-Red $d @{ 'swift-demo' = '1.0.0' }).Count | Should -Be 1
    }
}
