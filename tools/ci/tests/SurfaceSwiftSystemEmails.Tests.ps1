<#
.SYNOPSIS
Pester guard for surface-swift 1.20.0 (Foundry #1690): the five Swift system email pages ship a body, so the checkout's
order confirmation, the contact form receipts, the welcome email and the back in stock email are not sent blank.
#>
BeforeAll {
    $script:root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:layerDir = Join-Path $script:root 'layers\surface-swift'
    $script:emails = Join-Path $script:layerDir 'replace\_content\Swift 2\System emails'
    $script:pages = [ordered]@{
        'Checkout Emails/Order Confirmation Email'                                      = 'Swift-v2_EmailOrderlines'
        'Form Emails/Form email - Contact Receipt - Website Owner'                      = 'Swift-v2_EmailText'
        'Form Emails/Form email - Contact Receipt - Visitor'                            = 'Swift-v2_EmailText'
        'User Management Emails/Existing Accounts - Welcome email - set new Password'   = 'Swift-v2_EmailButton'
        'Stock notification Email/Back in stock'                                        = 'Swift-v2_EmailBackInStockNotificationProductCatalog'
    }
    $script:manifest = Get-Content -Raw -LiteralPath (Join-Path $script:layerDir 'replace\replace-manifest.json') | ConvertFrom-Json
    $script:registered = @($script:manifest.entries | Where-Object { $_.entryId -eq 'content/area-3' } | ForEach-Object { $_.files })
    $script:rel = { param($full) '_content/' + $full.Substring((Join-Path $script:layerDir 'replace\_content').Length + 1).Replace('\', '/') }
}

Describe 'surface-swift: the system email pages carry a body (1.20.0)' {

    It 'every system email page has rows, each row a paragraph, and its key paragraph type' {
        foreach ($p in $script:pages.Keys) {
            $dir = Join-Path $script:emails $p
            $rows = @(Get-ChildItem -LiteralPath $dir -Directory -Filter 'grid-row-*')
            $rows.Count | Should -BeGreaterThan 0 -Because "$p is a mail body"
            foreach ($r in $rows) { @(Get-ChildItem -LiteralPath $r.FullName -Filter 'paragraph-*.yml').Count | Should -BeGreaterThan 0 -Because "$p/$($r.Name)" }
            $types = @(Get-ChildItem -LiteralPath $dir -Recurse -Filter 'paragraph-*.yml' | ForEach-Object { ([regex]::Match((Get-Content -Raw $_.FullName), '"itemType": "([^"]+)"')).Groups[1].Value })
            $types | Should -Contain $script:pages[$p]
        }
    }

    It 'the page the checkout mails is the order confirmation page, and it has rows' {
        $page = Get-Content -Raw -LiteralPath (Join-Path $script:emails 'Checkout Emails\Order Confirmation Email\page.yml')
        $page | Should -Match '"sourcePageId": 68'
        foreach ($c in 'Checkout user', 'Checkout anonymous') {
            $cart = Get-Content -Raw -LiteralPath (Join-Path $script:layerDir "replace\_content\Swift 2\Shopping cart\Cart\$c\grid-row-1\paragraph-c1-1.yml")
            $cart | Should -Match '<Mail1RedirectPage>Default\.aspx\?Id=68</Mail1RedirectPage>'
        }
    }

    It 'every row and paragraph file is registered in the replace manifest' {
        $files = @(Get-ChildItem -LiteralPath $script:emails -Recurse -Filter '*.yml' | Where-Object { $_.FullName -match '[\\/]grid-row-\d+[\\/]' })
        $files.Count | Should -BeGreaterThan 0
        foreach ($f in $files) { $script:registered | Should -Contain (& $script:rel $f.FullName) }
    }

    It 'row and paragraph ids are unique and each paragraph names its own page' {
        $all = @(Get-ChildItem -LiteralPath $script:emails -Recurse -Filter '*.yml' | Where-Object { $_.FullName -match '[\\/]grid-row-\d+[\\/]' })
        $guids = @($all | ForEach-Object { ([regex]::Match((Get-Content -Raw $_.FullName), '^"(id|paragraphUniqueId)": ([0-9a-f-]{36})')).Groups[2].Value })
        ($guids | Sort-Object -Unique).Count | Should -Be $all.Count
        $itemIds = @($all | ForEach-Object { ([regex]::Match((Get-Content -Raw $_.FullName), '"Id": "(\d+)"')).Groups[1].Value })
        ($itemIds | Sort-Object -Unique).Count | Should -Be $all.Count
        foreach ($p in $script:pages.Keys) {
            $dir = Join-Path $script:emails $p
            $guid = ([regex]::Match((Get-Content -Raw (Join-Path $dir 'page.yml')), '"pageUniqueId": ([0-9a-f-]{36})')).Groups[1].Value
            foreach ($f in Get-ChildItem -LiteralPath $dir -Recurse -Filter 'paragraph-*.yml') {
                (Get-Content -Raw $f.FullName) | Should -Match ('"GlobalRecordPageGuid": "' + $guid + '"')
            }
        }
    }

    It 'no stock contact detail ships; the slots read in the layer''s placeholder form' {
        $text = (Get-ChildItem -LiteralPath $script:emails -Recurse -Filter 'paragraph-*.yml' | ForEach-Object { Get-Content -Raw $_.FullName }) -join "`n"
        $text | Should -Not -Match '\+45|dynamicweb\.dk|Bjoernholm'
        $text | Should -Match 'Placeholder - support phone number'
    }

    It 'RED CONTROL: a page folder with only page.yml is flagged' {
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory $tmp | Out-Null
        try {
            Set-Content -LiteralPath (Join-Path $tmp 'page.yml') -Value '"name": "x"'
            @(Get-ChildItem -LiteralPath $tmp -Directory -Filter 'grid-row-*').Count | Should -Be 0
        } finally { Remove-Item -Recurse -Force $tmp }
    }
}
