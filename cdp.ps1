# CDP helper for Edge/Chrome remote debugging (PowerShell 7)
# 用法: . ./cdp.ps1; Set-CdpPort 9222
# 每个连接自带后台 reader runspace 持续收包进队列，避免 ReceiveAsync 被中途放弃/取消
# （放弃会卡死接收管道，取消会把 WebSocket 置为 Aborted）。
$script:CdpPort = 9222

function Set-CdpPort { param([int]$Port) $script:CdpPort = $Port }
function Get-CdpPort { return $script:CdpPort }

function Get-CdpTargets {
    param([string]$Filter = "")
    $list = Invoke-RestMethod -Uri "http://127.0.0.1:$($script:CdpPort)/json/list" -TimeoutSec 10
    if ($Filter) { $list = $list | Where-Object { $_.url -like "*$Filter*" -or $_.id -like "$Filter*" } }
    return $list
}

$script:CdpReaderScript = {
    param($Ws, $Queue, $Flag)
    $buf = New-Object byte[] 1048576
    while ($Flag.Value) {
        try {
            $mem = [System.IO.MemoryStream]::new()
            do {
                $seg = [System.ArraySegment[byte]]::new($buf)
                $task = $Ws.ReceiveAsync($seg, [System.Threading.CancellationToken]::None)
                $task.Wait()
                $res = $task.Result
                $mem.Write($buf, 0, $res.Count)
            } while (-not $res.EndOfMessage)
            $Queue.Enqueue([System.Text.Encoding]::UTF8.GetString($mem.ToArray()))
        } catch {
            break
        }
    }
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
    $queue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
    $flag = @{ Value = $true }
    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    $null = $ps.AddScript($script:CdpReaderScript).AddArgument($ws).AddArgument($queue).AddArgument($flag)
    $async = $ps.BeginInvoke()
    return @{ ws = $ws; target = $t; id = [ref]0; queue = $queue; flag = $flag; rs = $rs; ps = $ps; async = $async }
}

function Close-CdpConn {
    param($Conn)
    try { $Conn.flag.Value = $false } catch {}
    try { $Conn.ws.Dispose() } catch {}
    try { $null = $Conn.ps.EndInvoke($Conn.async) } catch {}
    try { $Conn.ps.Dispose() } catch {}
    try { $Conn.rs.Dispose() } catch {}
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

# 取队列里下一条原始消息
function Receive-CdpNext {
    param($Conn, [int]$TimeoutMs = 20000)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $text = $null
    while ($sw.ElapsedMilliseconds -lt $TimeoutMs) {
        if ($Conn.queue.TryDequeue([ref]$text)) { return $text }
        Start-Sleep -Milliseconds 15
    }
    throw "recv timeout"
}

# 等待指定 id 的响应；期间到达的事件可选收集（TailMs>0 时拿到响应后再收集 TailMs 毫秒）
# 银行页面会疯狂刷 console 事件，这里用字符串前缀快速分流，只完整解析需要的消息
function Receive-CdpBundle {
    param($Conn, [int]$MsgId, [int]$TimeoutMs = 20000, [int]$TailMs = 0)
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $events = [System.Collections.Generic.List[object]]::new()
    $resp = $null
    $deadline = [long]$TimeoutMs
    while ($true) {
        $remaining = [int]($deadline - $sw.ElapsedMilliseconds)
        if ($remaining -le 0) { break }
        try {
            $text = Receive-CdpNext $Conn $remaining
        } catch {
            if ($resp) { break }
            throw
        }
        if (-not $text -or $text[0] -ne '{') { continue }
        if ($text.StartsWith('{"id":')) {
            if ($text -match '^\{"id":(\d+)') {
                if ([int]$Matches[1] -eq $MsgId) {
                    $resp = $text | ConvertFrom-Json -Depth 40
                    if ($TailMs -le 0) { break }
                    $deadline = $sw.ElapsedMilliseconds + $TailMs
                }
            }
            continue
        }
        if ($text.StartsWith('{"method":"Runtime.executionContextCreated"')) {
            try { $events.Add(($text | ConvertFrom-Json -Depth 12)) } catch {}
        }
    }
    if (-not $resp) { throw "timeout waiting for message id $MsgId" }
    return @{ response = $resp; events = $events.ToArray() }
}

function Receive-CdpUntil {
    param($Conn, [int]$MsgId, [int]$TimeoutMs = 20000)
    $b = Receive-CdpBundle $Conn $MsgId $TimeoutMs 0
    return $b.response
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
        Close-CdpConn $conn
    }
}

