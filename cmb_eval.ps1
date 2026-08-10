param([string]$JsFile, [string]$Target = 'u.ebank.cmbchina.com', [int]$Port = 9222, [string]$Out = '')
. "$PSScriptRoot\cdp.ps1"
Set-CdpPort $Port
try { Invoke-CdpActivate -TargetPrefix $Target } catch {}
Start-Sleep -Milliseconds 200
$expr = Get-Content -Raw -Encoding UTF8 "$PSScriptRoot\js\$JsFile"
$r = Invoke-CdpEval -TargetPrefix $Target -Expression $expr
$json = $r | ConvertTo-Json -Depth 10
if ($Out) { Set-Content -LiteralPath $Out -Value $json -Encoding UTF8; Write-Host "saved: $Out" }
else { $json }
