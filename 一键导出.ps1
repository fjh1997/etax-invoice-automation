# 一键导出.ps1 —— 电子税务局发票材料一键导出（除登录外全自动）
# 用法（pwsh 7）:
#   .\一键导出.ps1 -Month 2026-08                 # 正式运行
#   .\一键导出.ps1 -Month 2026-08 -QueryOnly      # 只查询不提交
#   .\一键导出.ps1 -Month 2026-08 -ForceInclude 26337000000671231644  # 强制包含某发票号(测试用)
# 前提: Edge 已带调试端口启动(9222 或 57199)，且已人工登录电子税务局(dppt)
param(
    [Parameter(Mandatory = $true)][string]$Month,     # yyyy-MM
    [int]$Port = 0,                                    # 0=自动探测 9222/57199
    [string]$OutDir = "",                              # 默认 G:\YYYY年M月账目
    [string]$ForceInclude = "",                        # 逗号分隔 fphm，强制下载
    [switch]$QueryOnly,                                # 只查询打印结果，不提交下载
    [switch]$NoPost                                    # 只下载 zip，不做本地合并
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\cdp.ps1"

$JsDir     = "$PSScriptRoot\js"
$LogDir    = "$PSScriptRoot\logs"
$LedgerFp  = "$PSScriptRoot\已交付发票号.txt"
$DownDir   = "G:\download"
$Stamp     = Get-Date -Format "yyyyMMdd_HHmmss"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory $LogDir | Out-Null }
Start-Transcript -Path "$LogDir\run_$Stamp.log" -Force | Out-Null

