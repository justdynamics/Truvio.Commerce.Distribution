BeforeAll {
    Import-Module "$PSScriptRoot/../DeployCore.psm1" -DisableNameChecking -Force
}
Describe 'Durable merge journal' {
    BeforeEach {
        $path = Join-Path $TestDrive "$([guid]::NewGuid()).json"
        $url = 'https://shop.invalid'
        Initialize-MergeJournal $path $url
        $j = Open-MergeJournal $path $url 'feature-1'
        $report = New-DeployReport $TestDrive
        $request = @{ Report = $report; HostUrl = $url; ApiKey = (ConvertTo-SecureString 'dummy' -AsPlainText -Force) }
        $one = @{ name = 'sql/A'; table = 'A' }
        $two = @{ name = 'sql/B'; table = 'B' }
        $inventory = @{ 'merge/sql/A' = @{ 'a.yml' = '1'; 'b.yml' = '2' } }
        Mock -ModuleName DeployCore Invoke-Deserialize { $true }
    }
    AfterEach { $j.lock.Dispose() }

    It 'locks the target, refuses accidental reinitialization and fails closed on a lost or corrupt file' {
        { Open-MergeJournal $path $url 'other' } | Should -Throw
        { Initialize-MergeJournal $path $url } | Should -Throw
        $j.lock.Dispose()
        { Open-MergeJournal $path 'https://other.invalid' 'feature-1' } | Should -Throw
        { Open-MergeJournal "$path.missing" $url 'feature-1' } | Should -Throw
        Set-Content $path '{}'
        { Open-MergeJournal $path $url 'feature-1' } | Should -Throw
    }

    It 'resumes between units in a new worker and skips a whole rerun with no second request' {
        Start-ContentDelivery $j $inventory
        Invoke-MergeUnit $j $one $request | Should -BeTrue
        Mock -ModuleName DeployCore Invoke-Deserialize { $false } -ParameterFilter { $Table -eq 'B' -and $DryRun }
        Invoke-MergeUnit $j $two $request | Should -BeFalse
        { Complete-ContentDelivery $j @($one,$two) } | Should -Throw
        $j.lock.Dispose()
        { Open-MergeJournal $path $url 'feature-2' } | Should -Throw
        Mock -ModuleName DeployCore Invoke-Deserialize { $true } -ParameterFilter { $Table -eq 'B' -and $DryRun }
        foreach ($attempt in 2,3) {
            $j = Open-MergeJournal $path $url 'feature-1'
            Write-SerializedChanges $j $inventory $report
            Start-ContentDelivery $j $inventory
            Invoke-MergeUnit $j $one $request | Should -BeTrue
            Invoke-MergeUnit $j $two $request | Should -BeTrue
            Complete-ContentDelivery $j @($one,$two)
            $j.lock.Dispose()
        }
        Should -Invoke -ModuleName DeployCore Invoke-Deserialize -Times 1 -Exactly -ParameterFilter { !$DryRun -and $Table -eq 'A' }
        Should -Invoke -ModuleName DeployCore Invoke-Deserialize -Times 1 -Exactly -ParameterFilter { !$DryRun -and $Table -eq 'B' }
    }

    It 'blocks a lost reply until the exact unit is reconciled, then resumes without replay' {
        Mock -ModuleName DeployCore Invoke-Deserialize { throw 'lost reply' } -ParameterFilter { !$DryRun -and $Table -eq 'A' }
        Start-ContentDelivery $j $inventory
        { Invoke-MergeUnit $j $one $request } | Should -Throw '*lost reply*'
        $j.lock.Dispose()
        $j = Open-MergeJournal $path $url 'feature-1'
        { Invoke-MergeUnit $j $one $request } | Should -Throw '*Unknown*'
        { Invoke-MergeUnit $j $two $request } | Should -Throw '*Unknown*'
        $j.lock.Dispose()
        { Confirm-MergeReconciled $path $url feature-1 'sql/B' 'read back' } | Should -Throw
        Confirm-MergeReconciled $path $url feature-1 'sql/A' 'verified every row in A'
        $j = Open-MergeJournal $path $url 'feature-1'
        Invoke-MergeUnit $j $one $request | Should -BeTrue
        Invoke-MergeUnit $j $two $request | Should -BeTrue
        Complete-ContentDelivery $j @($one,$two)
        Should -Invoke -ModuleName DeployCore Invoke-Deserialize -Times 1 -Exactly -ParameterFilter { !$DryRun -and $Table -eq 'A' }
    }

    It 'permits the same release on a different site with its own state' {
        Start-ContentDelivery $j $inventory
        Invoke-MergeUnit $j $one $request | Should -BeTrue
        Complete-ContentDelivery $j @($one)
        $j.lock.Dispose()
        $url = 'https://second.invalid'
        Initialize-MergeJournal "$path.other" $url
        $j = Open-MergeJournal "$path.other" $url 'feature-1'
        $request.HostUrl = $url
        Start-ContentDelivery $j $inventory
        Invoke-MergeUnit $j $one $request | Should -BeTrue
        Should -Invoke -ModuleName DeployCore Invoke-Deserialize -Times 2 -Exactly -ParameterFilter { !$DryRun }
    }

    It 'shows the same per-unit changes before and after and refuses a changed release' {
        Start-ContentDelivery $j $inventory
        Invoke-MergeUnit $j $one $request | Should -BeTrue
        Complete-ContentDelivery $j @($one)
        $next = @{ 'merge/sql/A' = @{ 'a.yml' = '3' }; 'replace/sql/C' = @{ 'c.yml' = '4' } }
        { Write-SerializedChanges $j $next $report } | Should -Throw '*changed*'
        $j.lock.Dispose()
        $j = Open-MergeJournal $path $url 'feature-2'
        Write-SerializedChanges $j $next $report
        $md = Get-Content "$TestDrive/serialized-changes.md" -Raw
        $md | Should -Match 'Changed a.yml'
        $md | Should -Match 'Removed b.yml'
        $md | Should -Match 'Added c.yml'
        $md | Should -Match 'replace/sql/C'
        Start-ContentDelivery $j $next
        Invoke-MergeUnit $j $one $request | Should -BeTrue
        Complete-ContentDelivery $j @($one)
        Write-SerializedChanges $j $next $report
        Get-Content "$TestDrive/serialized-changes.md" -Raw | Should -BeExactly $md
    }
}

