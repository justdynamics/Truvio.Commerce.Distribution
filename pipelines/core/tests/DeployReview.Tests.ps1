#Requires -Version 7.0
# Unit tests of the release review that need no host: the Serializer's dry-run log as findings, the
# catalogue of a composed tree, the classification into decisions, the decisions file, the Markdown a
# person reads, the keep header, and the file upload that leaves unchanged files alone.

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    Import-Module (Join-Path $PSScriptRoot '../DeployCore.psm1') -Force
    $script:Work = Join-Path ([System.IO.Path]::GetTempPath()) ("deployreview-tests-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $script:Work | Out-Null

    # A small replace tree: one page with a paragraph, two shipping rows.
    $script:Tree = Join-Path $script:Work 'replace'
    $cart = Join-Path $script:Tree '_content/Shop/Shopping cart/Cart'
    New-Item -ItemType Directory -Force -Path $cart, (Join-Path $script:Tree '_sql/EcomShippings') | Out-Null
    Set-Content -LiteralPath (Join-Path $cart 'page.yml') -Encoding utf8NoBOM -Value @('"pageUniqueId": 11111111-1111-1111-1111-111111111111', '"name": "Cart"', '"menuText": "Cart"')
    Set-Content -LiteralPath (Join-Path $cart 'paragraph-1.yml') -Encoding utf8NoBOM -Value @('"paragraphUniqueId": 22222222-2222-2222-2222-222222222222', '"itemType": "Swift-v2_Text"', '"header": "Intro"')
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomShippings/Express.yml') -Encoding utf8NoBOM -Value @('"ShippingId": "SHIP1"', '"ShippingName": "Express"')
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomShippings/Ground.yml') -Encoding utf8NoBOM -Value @('"ShippingId": "SHIP2"', '"ShippingName": "Ground"')
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomShippings/_meta.yml') -Encoding utf8NoBOM -Value @('"tableName": "EcomShippings"', '"keyColumns":', '- "ShippingId"', '"identityColumns":', '- "ShippingAutoId"')
    # A table whose files are named after the row's key, with and without a name column.
    New-Item -ItemType Directory -Force -Path (Join-Path $script:Tree '_sql/EcomCurrencies'), (Join-Path $script:Tree '_sql/EcomMethodCountryRelation') | Out-Null
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomCurrencies/EUR$$ENU.yml') -Encoding utf8NoBOM -Value @('"CurrencyCode": "EUR"', '"CurrencyLanguageId": "ENU"', '"CurrencyName": "Euro"')
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomCurrencies/_meta.yml') -Encoding utf8NoBOM -Value @('"keyColumns":', '- "CurrencyCode"', '- "CurrencyLanguageId"')
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomMethodCountryRelation/7.yml') -Encoding utf8NoBOM -Value @('"MethodCountryRelId": 7', '"MethodCountryRelCountryId": "DK"')
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomMethodCountryRelation/_meta.yml') -Encoding utf8NoBOM -Value @('"keyColumns":', '- "MethodCountryRelId"')
    # A table whose _meta.yml lists its key columns in another order than the alphabetical one the Serializer uses.
    New-Item -ItemType Directory -Force -Path (Join-Path $script:Tree '_sql/EcomStockLocationTranslations') | Out-Null
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomStockLocationTranslations/2$$ENU.yml') -Encoding utf8NoBOM -Value @('"StockLocationTranslationStockLocationId": 2', '"StockLocationTranslationLanguageId": "ENU"', '"StockLocationTranslationName": "Regional warehouse"')
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/EcomStockLocationTranslations/_meta.yml') -Encoding utf8NoBOM -Value @('"keyColumns":', '- "StockLocationTranslationStockLocationId"', '- "StockLocationTranslationLanguageId"')
    # A table that travels without a description: the Serializer names its rows by the primary key.
    New-Item -ItemType Directory -Force -Path (Join-Path $script:Tree '_sql/ScheduledTask') | Out-Null
    Set-Content -LiteralPath (Join-Path $script:Tree '_sql/ScheduledTask/Flow Scheduler.yml') -Encoding utf8NoBOM -Value @('"TaskId": 100540', '"TaskName": "Flow Scheduler"')
    $script:Catalog = Get-DocumentCatalog -ModeRoot $script:Tree

    # A small merge tree: a page with a paragraph, a page under it, and a number counter.
    $script:MergeTree = Join-Path $script:Work 'merge'
    $about = Join-Path $script:MergeTree '_content/Shop/Footer/About us'; $team = Join-Path $about 'Team'
    New-Item -ItemType Directory -Force -Path $team, (Join-Path $script:MergeTree '_sql/EcomNumbers') | Out-Null
    Set-Content -LiteralPath (Join-Path (Split-Path $about -Parent) 'page.yml') -Encoding utf8NoBOM -Value @('"pageUniqueId": 33333333-3333-3333-3333-333333333330', '"menuText": "Footer"')
    Set-Content -LiteralPath (Join-Path $about 'page.yml') -Encoding utf8NoBOM -Value @('"pageUniqueId": 33333333-3333-3333-3333-333333333333', '"menuText": "About us"')
    Set-Content -LiteralPath (Join-Path $about 'paragraph-1.yml') -Encoding utf8NoBOM -Value @('"paragraphUniqueId": 44444444-4444-4444-4444-444444444444', '"header": "Our story"')
    Set-Content -LiteralPath (Join-Path $team 'page.yml') -Encoding utf8NoBOM -Value @('"pageUniqueId": 55555555-5555-5555-5555-555555555555', '"menuText": "Team"')
    Set-Content -LiteralPath (Join-Path $team 'paragraph-1.yml') -Encoding utf8NoBOM -Value @('"paragraphUniqueId": 66666666-6666-6666-6666-666666666666', '"header": "Who we are"')
    Set-Content -LiteralPath (Join-Path $script:MergeTree '_sql/EcomNumbers/10.yml') -Encoding utf8NoBOM -Value @('"NumberId": "10"', '"NumberPrefix": "CREL"')
    Set-Content -LiteralPath (Join-Path $script:MergeTree '_sql/EcomNumbers/_meta.yml') -Encoding utf8NoBOM -Value @('"keyColumns":', '- "NumberId"')
    $script:MergeCatalog = Get-DocumentCatalog -ModeRoot $script:MergeTree
    $script:AboutGuid = '33333333-3333-3333-3333-333333333333'; $script:TeamGuid = '55555555-5555-5555-5555-555555555555'

    function New-Finding { param([string]$Kind, [string]$Action, [string]$Id, [string]$Table = '', [string[]]$Details = @())
        $d = [System.Collections.Generic.List[string]]::new(); foreach ($x in $Details) { $d.Add($x) }
        [pscustomobject]@{ kind = $Kind; action = $Action; id = $Id; table = $Table; details = $d } }
    $script:PageGuid = '11111111-1111-1111-1111-111111111111'
}

