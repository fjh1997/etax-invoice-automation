# CDP helper for Edge/Chrome remote debugging (PowerShell 7)
# 用法: Import-Module ./cdp.ps1; Set-CdpPort 9222
$script:CdpPort = 9222

function Set-CdpPort { param([int]$Port) $script:CdpPort = $Port }
function Get-CdpPort { return $script:CdpPort }

function Get-CdpTargets {
    param([string]$Filter = "")
    $list = Invoke-RestMethod -Uri "http://127.0.0.1:$($script:CdpPort)/json/list" -TimeoutSec 10
    if ($Filter) { $list = $list | Where-Object { $_.url -like "*$Filter*" -or $_.id -like "$Filter*" } }
    return $list
}

function Connect-CdpTarget {
    param([string]$TargetPrefix)
    $list = Invoke-RestMethod -Uri "http://127.0.0.1:$($script:CdpPort)/json/list" -TimeoutSec 10
    $t = $list | Where-Object { $_.id -like "$TargetPrefix*" } | Select-Object -First 1
    if (-not $t) { $t = $list | Where-Object { $_.url -like "*$TargetPrefix*" -and $_.type -eq 'page' } | Select-Object -First 1 }
    if (-not $t) { throw "target not found: $TargetPrefix" }
    $wsUrl = $t.webSocketDebuggerUrl
    $ws = [System.Net.WebSockets.ClientWebSocket]::new()
    $null = $ws.ConnectAsync([Uri]$wsUrl, [System.Threading.CancellationToken]::None).GetAwaiter().GetResult()
    return @{ ws = $ws; target = $t; id = [ref]0 }
}

function Send-CdpMessage {
    param($Conn, [string]$Method, $Params = @{}, [string]$SessionId = $null)
    $Conn.id.Value = $Conn.id.Value + 1
    $curId = $Conn.id.Value
    $msg = [ordered]@{ id = $curId; method = $Method; params = $Params }
    if ($SessionId) { $msg.sessionId = $SessionId }
    $json = $msg | ConvertTo-Json -Depth 10 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $seg = [System.ArraySegment[byte]]::new($bytes)
    $null = $Conn.ws.SendAsync($seg, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, [System.Threading.CancellationToken]::None).GetAwaiter().GetResult()
    return $curId
}

function Receive-CdpUntil {
    param($Conn, [int]$MsgId, [int]$TimeoutMs = 20000)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $buf = New-Object byte[] 4194304
    while ($sw.ElapsedMilliseconds -lt $TimeoutMs) {
        $mem = [System.IO.MemoryStream]::new()
        do {
            $seg = [System.ArraySegment[byte]]::new($buf)
            $task = $Conn.ws.ReceiveAsync($seg, [System.Threading.CancellationToken]::None)
            if (-not $task.Wait([Math]::Max(1, $TimeoutMs - $sw.ElapsedMilliseconds))) { throw "recv timeout" }
            $res = $task.Result
            $mem.Write($buf, 0, $res.Count)
        } while (-not $res.EndOfMessage)
        $text = [System.Text.Encoding]::UTF8.GetString($mem.ToArray())
        $obj = $text | ConvertFrom-Json -Depth 40
        if ($obj.id -eq $MsgId) { return $obj }
    }
    throw "timeout waiting for message id $MsgId"
}

function Invoke-CdpEval {
    param([string]$TargetPrefix, [string]$Expression, [int]$TimeoutMs = 25000, [string]$ExpressionFile = $null)
    if ($ExpressionFile) { $Expression = Get-Content -Raw -Encoding UTF8 $ExpressionFile }
    $conn = Connect-CdpTarget $TargetPrefix
    try {
        $aid = Send-CdpMessage $conn 'Target.attachToTarget' @{ targetId = $conn.target.id; flatten = $true }
        $ar = Receive-CdpUntil $conn $aid $TimeoutMs
        $sid = $ar.result.sessionId
        $eid = Send-CdpMessage $conn 'Runtime.enable' @{} $sid
        $null = Receive-CdpUntil $conn $eid $TimeoutMs
        $rid = Send-CdpMessage $conn 'Runtime.evaluate' @{ expression = $Expression; returnByValue = $true; awaitPromise = $true } $sid
        $r = Receive-CdpUntil $conn $rid $TimeoutMs
        $outer = $r.result
        $remote = $outer.result
        return [pscustomobject]@{
            value            = $remote.value
            type             = $remote.type
            subtype          = $remote.subtype
            description      = $remote.description
            exceptionDetails = $outer.exceptionDetails
        }
    } finally {
        try { $null = $conn.ws.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'bye', [System.Threading.CancellationToken]::None).GetAwaiter().GetResult() } catch {}
        $conn.ws.Dispose()
    }
}

