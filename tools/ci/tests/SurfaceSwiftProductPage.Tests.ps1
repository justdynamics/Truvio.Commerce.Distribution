<#
.SYNOPSIS
Pester (v5+) guard for surface-swift's two product page fixes (surface-swift 1.24.0): stock on the
product page and the related products list of a product without related products.

  pwsh -NoProfile -Command "Invoke-Pester -Path tools/ci/tests -CI"

Stock Swift 2.5.0 Paragraph/Swift-v2_ProductStock.cshtml renders only for ProductType.Stock and
renders nothing for a product marked never out of stock, so a bundle (BOM) and a product that can be
ordered at zero show no stock at all. Stock Swift 2.5.0 Paragraph/Swift-v2_RelatedProductsList.cshtml
posts an empty ProductvariantId for a product without related products, and the list service reads an
empty value as no filter, so the page lists any products ("6 out of 97"). The overrides fix both; this
test keeps the fixes in place when the layer is re-based on a later Swift release. The behaviour
checks on a site are tools/flows/product-functions.json.
#>

BeforeAll {
    $script:root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $script:layerDir = Join-Path $script:root 'layers\surface-swift'
    $script:layer = Get-Content -Raw -LiteralPath (Join-Path $script:layerDir 'layer.json') | ConvertFrom-Json
    $script:stockRel = 'Templates/Designs/Swift-v2/Paragraph/Swift-v2_ProductStock.cshtml'
    $script:relatedRel = 'Templates/Designs/Swift-v2/Paragraph/Swift-v2_RelatedProductsList.cshtml'
    $script:stockText = Get-Content -Raw -LiteralPath (Join-Path $script:layerDir ('files/' + $script:stockRel))
    $script:relatedText = Get-Content -Raw -LiteralPath (Join-Path $script:layerDir ('files/' + $script:relatedRel))

    # The stock state renders for a bundle as well as for a stock product.
    $script:rendersBom = { param($t) $t -match 'ProductType\.Bom' -and $t -match '@if \(hasStock && !hideStock\)' }
    # Nothing gates the state on NeverOutOfstock being false.
    $script:neverOutGate = { param($t) $t -match 'if \(!product\.NeverOutOfstock\)' }
    # The list is not posted for a product without related products.
    $script:emptyGuard = { param($t) $t -match 'bool noRelatedProducts = sourceType == "related-products" && relateFromProductIds\.Count == 0;' -and $t -match '@if \(noRelatedProducts && !Pageview\.IsVisualEditorMode\)' }
}

Describe 'surface-swift: the product page fixes stay in place' {

    It 'both overrides ship in files/ and are registered in files[] and placeholders[]' {
        foreach ($rel in $script:stockRel, $script:relatedRel) {
            Test-Path -LiteralPath (Join-Path $script:layerDir ('files/' + $rel)) -PathType Leaf | Should -BeTrue
            @($script:layer.files) | Should -Contain $rel
            $entry = @($script:layer.placeholders | Where-Object { $_.path -eq $rel })
            $entry.Count | Should -Be 1
            $entry[0].kind | Should -Be 'template'
        }
    }

    It 'a bundle shows its stock state' {
        & $script:rendersBom $script:stockText | Should -BeTrue
    }

    It 'a never-out-of-stock product shows its state, as available to order at zero' {
        & $script:neverOutGate $script:stockText | Should -BeFalse
        $script:stockText | Should -Match 'orderableAtZero \? Translate\("Available to order"\)'
    }

    It 'a product without related products gets no list, and no editor placeholder either' {
        & $script:emptyGuard $script:relatedText | Should -BeTrue
        $script:relatedText | Should -Match '@if \(noRelatedProducts && !Pageview\.IsVisualEditorMode\)\s*\{\s*@\*[^*]*\*@\s*\}\s*else if \(!Pageview\.IsVisualEditorMode\)'
    }

    It 'RED CONTROL: the checks flag the stock Swift 2.5.0 lines' {
        $stock = @(
            '@if (product is object && product.ProductType == Dynamicweb.Ecommerce.Products.ProductType.Stock && !hideStock)',
            '	if (!product.NeverOutOfstock)'
        ) -join "`r`n"
        & $script:rendersBom $stock | Should -BeFalse
        & $script:neverOutGate $stock | Should -BeTrue
        $related = @(
            '	string productIds = sourceType == "related-products" ? string.Join(",", relateFromProductIds) : product?.Id;',
            '}',
            '@if (!Pageview.IsVisualEditorMode)'
        ) -join "`r`n"
        & $script:emptyGuard $related | Should -BeFalse
    }
}