try {
    # ---------- 0. 参数 ----------
    $d = [datetime]::ParseExact($Month, "yyyy-MM", $null)
    $from  = $d.ToString("yyyy-MM-01")                       # 发票查询起
    $to    = $d.AddMonths(2).AddDays(-1).ToString("yyyy-MM-dd") # 止(含延后开票)
    $pFrom = $d.ToString("yyyy-MM-01")                       # 进度页查询窗口
    $pTo   = (Get-Date).ToString("yyyy-MM-dd")
    $pMin  = (Get-Date).AddDays(-6).ToString("yyyy-MM-dd")   # 服务端限制：提交日期起 >= 今天-6
    if ($pFrom -lt $pMin) { $pFrom = $pMin }
    if (-not $OutDir) { $OutDir = "G:\{0}年{1}月账目" -f $d.Year, $d.Month }
    Write-Host "== 月份 $Month  发票查询区间 $from ~ $to  输出 $OutDir"

    # ---------- 1. 端口与目标页 ----------
    function Test-CdpPort([int]$p) {
        try { $null = Invoke-RestMethod "http://127.0.0.1:$p/json/list" -TimeoutSec 3; return $true }
        catch { return $false }
    }
    if ($Port -eq 0) { foreach ($p in 9222, 57199) { if (Test-CdpPort $p) { $Port = $p; break } } }
    if ($Port -eq 0) { throw "找不到浏览器调试端口(9222/57199)，请先启动带调试端口的 Edge 并登录电子税务局" }
    Set-CdpPort $Port
    Write-Host "== CDP 端口 $Port"

    $tabs = Get-CdpTargets "dppt.zhejiang.chinatax.gov.cn"
    $tab = $tabs | Where-Object { $_.url -like "*invoice-query/invoice-query*" } | Select-Object -First 1
    if (-not $tab) { $tab = $tabs | Where-Object { $_.type -eq 'page' } | Select-Object -First 1 }
    if (-not $tab) {
        Write-Host "== 没有税务局标签页，自动新开一个..."
        try { $null = Invoke-RestMethod -Method Put "http://127.0.0.1:$Port/json/new?https://dppt.zhejiang.chinatax.gov.cn:8443/invoice-query/invoice-query" -TimeoutSec 10 }
        catch { throw "无法自动新开税务局标签页: $_" }
        Start-Sleep 10
        $tabs = Get-CdpTargets "dppt.zhejiang.chinatax.gov.cn"
        $tab = $tabs | Where-Object { $_.url -like "*invoice-query/invoice-query*" } | Select-Object -First 1
        if (-not $tab) { $tab = $tabs | Where-Object { $_.type -eq 'page' } | Select-Object -First 1 }
    }
    if (-not $tab) { throw "没有已打开的电子税务局(dppt)标签页，且自动新开失败，请先打开并登录" }
    $TID = $tab.id
    Write-Host "== 目标页 $($tab.url)"
    # 激活到前台，防止后台计时器节流导致异步流程假死
    Invoke-CdpActivate $TID
    if ($tab.url -notlike "*invoice-query/invoice-query*") {
        Invoke-CdpNavigate $TID "https://dppt.zhejiang.chinatax.gov.cn:8443/invoice-query/invoice-query"
        Start-Sleep 10
    }

    # ---------- 2. 工具函数 ----------
    function Invoke-Step {
        param([string]$File, [hashtable]$Repl = @{}, [int]$TimeoutMs = 30000)
        $js = Get-Content -Raw -Encoding UTF8 "$JsDir\$File"
        foreach ($k in $Repl.Keys) { $js = $js.Replace($k, [string]$Repl[$k]) }
        $r = Invoke-CdpEval $TID $js $TimeoutMs
        if ($r.exceptionDetails) {
            $desc = $r.exceptionDetails.exception.description
            if (-not $desc) { $desc = ($r.exceptionDetails | ConvertTo-Json -Depth 6 -Compress) }
            throw "${File} JS异常: $desc"
        }
        if ($null -eq $r.value) { throw "${File} 无返回值" }
        return $r.value
    }

    function Get-Invoices([string]$Type) {
        $q = Invoke-Step "inv_query.js" @{ "__TYPE__" = $Type; "__DATE_FROM__" = $from; "__DATE_TO__" = $to }
        if (-not $q.ok) { throw "设置查询条件失败: $($q.reason)" }
        Start-Sleep 6
        $res = Invoke-Step "inv_results.js"
        if (-not $res.ok) { throw "读取查询结果失败: $($res.reason)" }
        return $res
    }

    # 台账
    if (-not (Test-Path $LedgerFp)) { throw "缺少台账 $LedgerFp（每行一个已交付发票号），请先初始化" }
    $Ledger = @{}
    Get-Content $LedgerFp | ForEach-Object { $n = $_.Trim(); if ($n) { $Ledger[$n] = 1 } }
    Write-Host "== 台账已有 $($Ledger.Count) 个发票号"

    # ---------- 3. 提交 + 等待 + 下载 ----------
    function Submit-Task([string]$KeepJson, [string]$Label) {
        $sel = Invoke-Step "inv_select.js" @{ "__KEEP__" = $KeepJson }
        if (-not $sel.ok) { throw "$Label 勾选失败: $($sel.reason)" }
        Write-Host "   勾选 $($sel.selectedLen) 张"
        Start-Sleep 1
        # 直接调用下载弹窗组件提交，不依赖下拉菜单点击
        $sub = $null
        for ($i = 0; $i -lt 3; $i++) {
            $sub = Invoke-Step "inv_submit_direct.js"
            if ($sub.ok) { break }
            Start-Sleep 2
        }
        if (-not $sub -or -not $sub.ok) { throw "$Label 提交下载任务失败: $($sub.reason)" }
        Write-Host "   已提交，等待回执..."
        $kn = $null
        for ($i = 0; $i -lt 8; $i++) {
            Start-Sleep 2
            $kn = Invoke-Step "inv_mark_known.js"
            if ($kn.ok) { break }
        }
        if ($kn -and $kn.ok) { Invoke-CdpClickAt $TID '[data-qw-ok-success="1"]'; Start-Sleep 1 }
        else { Write-Host "   未捕获到'我知道了'提示（可能已直接跳转），继续" }
    }

    function Wait-And-Download([int]$ExpectCount, [datetime]$SubmitTs, [string]$Label) {
        $g = Invoke-Step "inv_goto_progress.js"
        if (-not $g.ok) { throw "$Label 跳转进度页失败: $($g.reason)" }
        Start-Sleep 5
        # 新任务必须在全新 reload 的页面才可见/可下载
        Invoke-CdpReload $TID
        Start-Sleep 10
        $task = $null
        for ($i = 0; $i -lt 36; $i++) {
            $pq = Invoke-Step "prog_query.js" @{ "__DATE_FROM__" = $pFrom; "__DATE_TO__" = $pTo }
            if ($pq.ok -and $pq.rows) {
                $cands = @($pq.rows | Where-Object {
                    [string]$_.qddrmxzsl -ne "" -and
                    [int]$_.qddrmxzsl -eq $ExpectCount -and
                    [int]$_.ywclcgsl -eq $ExpectCount -and
                    [int]$_.ywclsbsl -eq 0
                })
                if ($cands.Count) {
                    $parsed = @($cands | Where-Object {
                        $t = [datetime]::MinValue
                        [datetime]::TryParse([string]$_.lrrq, [ref]$t) -and $t -ge $SubmitTs.AddMinutes(-2)
                    })
                    if ($parsed.Count) { $task = $parsed | Sort-Object { [datetime]$_.lrrq } -Descending | Select-Object -First 1 }
                    elseif ($cands.Count -eq 1) { $task = $cands[0] }
                    else { $task = $cands | Sort-Object { [string]$_.lrrq } -Descending | Select-Object -First 1 }
                }
            }
            if ($task) { break }
            Start-Sleep 5
            if ($i % 4 -eq 3) { Invoke-CdpReload $TID; Start-Sleep 8 }
        }
        if (-not $task) { throw "$Label 等待处理完成超时（进度页未见 $ExpectCount 条全部成功的任务）" }
        Write-Host "   任务完成 lsh=$($task.lsh)  $($task.ywclcgsl)/$($task.qddrmxzsl)"
        # 下载必须在全新 reload 的页面点击
        Invoke-CdpReload $TID
        Start-Sleep 10
        $null = Invoke-Step "prog_query.js" @{ "__DATE_FROM__" = $pFrom; "__DATE_TO__" = $pTo }
        $before = @(Get-ChildItem $DownDir -Filter "发票批量下载_*.zip" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
        $dl = Invoke-Step "prog_download.js" @{ "__LSH__" = [string]$task.lsh }
        if (-not $dl.ok) { throw "$Label 触发下载失败: $($dl.reason)" }
        Write-Host "   已触发下载，等待 zip 落盘..."
        for ($i = 0; $i -lt 60; $i++) {
            Start-Sleep 3
            $now = Get-ChildItem $DownDir -Filter "发票批量下载_*.zip" -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notin $before }
            if ($now) {
                $f = $now | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                $sz = $f.Length
                Start-Sleep 2
                $f.Refresh()
                if ($f.Length -eq $sz -and $f.Length -gt 500) { return $f.FullName }
            }
        }
        throw "$Label 下载超时：$DownDir 未出现新 zip（Edge 进度条可能假死，可手动检查目录）"
    }

    # ---------- 4. 主流程 ----------
    $zips = @{}
    $kinds = @(
        @{ type = "1"; name = "开具发票"; key = "issued" },
        @{ type = "2"; name = "取得发票"; key = "received" }
    )
    $first = $true
    foreach ($kind in $kinds) {
        if (-not $first) {
            # 回到发票查询页
            Invoke-CdpNavigate $TID "https://dppt.zhejiang.chinatax.gov.cn:8443/invoice-query/invoice-query"
            Start-Sleep 10
        }
        $first = $false
        Write-Host ""
        Write-Host "== [$($kind.name)] 查询 gjbq=$($kind.type) $from ~ $to"
        $res = Get-Invoices $kind.type
        $res.rows | ConvertTo-Json -Depth 8 | Set-Content "$LogDir\${Stamp}_$($kind.key)_raw.json" -Encoding UTF8
        Write-Host "   共 $($res.total) 条"
        foreach ($r in $res.rows) { Write-Host "     $($r.fphm)  $($r.kprq)  $($r.jshj)" }

        $keepRows = @($res.rows | Where-Object { -not $Ledger.ContainsKey([string]$_.fphm) })
        if ($ForceInclude) {
            foreach ($f in $ForceInclude.Split(',')) {
                $f = $f.Trim()
                if ($f -and ($keepRows.fphm -notcontains $f)) {
                    $hit = $res.rows | Where-Object { [string]$_.fphm -eq $f }
                    if ($hit) { $keepRows += $hit }
                }
            }
        }
        if (-not $keepRows.Count) { Write-Host "   无新增，跳过"; continue }
        Write-Host "   新增 $($keepRows.Count) 张: $($keepRows.fphm -join ', ')"
        if ($QueryOnly) { continue }

        $keepJson = ConvertTo-Json -Compress -InputObject @($keepRows.fphm)
        $submitTs = Get-Date
        Submit-Task $keepJson $kind.name
        $zip = Wait-And-Download $keepRows.Count $submitTs $kind.name
        Write-Host "   zip: $zip"
        Copy-Item -LiteralPath $zip -Destination "$LogDir\${Stamp}_$($kind.key)_$([System.IO.Path]::GetFileName($zip))" -Force
        $zips[$kind.key] = @{ path = $zip; fphm = @($keepRows.fphm) }
    }

    if (-not $zips.Count) {
        Write-Host ""
        Write-Host "== 没有需要下载的新发票，结束"
        return
    }
    if ($NoPost) { Write-Host "== -NoPost 指定，跳过本地合并"; return }

    # ---------- 5. 本地后处理 ----------
    Write-Host ""
    Write-Host "== 本地合并处理"
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory $OutDir | Out-Null }
    $pyArgs = @("$PSScriptRoot\post.py", "--outdir", $OutDir, "--workdir", "$LogDir\work_$Stamp")
    if ($zips.issued)   { $pyArgs += @("--issued-zip", $zips.issued.path, "--expect-issued", ($zips.issued.fphm -join ",")) }
    if ($zips.received) { $pyArgs += @("--received-zip", $zips.received.path, "--expect-received", ($zips.received.fphm -join ",")) }
    & python @pyArgs
    if ($LASTEXITCODE -ne 0) { throw "post.py 处理失败（exit $LASTEXITCODE），发票号校验未通过，请检查" }

    # 校验通过才更新台账
    $add = @()
    if ($zips.issued)   { $add += $zips.issued.fphm }
    if ($zips.received) { $add += $zips.received.fphm }
    $add | Sort-Object -Unique | Where-Object { -not $Ledger.ContainsKey($_) } | ForEach-Object { Add-Content -LiteralPath $LedgerFp -Value $_ -Encoding UTF8 }
    Write-Host "== 台账新增 $($add.Count) 个发票号"
    Write-Host "== 完成：$OutDir"
}
catch {
    Write-Host "!! 失败: $_"
    throw
}
finally {
    Stop-Transcript | Out-Null
}
