param([Parameter(Mandatory=$true)][string]$JsFile, [string]$Target = 'u.ebank.cmbchina.com/CmbBank_FB/UI/Login/Index.aspx', [int]$Port = 9222, [string]$Out = '', [string]$Var = '', [switch]$NoActivate)
. "$PSScriptRoot\cdp.ps1"
Set-CdpPort $Port
if (-not $NoActivate) {
    try { Invoke-CdpActivate -TargetPrefix $Target } catch {}
    Start-Sleep -Milliseconds 200
}
$expr = Get-Content -Raw -Encoding UTF8 "$PSScriptRoot\js\$JsFile"
foreach ($pair in ($Var -split ';' | Where-Object { $_ })) {
    $i = $pair.IndexOf('=')
    $expr = $expr.Replace($pair.Substring(0, $i), $pair.Substring($i + 1))
}
$r = Invoke-CdpEval -TargetPrefix $Target -Expression $expr
$json = $r | ConvertTo-Json -Depth 12
if ($Out) { Set-Content -LiteralPath $Out -Value $json -Encoding UTF8; Write-Host "saved: $Out" }
else { $json }