Describe 'Composed merge granularity' {
    It 'groups repeat table contributions in order and never splits a linked tree' {
        $dir = New-Item -Path "$TestDrive/merge" -ItemType Directory -Force
        $file = Join-Path $dir 'merge-manifest.json'
        $composition = @{ root = $TestDrive }
        $entries = @('B','A','B' | ForEach-Object { @{ providerType = 'SqlTable'; table = $_ } })
        @{ entries = $entries } | ConvertTo-Json -Depth 8 | Set-Content $file
        (@(Get-MergeUnit $composition).name -join ',') | Should -Be 'sql/B,sql/A'
        $entries += @{ providerType = 'Content'; areaId = 1 }
        @{ entries = $entries } | ConvertTo-Json -Depth 8 | Set-Content $file
        $units = @(Get-MergeUnit $composition)
        $units.Count | Should -Be 1
        $units[0].name | Should -Be 'composition'
        $units[0].table | Should -BeNullOrEmpty
    }
}

Describe 'Serializer protection for editor-owned content' {
    BeforeEach {
        $target = @{ HostUrl = 'https://shop.invalid'; ApiKey = (ConvertTo-SecureString 'dummy' -AsPlainText -Force) }
        $linked = @(@{name='composition'; table=''})
        $tables = @(@{name='sql/A'; table='A'}, @{name='sql/B'; table='B'})
    }

    It 'blocks linked content and multiple SQL scopes on <version>' -ForEach @(
        @{version='1.0.8-beta'}, @{version='1.0.9-beta'}, @{version='1.1.0-alpha'}, @{version=''}, @{version='unreadable'}
    ) {
        Mock -ModuleName DeployCore Get-DwAppVersion { $version }
        { Assert-MergeSerializer @target -Units $linked } | Should -Throw '*verified Serializer*'
        { Assert-MergeSerializer @target -Units $tables } | Should -Throw '*verified Serializer*'
    }

    It 'allows a single verified <version> installation' -ForEach @(
        @{version='1.1.0-beta'}, @{version='1.1.0'}, @{version='1.2.0-beta'}
    ) {
        Mock -ModuleName DeployCore Get-DwAppVersion { $version }
        { Assert-MergeSerializer @target -Units $linked } | Should -Not -Throw
        { Assert-MergeSerializer @target -Units $tables } | Should -Not -Throw
    }

    It 'refuses an ambiguous installation instead of trusting the newest folder' {
        Mock -ModuleName DeployCore Invoke-DwApi {
            @{Code=200; Json=@{model=@{directories=@(
                @{name='Truvio.Commerce.Serializer.1.0.8-beta'},
                @{name='Truvio.Commerce.Serializer.1.1.0-beta'}
            )}}}
        }
        { Assert-MergeSerializer @target -Units $linked } | Should -Throw '*Multiple installed versions*'
    }

    It 'does not add an app lookup for an empty merge or a single SQL table' {
        Mock -ModuleName DeployCore Invoke-DwApi { throw 'unexpected host request' }
        Assert-MergeSerializer @target -Units @()
        Assert-MergeSerializer @target -Units @($tables[0])
        Should -Invoke -ModuleName DeployCore Invoke-DwApi -Times 0 -Exactly
    }
}