# 列出标签页的 frame 树（含跨域 iframe）
function Invoke-CdpFrameTree {
    param([string]$TargetPrefix, [int]$TimeoutMs = 20000)
    $conn = Connect-CdpTarget $TargetPrefix
    try {
        $aid = Send-CdpMessage $conn 'Target.attachToTarget' @{ targetId = $conn.target.id; flatten = $true }
        $ar = Receive-CdpUntil $conn $aid $TimeoutMs
        $sid = $ar.result.sessionId
        $pgid = Send-CdpMessage $conn 'Page.enable' @{} $sid
        $null = Receive-CdpUntil $conn $pgid $TimeoutMs
        $fid = Send-CdpMessage $conn 'Page.getFrameTree' @{} $sid
        $fr = Receive-CdpUntil $conn $fid $TimeoutMs
        $frames = [System.Collections.Generic.List[object]]::new()
        $walk = $null
        $walk = {
            param($node)
            if ($null -eq $node) { return }
            $frames.Add([pscustomobject]@{ id = $node.frame.id; url = $node.frame.url; name = $node.frame.name })
            foreach ($c in @($node.childFrames)) { & $walk $c }
        }
        & $walk $fr.result.frameTree
        return $frames.ToArray()
    } finally {
        Close-CdpConn $conn
    }
}

# 在匹配 URL 子串的 iframe 执行上下文里求值（跨域 iframe 也可）
function Invoke-CdpEvalFrame {
    param([string]$TargetPrefix, [string]$FrameUrl, [string]$Expression, [int]$TimeoutMs = 30000)
    $conn = Connect-CdpTarget $TargetPrefix
    try {
        $aid = Send-CdpMessage $conn 'Target.attachToTarget' @{ targetId = $conn.target.id; flatten = $true }
        $ar = Receive-CdpUntil $conn $aid $TimeoutMs
        $sid = $ar.result.sessionId
        $pgid = Send-CdpMessage $conn 'Page.enable' @{} $sid
        $null = Receive-CdpUntil $conn $pgid $TimeoutMs
        $rid = Send-CdpMessage $conn 'Runtime.enable' @{} $sid
        $bundle = Receive-CdpBundle $conn $rid $TimeoutMs 1500
        $fid = Send-CdpMessage $conn 'Page.getFrameTree' @{} $sid
        $fr = Receive-CdpUntil $conn $fid $TimeoutMs
        $frames = [System.Collections.Generic.List[object]]::new()
        $walk = $null
        $walk = {
            param($node)
            if ($null -eq $node) { return }
            $frames.Add($node.frame)
            foreach ($c in @($node.childFrames)) { & $walk $c }
        }
        & $walk $fr.result.frameTree
        $frame = $frames | Where-Object { $_.url -like "*$FrameUrl*" } | Select-Object -First 1
        if (-not $frame) {
            $urls = ($frames | ForEach-Object { $_.url }) -join ' | '
            throw "frame not found: $FrameUrl (frames: $urls)"
        }
        $ctx = $bundle.events | Where-Object {
            $_.method -eq 'Runtime.executionContextCreated' -and
            $_.params.context.auxData.frameId -eq $frame.id -and
            $_.params.context.auxData.isDefault
        } | Select-Object -First 1
        if (-not $ctx) { throw "no execution context for frame: $($frame.url)" }
        $cid = [int]$ctx.params.context.id
        $eid = Send-CdpMessage $conn 'Runtime.evaluate' @{ expression = $Expression; returnByValue = $true; awaitPromise = $true; contextId = $cid } $sid
        $r = Receive-CdpUntil $conn $eid $TimeoutMs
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
        Close-CdpConn $conn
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
        Close-CdpConn $conn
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
        Close-CdpConn $conn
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
        Close-CdpConn $conn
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
        Close-CdpConn $conn
    }
}