AfterAll {
    if ($script:Work -and (Test-Path -LiteralPath $script:Work)) { Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue }
}

Describe 'ConvertFrom-DryRunLog' {
    It 'reads content updates with their fields, creates, and table rows; counts what is unchanged' {
        $log = @(
            '[2026-12-10 00:00:00.000] [DRY-RUN] SKIP 33333333-3333-3333-3333-333333333333 (unchanged)'
            '[2026-12-10 00:00:00.001] [DRY-RUN] UPDATE 11111111-1111-1111-1111-111111111111:'
            "  MenuText: 'Basket' -> 'Cart'"
            "  Fields[Title]: 'Your basket' -> 'Cart'"
            "[2026-12-10 00:00:00.002] [DRY-RUN] CREATE page 44444444-4444-4444-4444-444444444444 ('New page')"
            '[2026-12-10 00:00:00.003] Deserializing 2 rows into EcomShippings (isDryRun=True)'
            '[2026-12-10 00:00:00.004]   Skipped Express (unchanged)'
            '[2026-12-10 00:00:00.005]   Updated Ground'
            '[2026-12-10 00:00:00.006]     [DRY-RUN] UPDATE [EcomShippings] SET [a]=? WHERE [k]=?'
        )
        $parsed = ConvertFrom-DryRunLog -Line $log
        @($parsed.findings).Count | Should -Be 3
        $parsed.findings[0].id | Should -Be $script:PageGuid
        $parsed.findings[0].action | Should -Be 'update'
        @($parsed.findings[0].details).Count | Should -Be 2
        $parsed.findings[1].action | Should -Be 'create'
        $parsed.findings[2].kind | Should -Be 'row'
        $parsed.findings[2].table | Should -Be 'EcomShippings'
        $parsed.findings[2].id | Should -Be 'Ground'
        $parsed.counts.unchanged | Should -Be 2
    }
    It 'reads what a merge would fill on a page, a paragraph and a row, and leaves out a counter it only raises' {
        $log = @(
            '[2026-12-10 08:22:38.023] [DRY-RUN] Merge-fill: page 33333333-3333-3333-3333-333333333333 (ID=104) - 2 would-fills'
            "[2026-12-10 08:22:38.023]   would fill [col=Active]: target=<unset> -> fill='True'"
            "[2026-12-10 08:22:38.023]   would fill [col=Description]: target=<unset> -> fill='We ship worldwide.'"
            '[2026-12-10 08:22:38.028] [DRY-RUN] Merge-fill: grid row a4a5dc9b-974d-497f-abc6-4c2bc16f6e1f (ID=269) - 0 scalar(s) would be filled, 6 left; sort and position kept, item fields filled only where empty'
            '[2026-12-10 08:22:38.030] [DRY-RUN] Merge-fill: paragraph 44444444-4444-4444-4444-444444444444 (ID=327) - 0 scalar(s) would be filled, 3 left; row, column and sort kept, item fields filled only where empty'
            "[2026-12-10 08:22:38.031]   would fill [col=Title]: target=<unset> -> fill='<h1>Delivery</h1>'"
            '[2026-12-10 08:22:38.040] [DRY-RUN] Merge-fill: page 55555555-5555-5555-5555-555555555555 (ID=105) - 0 would-fills'
            "[2026-12-10 08:22:38.050] [DRY-RUN] CREATE page 77777777-7777-7777-7777-777777777777 ('Cookie notice')"
            '[2026-12-10 08:22:38.100] Deserializing 3 rows into EcomNumbers (isDryRun=True)'
            "[2026-12-10 08:22:38.101]     would fill [EcomNumbers.NumberPrefix]: target=<unset> -> fill='CREL'"
            "[2026-12-10 08:22:38.101]     would fill [EcomNumbers.NumberPostFix]: target=<unset> -> fill=''"
            "[2026-12-10 08:22:38.101]     would fill [EcomNumbers.NumberEditable]: target=<unset> -> fill='False'"
            '[2026-12-10 08:22:38.101]   [DRY-RUN] Merge-fill: [EcomNumbers].10 - 3 would-fill'
            "[2026-12-10 08:22:38.102]     would raise [EcomNumbers.NumberCounter]: target='12' -> '3002'"
            '[2026-12-10 08:22:38.102]   [DRY-RUN] Merge-fill: [EcomNumbers].13 - 1 would-fill'
            '[2026-12-10 08:22:38.103]   Merge-fill: [EcomNumbers].18 - 0 filled, all set'
        )
        $r = ConvertFrom-DryRunLog -Line $log
        $fills = @($r.findings | Where-Object action -eq 'fill')
        $fills.Count | Should -Be 3
        $fills[0].id | Should -Be '33333333-3333-3333-3333-333333333333'
        $fills[0].details | Should -Be @("Active: 'False' -> 'True'", "Description: nothing -> 'We ship worldwide.'")
        $fills[1].id | Should -Be '44444444-4444-4444-4444-444444444444'
        $fills[1].details | Should -Be @("Title: nothing -> '<h1>Delivery</h1>'")
        $fills[2].table | Should -Be 'EcomNumbers'; $fills[2].id | Should -Be '10'
        $fills[2].details | Should -Be @("NumberPrefix: nothing -> 'CREL'")      # a fill that puts nothing in is no change
        @($r.findings | Where-Object action -eq 'create').Count | Should -Be 1
        $r.present.content | Should -BeTrue
        $r.present.tables | Should -Be @('EcomNumbers')
    }
    It 'says which tables of the tree the host already holds rows of' {
        $log = @(
            '[2026-12-10 00:00:00.000] Deserializing 2 rows into EcomShippings (isDryRun=True)'
            '[2026-12-10 00:00:00.001]   Skipped SHIP1 (unchanged)'
            '[2026-12-10 00:00:00.002]   Created SHIP2'
            '[2026-12-10 00:00:00.003] Deserializing 1 rows into EcomPayments (isDryRun=True)'
            '[2026-12-10 00:00:00.004]   Created PAY1'
        )
        $r = ConvertFrom-DryRunLog -Line $log
        $r.present.tables | Should -Be @('EcomShippings')
        $r.present.content | Should -BeFalse
    }
    It 'answers an empty log with no findings' {
        @((ConvertFrom-DryRunLog -Line @()).findings).Count | Should -Be 0
    }
}

