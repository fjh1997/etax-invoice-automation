param([int]$Port = 9222)
. "$PSScriptRoot\cdp.ps1"
Set-CdpPort $Port
try {
    $r1 = Invoke-CdpEval -TargetPrefix 'net-internals' -Expression "(() => { const b1 = document.getElementById('sockets-view-close-idle-button'); const b2 = document.getElementById('sockets-view-flush-button'); if (b1) b1.click(); if (b2) b2.click(); return { ok: !!(b1 && b2), b1: !!b1, b2: !!b2 }; })()"
    $r1.value | ConvertTo-Json -Compress
} catch {
    Write-Host "FLUSH FAILED: $_"
}