function Invoke-CdpClick {
    param([string]$TargetPrefix, [int]$X, [int]$Y)
    $conn = Connect-CdpTarget $TargetPrefix
    try {
        $aid = Send-CdpMessage $conn 'Target.attachToTarget' @{ targetId = $conn.target.id; flatten = $true }
        $ar = Receive-CdpUntil $conn $aid
        $sid = $ar.result.sessionId
        $m1 = Send-CdpMessage $conn 'Input.dispatchMouseEvent' @{ type = 'mousePressed'; x = $X; y = $Y; button = 'left'; clickCount = 1 } $sid
        $null = Receive-CdpUntil $conn $m1
        Start-Sleep -Milliseconds 80
        $m2 = Send-CdpMessage $conn 'Input.dispatchMouseEvent' @{ type = 'mouseReleased'; x = $X; y = $Y; button = 'left'; clickCount = 1 } $sid
        $null = Receive-CdpUntil $conn $m2
    } finally {
        try { $null = $conn.ws.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'bye', [System.Threading.CancellationToken]::None).GetAwaiter().GetResult() } catch {}
        $conn.ws.Dispose()
    }
}

# 标记元素后按元素中心坐标真实点击(比 el.click() 可靠)
function Invoke-CdpClickAt {
    param([string]$TargetPrefix, [string]$Selector, [int]$TimeoutMs = 20000)
    $js = @"
(() => {
  const el = document.querySelector('$Selector');
  if (!el) return { ok: false, reason: 'not found' };
  el.scrollIntoView({ block: 'center' });
  const r = el.getBoundingClientRect();
  if (r.width === 0 || r.height === 0) return { ok: false, reason: 'invisible' };
  return { ok: true, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) };
})()
"@
    $pos = Invoke-CdpEval $TargetPrefix $js $TimeoutMs
    if (-not $pos.value -or -not $pos.value.ok) { throw "clickAt failed for ${Selector}: $($pos.value.reason)" }
    Invoke-CdpClick $TargetPrefix ([int]$pos.value.x) ([int]$pos.value.y)
}

function Invoke-CdpReload {
    param([string]$TargetPrefix)
    $conn = Connect-CdpTarget $TargetPrefix
    try {
        $aid = Send-CdpMessage $conn 'Target.attachToTarget' @{ targetId = $conn.target.id; flatten = $true }
        $ar = Receive-CdpUntil $conn $aid
        $sid = $ar.result.sessionId
        $mid = Send-CdpMessage $conn 'Page.reload' @{} $sid
        $null = Receive-CdpUntil $conn $mid
    } finally {
        try { $null = $conn.ws.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'bye', [System.Threading.CancellationToken]::None).GetAwaiter().GetResult() } catch {}
        $conn.ws.Dispose()
    }
}

function Invoke-CdpNavigate {
    param([string]$TargetPrefix, [string]$Url)
    $conn = Connect-CdpTarget $TargetPrefix
    try {
        $aid = Send-CdpMessage $conn 'Target.attachToTarget' @{ targetId = $conn.target.id; flatten = $true }
        $ar = Receive-CdpUntil $conn $aid
        $sid = $ar.result.sessionId
        $mid = Send-CdpMessage $conn 'Page.navigate' @{ url = $Url } $sid
        $null = Receive-CdpUntil $conn $mid
    } finally {
        try { $null = $conn.ws.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'bye', [System.Threading.CancellationToken]::None).GetAwaiter().GetResult() } catch {}
        $conn.ws.Dispose()
    }
}

# 把标签页激活到前台，避免后台计时器节流导致异步流程假死
function Invoke-CdpActivate {
    param([string]$TargetPrefix)
    $conn = Connect-CdpTarget $TargetPrefix
    try {
        $aid = Send-CdpMessage $conn 'Target.attachToTarget' @{ targetId = $conn.target.id; flatten = $true }
        $ar = Receive-CdpUntil $conn $aid
        $sid = $ar.result.sessionId
        try {
            $eid = Send-CdpMessage $conn 'Emulation.setFocusEmulationEnabled' @{ enabled = $true } $sid
            $null = Receive-CdpUntil $conn $eid 5000
        } catch {}
        $bid = Send-CdpMessage $conn 'Page.bringToFront' @{} $sid
        $null = Receive-CdpUntil $conn $bid 5000
    } finally {
        try { $null = $conn.ws.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'bye', [System.Threading.CancellationToken]::None).GetAwaiter().GetResult() } catch {}
        $conn.ws.Dispose()
    }
}
