<#
.SYNOPSIS
  Plays the storefront behaviour checks (account-functions.json) against a swift-demo site.
.DESCRIPTION
  The checks sign in as a sample persona and do what a customer does: reorder, invite a colleague, add a
  favourite with a quantity, open an order. They change the site (a cart, an invited user), so run them on a
  scratch or proving site, never on a customer demo. The browser runner is the Foundry's
  tools/demo-gate/flow-runner.mjs; passwords come from its git-ignored gate-secrets file and reach the runner
  through its environment only. Exit code 0 when every flow passes.
.PARAMETER Values
  Values for the {{name}} placeholders of a flow file, such as the page of a product without related products
  (product-functions.json). A flow with a placeholder that has no value is skipped and named.
.EXAMPLE
  pwsh tools/flows/Invoke-StorefrontFlows.ps1 -BaseUrl https://scratch.example -FoundryRoot <Foundry clone>
.EXAMPLE
  pwsh tools/flows/Invoke-StorefrontFlows.ps1 -BaseUrl https://scratch.example -FoundryRoot <Foundry clone> -FlowFile tools/flows/product-functions.json -Values @{ noRelationsProduct = '/en-us/shop/<group>/<product>' }
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$BaseUrl,
    [Parameter(Mandatory)][string]$FoundryRoot,
    [string]$FlowFile = (Join-Path $PSScriptRoot 'account-functions.json'),
    [string]$SecretsPath = (Join-Path $FoundryRoot 'config/gate-secrets.local.json'),
    [hashtable]$Values = @{},
    [string]$OutDir = (Join-Path ([IO.Path]::GetTempPath()) "storefront-flows-$([guid]::NewGuid().ToString('N'))")
)
$ErrorActionPreference = 'Stop'
$secrets = Get-Content -Raw -LiteralPath $SecretsPath | ConvertFrom-Json -AsHashtable
$buyer = "$($secrets['buyerPassword'])"
if (-not $buyer) { throw "no buyerPassword in $SecretsPath" }
$admin = if ($secrets['adminPersonaPassword']) { "$($secrets['adminPersonaPassword'])" } else { $buyer }
$credentials = @{ buyer = @{ username = 'TruvioBuyer'; password = $buyer }; accountAdmin = @{ username = 'TruvioAdmin'; password = $admin } }

$run = (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')
$text = (Get-Content -Raw -LiteralPath $FlowFile).Replace('{{run}}', $run)
foreach ($k in $Values.Keys) { $text = $text.Replace("{{$k}}", "$($Values[$k])") }
$flows = @()
foreach ($f in ($text | ConvertFrom-Json -AsHashtable).flows) {
    $missing = @([regex]::Matches(($f | ConvertTo-Json -Depth 16 -Compress), '\{\{(\w+)\}\}') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    if ($missing) { "[SKIP] $($f.name): no value for $($missing -join ', ') (-Values)"; continue }
    $flows += $f
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$config = Join-Path $OutDir 'flow-config.json'
$result = Join-Path $OutDir 'flow-result.json'
@{ baseUrl = $BaseUrl; ignoreHTTPSErrors = $true; flows = $flows } | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath $config -Encoding utf8

# node resolves playwright from the script's own folder, so the runner is copied beside an install
$nodeRoot = @($env:DW_PROBE_NODE_ROOT, (Join-Path $FoundryRoot 'tools/harness/.probe-node'), (Join-Path $FoundryRoot 'tools/demo-gate/.probe-node')) |
    Where-Object { $_ -and (Test-Path (Join-Path $_ 'node_modules/playwright/package.json')) } | Select-Object -First 1
if (-not $nodeRoot) { throw 'playwright not found: set DW_PROBE_NODE_ROOT to a folder that has it installed' }
$runner = Join-Path $nodeRoot 'flow-runner.mjs'
Copy-Item -LiteralPath (Join-Path $FoundryRoot 'tools/demo-gate/flow-runner.mjs') -Destination $runner -Force
try {
    $env:DEMOGATE_FLOW_CREDENTIALS = $credentials | ConvertTo-Json -Depth 4 -Compress
    & node $runner --config $config --out $result
} finally { $env:DEMOGATE_FLOW_CREDENTIALS = $null }

if (-not (Test-Path -LiteralPath $result)) { Write-Error 'the flow runner wrote no result'; exit 1 }
$res = Get-Content -Raw -LiteralPath $result | ConvertFrom-Json
foreach ($f in $res.flows) {
    "[$($f.result)] $($f.name)"
    if ($f.failedStep) { "       step $($f.failedStep.index) '$($f.failedStep.name)' at $($f.failedStep.url): $($f.failedStep.reason)" }
}
"$($res.status): $OutDir"
exit $(if ($res.status -eq 'PASS') { 0 } else { 1 })