Describe 'Get-DocumentCatalog' {
    It 'names a page by its path and a row by its table and file' {
        $script:Catalog.byGuid[$script:PageGuid].page | Should -Be 'Shopping cart / Cart'
        $script:Catalog.byGuid[$script:PageGuid].kind | Should -Be 'page'
        $script:Catalog.byGuid['22222222-2222-2222-2222-222222222222'].label | Should -Be 'Intro'
        $script:Catalog.rows['EcomShippings|Ground'].file | Should -Be '_sql/EcomShippings/Ground.yml'
        $script:Catalog.rows.ContainsKey('EcomShippings|_meta') | Should -BeFalse
    }
    It 'finds a row by the key the Serializer names it with, not only by its file name' {
        $script:Catalog.rows['EcomShippings|SHIP2'].file | Should -Be '_sql/EcomShippings/Ground.yml'
        $script:Catalog.rows['EcomShippings|SHIP2'].label | Should -Be 'Ground'
    }
    It 'names a row after its name column when its file is named after its key, and copes with a row that has no name' {
        $script:Catalog.rows['EcomCurrencies|EUR$$ENU'].label | Should -Be 'Euro'
        $script:Catalog.rows['EcomMethodCountryRelation|7'].label | Should -Be '7'
    }
    It 'finds a row of a table that travels without a description by its first column' {
        $script:Catalog.rows['ScheduledTask|100540'].file | Should -Be '_sql/ScheduledTask/Flow Scheduler.yml'
    }
    It 'finds a row whose key columns the Serializer joins in alphabetical order, not in the order of the table description' {
        $script:Catalog.rows['EcomStockLocationTranslations|ENU$$2'].file | Should -Be '_sql/EcomStockLocationTranslations/2$$ENU.yml'
        $script:Catalog.rows['EcomStockLocationTranslations|ENU$$2'].label | Should -Be 'Regional warehouse'
    }
}
Describe 'New-ReleaseReview' {
    It 'asks nothing when only the release changed a document' {
        $writes = @(New-Finding row update Ground EcomShippings)
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites $writes -Catalog $script:Catalog -ReleaseDiffers @('_sql/EcomShippings/Ground.yml')
        @($review.open).Count | Should -Be 0
        @($review.updates).Count | Should -Be 1
    }
    It 'asks once per table and once per page, however many rows and fields changed on the host' {
        $changed = @((New-Finding row update Ground EcomShippings), (New-Finding row update Express EcomShippings), (New-Finding content update $script:PageGuid '' @("MenuText: 'Basket' -> 'Cart'")),
                     (New-Finding content update '22222222-2222-2222-2222-222222222222' '' @("Fields[Text]: 'x' -> 'y'")))
        $review = New-ReleaseReview -HostChanged $changed -ReleaseWrites $changed -Catalog $script:Catalog
        @($review.open).Count | Should -Be 2
        ($review.open | Where-Object id -eq 'table:EcomShippings').label | Should -Be 'Shipping methods'
        @(($review.open | Where-Object id -eq 'table:EcomShippings').items).Count | Should -Be 2
        @(($review.open | Where-Object id -eq 'page:Shopping cart / Cart').items).Count | Should -Be 2
        ($review.open | ForEach-Object { $_.items } | ForEach-Object class | Sort-Object -Unique) | Should -Be 'host-change'
    }
    It 'tells a change on both sides from a change on the host alone' {
        $changed = @(New-Finding row update Ground EcomShippings)
        $review = New-ReleaseReview -HostChanged $changed -ReleaseWrites $changed -Catalog $script:Catalog -ReleaseDiffers @('_sql/EcomShippings/Ground.yml')
        $review.open[0].items[0].class | Should -Be 'both-changed'
    }
    It 'never asks about a document the release adds' {
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @(New-Finding row create Ground EcomShippings) -Catalog $script:Catalog
        @($review.open).Count | Should -Be 0
        @($review.created).Count | Should -Be 1
    }
    It 'asks about a row the release adds beside rows the host has, when no record says whether it is new or was removed there' {
        $present = [pscustomobject]@{ tables = @('EcomShippings'); content = $false }
        $review = New-ReleaseReview -HostChanged $null -ReleaseWrites @(New-Finding row create Ground EcomShippings) -Catalog $script:Catalog -Present $present
        $review.open[0].id | Should -Be 'table:EcomShippings'
        $review.open[0].items[0].class | Should -Be 'absent'
        @($review.created).Count | Should -Be 0
        # Kept, it is left out of the delivery: a keep header cannot stop a row from being created.
        $kept = New-ReleaseReview -HostChanged $null -ReleaseWrites @(New-Finding row create Ground EcomShippings) -Catalog $script:Catalog -Present $present -Decisions @([pscustomobject]@{ id = 'table:EcomShippings'; decision = 'keep'; fingerprint = ''; by = 'A'; why = 'B' })
        $kept.keepKeys[0].omit | Should -BeTrue
        $kept.keepKeys[0].key | Should -Be '_sql/EcomShippings/Ground.yml'
    }
    It 'does not ask about what the release adds where the host holds nothing of it yet' {
        $present = [pscustomobject]@{ tables = @('EcomPayments'); content = $false }
        $review = New-ReleaseReview -HostChanged $null -ReleaseWrites @((New-Finding row create Ground EcomShippings), (New-Finding content create $script:PageGuid)) -Catalog $script:Catalog -Present $present
        @($review.open).Count | Should -Be 0
        @($review.created).Count | Should -Be 2
    }
    It 'asks once about a missing page and everything under it, at the topmost page that is missing' {
        $present = [pscustomobject]@{ tables = @(); content = $true }
        $writes = @((New-Finding content create $script:AboutGuid), (New-Finding content create '44444444-4444-4444-4444-444444444444'), (New-Finding content create $script:TeamGuid), (New-Finding content create '66666666-6666-6666-6666-666666666666'))
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog -MergePresent $present
        @($review.open).Count | Should -Be 1
        $review.open[0].id | Should -Be 'page:Footer / About us'
        $review.open[0].items.Count | Should -Be 4
        @($review.open[0].items | Where-Object { $_.item -like 'Team: *' }).Count | Should -Be 2
    }
    It 'on the backfill, asks before a merge fills a value on a page the host has, and keeps the merge document when told to' {
        $fill = New-Finding content fill $script:AboutGuid -Details @("Active: 'False' -> 'True'")
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites @($fill) -MergeCatalog $script:MergeCatalog
        $review.open[0].id | Should -Be 'page:Footer / About us'
        $review.open[0].items[0].class | Should -Be 'merge-fill'
        $kept = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites @($fill) -MergeCatalog $script:MergeCatalog -Decisions @([pscustomobject]@{ id = 'page:Footer / About us'; decision = 'keep'; fingerprint = ''; by = 'A'; why = 'B' })
        @($kept.open).Count | Should -Be 0
        $kept.keepKeys[0].source | Should -Be 'merge'
        $kept.keepKeys[0].omit | Should -BeFalse
        $kept.keepKeys[0].key | Should -Be '_content/Shop/Footer/About us/page.yml'
        $kept.seeded.kept | Should -Be 0
    }
    It 'seeds once: on a host that was seeded before, a merge fills nothing and asks nothing' {
        $all = @(Get-MergeDocumentKey -ModeRoot $script:MergeTree)
        $writes = @((New-Finding content fill $script:AboutGuid -Details @("Active: 'False' -> 'True'")), (New-Finding row fill 10 EcomNumbers -Details @("NumberPrefix: nothing -> 'CREL'")))
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog -MergeDelivered $all
        @($review.open).Count | Should -Be 0
        # Every merge document the host has is delivered with the header that leaves it as it is.
        @($review.keepKeys | Where-Object { $_.seeded -and -not $_.omit } | ForEach-Object key | Sort-Object) | Should -Be @(@($script:MergeCatalog.files.Keys | Where-Object { $_ -notlike '*_meta.yml' }) | Sort-Object)
        $review.seeded.kept | Should -Be 6
        $review.seeded.held | Should -Be 2
    }
    It 'seeds once: a row whose counter a delivery only ever raises is merged as before' {
        $all = @(Get-MergeDocumentKey -ModeRoot $script:MergeTree)
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites @() -MergeCatalog $script:MergeCatalog -MergeDelivered $all -RaiseOnlyTable @('EcomNumbers')
        @($review.keepKeys | Where-Object { $_.key -like '_sql/EcomNumbers/*' }).Count | Should -Be 0
        $review.seeded.kept | Should -Be 5
        # A text somebody emptied on such a row is asked about, as on the backfill.
        $asks = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites @(New-Finding row fill 10 EcomNumbers -Details @("NumberPrefix: nothing -> 'CREL'")) -MergeCatalog $script:MergeCatalog -MergeDelivered $all -RaiseOnlyTable @('EcomNumbers')
        $asks.open[0].items[0].class | Should -Be 'merge-fill'
    }
    It 'seeds once: a page an earlier delivery brought and the host removed stays away, with what is under it, unasked' {
        $all = @(Get-MergeDocumentKey -ModeRoot $script:MergeTree | Where-Object { $_ -ne '66666666-6666-6666-6666-666666666666' })
        # The dry run names the page it would create and not the paragraphs and pages under it.
        $writes = @(New-Finding content create $script:AboutGuid)
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog -MergeDelivered $all -MergePresent ([pscustomobject]@{ tables = @(); content = $true })
        @($review.open).Count | Should -Be 0
        @($review.created).Count | Should -Be 0
        @($review.keepKeys | Where-Object omit | ForEach-Object key) | Should -Contain '_content/Shop/Footer/About us/page.yml'
        $review.seeded.removed | Should -Be 4      # the page, its paragraph, the page under it and what is on that page
        $review.seeded.kept | Should -Be 2
    }
    It 'seeds once: a page the host never received is added under a page it has, and a new paragraph on a page it has is not' {
        # Delivered before: the footer, About us and its paragraph. New in this release: the page Team, and a paragraph on About us.
        $extra = Join-Path $script:MergeTree '_content/Shop/Footer/About us/paragraph-2.yml'
        Set-Content -LiteralPath $extra -Encoding utf8NoBOM -Value @('"paragraphUniqueId": 88888888-8888-8888-8888-888888888888', '"header": "New in this release"')
        try {
            $catalog = Get-DocumentCatalog -ModeRoot $script:MergeTree
            $delivered = @('33333333-3333-3333-3333-333333333330', $script:AboutGuid, '44444444-4444-4444-4444-444444444444', 'EcomNumbers|10')
            $writes = @((New-Finding content create $script:TeamGuid), (New-Finding content create '66666666-6666-6666-6666-666666666666'), (New-Finding content create '88888888-8888-8888-8888-888888888888'))
            $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $catalog -MergeDelivered $delivered
            @($review.open).Count | Should -Be 0
            @($review.created).Count | Should -Be 2
            $new = $review.keepKeys | Where-Object key -eq '_content/Shop/Footer/About us/paragraph-2.yml'
            $new.omit | Should -BeTrue
            @($review.keepKeys | Where-Object { $_.key -like '*/Team/*' }).Count | Should -Be 0
        } finally { Remove-Item -LiteralPath $extra -Force }
    }
    It 'seeds once: more new starter pages than a feature brings is one question, and a keep leaves them all out' {
        $delivered = @('33333333-3333-3333-3333-333333333330', 'EcomNumbers|10')
        $writes = @((New-Finding content create $script:AboutGuid), (New-Finding content create '44444444-4444-4444-4444-444444444444'), (New-Finding content create $script:TeamGuid), (New-Finding content create '66666666-6666-6666-6666-666666666666'))
        $few = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog -MergeDelivered $delivered
        @($few.open).Count | Should -Be 0
        @($few.created).Count | Should -Be 4
        $many = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog -MergeDelivered $delivered -SeedPageLimit 1
        @($many.open).Count | Should -Be 1
        $many.open[0].id | Should -Be 'merge:seed'
        $many.open[0].items.Count | Should -Be 4
        (Format-ReleaseReview -Review $many -HostUrl 'https://shop.example.com' -Environment 'production') | Should -Match '\*\*2 pages\*\* of starter content \(such as Footer / About us, Footer / About us / Team\)'
        $kept = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog -MergeDelivered $delivered -SeedPageLimit 1 -Decisions @([pscustomobject]@{ id = 'merge:seed'; decision = 'keep'; fingerprint = ''; by = 'A'; why = 'B' })
        @($kept.open).Count | Should -Be 0
        @($kept.keepKeys | Where-Object { $_.omit -and -not $_.seeded }).Count | Should -Be 4
    }
    It 'leaves a document both trees carry to the release, and keeps its merge half when a decision keeps the page' {
        $entry = [pscustomobject]@{ kind = 'page'; file = '_content/Shop/Shopping cart/Cart/page.yml'; table = ''; label = 'Cart'; page = 'Shopping cart / Cart'; area = 'Shop' }
        $both = @{ byGuid = @{ $script:PageGuid = $entry }; rows = @{}; files = @{ $entry.file = $entry } }
        $fill = New-Finding content fill $script:PageGuid -Details @("Description: nothing -> 'Your cart'")
        # Not seeded once: the replace tree writes the page on every delivery, so the merge fills it as before, unasked.
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites @($fill) -MergeCatalog $both -MergeDelivered @($script:PageGuid)
        @($review.open).Count | Should -Be 0
        @($review.keepKeys).Count | Should -Be 0
        # A decision that keeps the page keeps it in both trees.
        $kept = New-ReleaseReview -HostChanged @(New-Finding content update $script:PageGuid -Details @("MenuText: 'Basket' -> 'Cart'")) -ReleaseWrites @(New-Finding content update $script:PageGuid -Details @("MenuText: 'Basket' -> 'Cart'")) -Catalog $script:Catalog `
            -MergeWrites @($fill) -MergeCatalog $both -MergeDelivered @($script:PageGuid) -Decisions @([pscustomobject]@{ id = 'page:Shopping cart / Cart'; decision = 'keep'; fingerprint = ''; by = 'A'; why = 'B' })
        @($kept.keepKeys | ForEach-Object source | Sort-Object) | Should -Be @('database', 'merge')
    }
    It 'lists every difference as of unknown origin when the host carries no record' {
        $review = New-ReleaseReview -HostChanged $null -ReleaseWrites @(New-Finding row update Ground EcomShippings) -Catalog $script:Catalog
        $review.hasRecord | Should -BeFalse
        $review.open[0].items[0].class | Should -Be 'unknown-origin'
    }
    It 'applies a keep decision and names the documents to leave alone' {
        $changed = @(New-Finding row update Ground EcomShippings)
        $decisions = @([pscustomobject]@{ id = 'table:EcomShippings'; decision = 'keep'; fingerprint = ''; by = 'Ann'; why = 'priced locally' })
        $review = New-ReleaseReview -HostChanged $changed -ReleaseWrites $changed -Catalog $script:Catalog -Decisions $decisions
        @($review.open).Count | Should -Be 0
        @($review.keepKeys).Count | Should -Be 1
        $review.keepKeys[0].key | Should -Be '_sql/EcomShippings/Ground.yml'
        $review.keepKeys[0].source | Should -Be 'database'
    }
    It 'takes a release decision only for the difference it was made for' {
        $changed = @(New-Finding row update Ground EcomShippings)
        $first = New-ReleaseReview -HostChanged $changed -ReleaseWrites $changed -Catalog $script:Catalog
        $ok = @([pscustomobject]@{ id = 'table:EcomShippings'; decision = 'release'; fingerprint = $first.open[0].fingerprint; by = 'Ann'; why = 'agreed' })
        @((New-ReleaseReview -HostChanged $changed -ReleaseWrites $changed -Catalog $script:Catalog -Decisions $ok).open).Count | Should -Be 0
        $more = @($changed) + @(New-Finding row update Express EcomShippings)
        $later = New-ReleaseReview -HostChanged $more -ReleaseWrites $more -Catalog $script:Catalog -Decisions $ok
        @($later.open).Count | Should -Be 1
        $later.open[0].state | Should -Be 'stale'
        @($later.keepKeys).Count | Should -Be 0
    }
    It 'lets one keep cover a family of places, and reports a decision that matched nothing' {
        $changed = @((New-Finding row update Ground EcomShippings), (New-Finding content update $script:PageGuid))
        $decisions = @([pscustomobject]@{ id = 'page:Shopping cart*'; decision = 'keep'; fingerprint = ''; by = 'Ann'; why = 'ours' },
                       [pscustomobject]@{ id = 'table:EcomPayments'; decision = 'keep'; fingerprint = ''; by = 'Ann'; why = 'ours' })
        $review = New-ReleaseReview -HostChanged $changed -ReleaseWrites $changed -Catalog $script:Catalog -Decisions $decisions
        @($review.open).Count | Should -Be 1
        $review.open[0].id | Should -Be 'table:EcomShippings'
        @($review.unused).Count | Should -Be 1
        $review.unused[0].id | Should -Be 'table:EcomPayments'
    }
    It 'carries settings and files as decisions of their own' {
        $items = @([pscustomobject]@{ group = 'setting:/Globalsettings/Ecom/X'; groupLabel = 'Setting: X'; item = '/Globalsettings/Ecom/X'; class = 'host-change'; details = @("on this host 'False', the solution sets 'True'"); key = '/Globalsettings/Ecom/X'; source = 'setting' },
                   [pscustomobject]@{ group = 'files:Templates/Designs'; groupLabel = 'Files in Templates/Designs'; item = 'a.cshtml'; class = 'update'; details = @(); key = 'Templates/Designs/a.cshtml'; source = 'file' })
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -Items $items
        @($review.open).Count | Should -Be 1
        $review.open[0].source | Should -Be 'setting'
        @($review.updates).Count | Should -Be 1
    }
    It 'asks once per table about rows it cannot compare, and a keep leaves every one of them alone' {
        $items = @('Euro', 'Pound', 'Krone' | ForEach-Object { [pscustomobject]@{ group = 'table:EcomCurrencies'; groupLabel = 'Currencies and exchange rates'; item = $_; class = 'unseen'; details = @(); key = "_sql/EcomCurrencies/$_.yml"; source = 'database' } })
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -Items $items
        @($review.open).Count | Should -Be 1
        $text = Format-ReleaseReview -Review $review -HostUrl 'https://shop.example' -Environment 'production'
        $text | Should -Match '3 rows that cannot be compared'
        $text | Should -Match 'Euro, Pound, Krone'
        $keep = @([pscustomobject]@{ id = 'table:EcomCurrencies'; decision = 'keep'; fingerprint = ''; by = 'Ann'; why = 'finance sets the rates' })
        $kept = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -Items $items -Decisions $keep
        @($kept.open).Count | Should -Be 0
        @($kept.keepKeys).Count | Should -Be 3
    }
    It 'reports a kept row it found no document for, so the delivery can stop instead of overwriting it' {
        $writes = @((New-Finding -Kind row -Action update -Id 'SHIP2' -Table 'EcomShippings'), (New-Finding -Kind row -Action update -Id 'SHIP404' -Table 'EcomShippings'))
        $keep = @([pscustomobject]@{ id = 'table:EcomShippings'; decision = 'keep'; fingerprint = ''; by = 'Ann'; why = 'owned on production' })
        $review = New-ReleaseReview -HostChanged $null -ReleaseWrites $writes -Catalog $script:Catalog -Decisions $keep
        @($review.keepKeys).Count | Should -Be 1
        @($review.unkept).Count | Should -Be 1
        $review.unkept[0].item | Should -Be 'SHIP404'
    }
    It 'asks once about a website the host already has, whose name and settings every delivery writes unseen' {
        $items = @([pscustomobject]@{ group = 'website:1'; groupLabel = "Website 'Northgate shop'"; item = 'its name and settings'; class = 'unwatched'; details = @("Name: 'Northgate shop' -> 'Swift 2'"); key = '_content/Swift 2/area.yml'; source = 'database' })
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -Items $items
        @($review.open).Count | Should -Be 1
        $text = Format-ReleaseReview -Review $review -HostUrl 'https://shop.example' -Environment 'production'
        $text | Should -Match "Website 'Northgate shop'"
        $text | Should -Match "here 'Northgate shop', in the release 'Swift 2'"
        $keep = @([pscustomobject]@{ id = 'website:1'; decision = 'keep'; fingerprint = ''; by = 'Ann'; why = 'renamed on production' })
        $kept = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -Items $items -Decisions $keep
        @($kept.open).Count | Should -Be 0
        @($kept.keepKeys | ForEach-Object { $_.key }) | Should -Contain '_content/Swift 2/area.yml'
    }
}

Describe 'Read-ReleaseDecision' {
    It 'reads the decisions of one environment' {
        $path = Join-Path $script:Work 'decisions.json'
        @{ decisions = @(@{ environment = 'production'; id = 'table:EcomShippings'; decision = 'keep'; by = 'Ann'; why = 'ours' }, @{ environment = 'acceptance'; id = 'table:EcomPayments'; decision = 'keep'; by = 'Ann'; why = 'ours' }, @{ id = 'setting:/x'; decision = 'keep'; by = 'Ann'; why = 'everywhere' }) } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path -Encoding utf8NoBOM
        $read = Read-ReleaseDecision -Path $path -Environment production
        $read.problems | Should -BeNullOrEmpty
        @($read.decisions | ForEach-Object id) | Should -Be @('table:EcomShippings', 'setting:/x')
    }
    It 'refuses a decision without a name and a reason, a release without a fingerprint, and a release for a family' {
        $path = Join-Path $script:Work 'bad.json'
        @{ decisions = @(@{ id = 'table:A'; decision = 'keep' }, @{ id = 'table:B'; decision = 'release'; by = 'Ann'; why = 'x' }, @{ id = 'table:*'; decision = 'release'; fingerprint = 'abc'; by = 'Ann'; why = 'x' }, @{ id = 'table:C'; decision = 'maybe'; by = 'Ann'; why = 'x' }) } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path -Encoding utf8NoBOM
        @((Read-ReleaseDecision -Path $path -Environment production).problems).Count | Should -Be 4
    }
    It 'answers a missing file with no decisions and no problems' {
        $read = Read-ReleaseDecision -Path (Join-Path $script:Work 'none.json') -Environment production
        @($read.decisions).Count | Should -Be 0
        @($read.problems).Count | Should -Be 0
    }
}

Describe 'Format-ReleaseReview' {
    It 'puts the open decisions first, in words, with the id and fingerprint to answer with' {
        $changed = @((New-Finding row update Ground EcomShippings), (New-Finding content update $script:PageGuid '' @("MenuText: 'Basket' -> 'Cart'")))
        $review = New-ReleaseReview -HostChanged $changed -ReleaseWrites $changed -Catalog $script:Catalog
        $text = Format-ReleaseReview -Review $review -HostUrl 'https://shop.example.com' -Environment production
        $text | Should -Match '\*\*2 decisions are open\.\*\*'
        $text | Should -Match '### 1\. '
        $text | Should -Match 'Shipping methods'
        $text | Should -Match 'Page: Shopping cart / Cart'
        $text | Should -Match "MenuText: here 'Basket', in the release 'Cart'"
        $text | Should -Match ([regex]::Escape($review.open[0].fingerprint))
        $text | Should -Match 'release-decisions\.json'
        $text | Should -Not -Match "[–—]"
    }
    It 'tells many rows that carry no detail in one line instead of one line each' {
        $rows = @(1..12 | ForEach-Object { New-Finding row update "CUR$_`$`$ENU" EcomCurrencies })
        $text = Format-ReleaseReview -Review (New-ReleaseReview -HostChanged $null -ReleaseWrites $rows -Catalog $script:Catalog) -HostUrl 'https://shop.example' -Environment 'production'
        $text | Should -Match '\*\*12 items\*\* \(such as CUR1 / ENU, CUR2 / ENU'
        @($text -split "`n" | Where-Object { $_ -match '^- \*\*CUR' }).Count | Should -Be 0
    }
    It 'says in words what the backfill would do to a page that was switched off or emptied' {
        $writes = @((New-Finding content fill $script:AboutGuid -Details @("Active: 'False' -> 'True'")), (New-Finding content fill '44444444-4444-4444-4444-444444444444' -Details @("Title: nothing -> 'Our story'")))
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog
        $md = Format-ReleaseReview -Review $review -HostUrl 'https://shop.example.com' -Environment 'production'
        $md | Should -Match 'switched off here; the delivery would switch it on again'
        $md | Should -Match "Title: here nothing, in the release 'Our story'"
    }
    It 'says that starter content is not delivered again, and how much of it stays as it is or stays away' {
        $writes = @((New-Finding content fill $script:AboutGuid -Details @("Active: 'False' -> 'True'")), (New-Finding content create $script:TeamGuid), (New-Finding content create '66666666-6666-6666-6666-666666666666'))
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog -MergeWrites $writes -MergeCatalog $script:MergeCatalog -MergeDelivered @(Get-MergeDocumentKey -ModeRoot $script:MergeTree)
        $md = Format-ReleaseReview -Review $review -HostUrl 'https://shop.example.com' -Environment 'production'
        $md | Should -Match '\*\*No decision is open\.\*\*'
        $md | Should -Match 'Starter content is added once and not delivered again: 4 pages, page parts and rows that are on this host stay as they are here, and 2 that an earlier delivery brought and that are gone from this host stay away\. 1 of them has a value that is empty or switched off here where the release has one; that stays as it is here\.'
    }
    It 'says so when nothing is open' {
        $review = New-ReleaseReview -HostChanged @() -ReleaseWrites @() -Catalog $script:Catalog
        Format-ReleaseReview -Review $review -HostUrl 'https://shop.example.com' -Environment production | Should -Match 'No decision is open'
    }
    It 'stays short when very many places differ' {
        $many = 1..60 | ForEach-Object { New-Finding row update "row$_" "Table$_" }
        $review = New-ReleaseReview -HostChanged $many -ReleaseWrites $many -Catalog $script:Catalog
        $text = Format-ReleaseReview -Review $review -HostUrl 'https://shop.example.com' -Environment production
        @([regex]::Matches($text, '(?m)^### \d+\. ')).Count | Should -Be 25
        $text | Should -Match 'And 35 more'
    }
}

Describe 'Set-DocumentKeep' {
    It 'adds the ownership header as the first key of a document that has none' {
        $path = Join-Path $script:Work 'keep-a.yml'
        Set-Content -LiteralPath $path -Encoding utf8NoBOM -Value @('"ShippingId": "SHIP2"', '"ShippingName": "Ground"')
        Set-DocumentKeep -Path $path
        $lines = Get-Content -LiteralPath $path
        $lines[0] | Should -Be 'ownership:'
        $lines[1] | Should -Be '  mode: replace'
        $lines[2] | Should -Be '  onExisting: keep'
        $lines[3] | Should -Be '"ShippingId": "SHIP2"'
    }
    It 'changes onExisting in a header that is already there and keeps its mode' {
        $path = Join-Path $script:Work 'keep-b.yml'
        Set-Content -LiteralPath $path -Encoding utf8NoBOM -Value @('ownership:', '  mode: replace', '  onExisting: overwrite', '"ShippingId": "SHIP2"')
        Set-DocumentKeep -Path $path
        $lines = Get-Content -LiteralPath $path
        $lines | Should -Be @('ownership:', '  mode: replace', '  onExisting: keep', '"ShippingId": "SHIP2"')
    }
}

Describe 'Send-DwTree with the record of the last delivery' {
    BeforeAll {
        $script:Files = Join-Path $script:Work 'files'
        New-Item -ItemType Directory -Force -Path (Join-Path $script:Files 'Templates') | Out-Null
        Set-Content -LiteralPath (Join-Path $script:Files 'Templates/a.cshtml') -Value 'a' -Encoding utf8NoBOM
        Set-Content -LiteralPath (Join-Path $script:Files 'Templates/b.cshtml') -Value 'b' -Encoding utf8NoBOM
        Set-Content -LiteralPath (Join-Path $script:Files 'Templates/c.cshtml') -Value 'c' -Encoding utf8NoBOM
        $script:Key = ConvertTo-SecureString -String 'k' -AsPlainText -Force
        $script:HashA = (Get-FileHash -LiteralPath (Join-Path $script:Files 'Templates/a.cshtml') -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    It 'sends only what the release changed, leaves a kept file alone and records both' {
        Mock -ModuleName DeployCore Send-DwFiles { return @{ ok = $true; detail = 'sent' } }
        $known = @{ 'Templates/a.cshtml' = $script:HashA; 'Templates/b.cshtml' = 'an-older-hash' }
        $sent = @{}
        $r = Send-DwTree -HostUrl 'https://x.example.com' -ApiKey $script:Key -LocalRoot $script:Files -RemoteRoot '' -Report (New-DeployReport -WorkDir (Join-Path $script:Work 'tree')) -Known $known -Keep @('Templates/c.cshtml') -Sent $sent
        $r.ok | Should -BeTrue
        $r.files | Should -Be 1
        $r.unchanged | Should -Be 1
        $r.kept | Should -Be 1
        $sent.Keys | Sort-Object | Should -Be @('Templates/b.cshtml', 'Templates/c.cshtml')
        Should -Invoke -ModuleName DeployCore Send-DwFiles -Times 1 -Exactly -ParameterFilter { @($FilePath).Count -eq 1 -and $FilePath[0] -like '*b.cshtml' }
    }
    It 'sends everything when there is no record' {
        Mock -ModuleName DeployCore Send-DwFiles { return @{ ok = $true; detail = 'sent' } }
        $r = Send-DwTree -HostUrl 'https://x.example.com' -ApiKey $script:Key -LocalRoot $script:Files -RemoteRoot '' -Report (New-DeployReport -WorkDir (Join-Path $script:Work 'tree2'))
        $r.files | Should -Be 3
    }
}

Describe 'Test-CriticalPath with a kept page' {
    It 'warns, and does not fail, when the address of a page a decision keeps does not answer' {
        Mock -ModuleName DeployCore Invoke-WebRequest { [pscustomobject]@{ StatusCode = 404 } }
        $report = New-DeployReport -WorkDir (Join-Path $script:Work 'paths')
        $ok = Test-CriticalPath -HostUrl 'https://x.example.com' -Report $report -Path '/en-us/sign-in/sign-in', '/en-us/shop' -KeptDocument '_content/Swift 2/Sign in/Sign in/page.yml', '_sql/EcomShippings/Ground.yml'
        $ok | Should -BeFalse
        ($report.rows | Where-Object step -eq 'path:/en-us/sign-in/sign-in').result | Should -Be 'WARN'
        ($report.rows | Where-Object step -eq 'path:/en-us/shop').result | Should -Be 'FAIL'
    }
}
Describe 'Get-DeliveryFileMap' {
    It 'lets the last layer that ships a path win' {
        $one = Join-Path $script:Work 'layer-one/Templates'; $two = Join-Path $script:Work 'layer-two/Templates'
        New-Item -ItemType Directory -Force -Path $one, $two | Out-Null
        Set-Content -LiteralPath (Join-Path $one 'x.cshtml') -Value 'one' -Encoding utf8NoBOM
        Set-Content -LiteralPath (Join-Path $two 'x.cshtml') -Value 'two' -Encoding utf8NoBOM
        $plan = [pscustomobject]@{ swiftRelease = [pscustomobject]@{ tag = 'v0' }; layers = @(
            [pscustomobject]@{ name = 'one'; role = 'edition'; trees = [ordered]@{ files = (Split-Path $one) } },
            [pscustomobject]@{ name = 'two'; role = 'solution'; trees = [ordered]@{ files = (Split-Path $two) } }) }
        $map = Get-DeliveryFileMap -Plan $plan -HostFilesMode none
        $map.Count | Should -Be 1
        $map['templates/X.cshtml'].local | Should -Be (Join-Path $two 'x.cshtml')
        $map['Templates/x.cshtml'].from | Should -Be 'the solution'
    }
}
