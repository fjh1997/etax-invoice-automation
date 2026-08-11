# 银行导出.ps1 —— 招行U-BANK 批量回单PDF + 交易对账单PDF + 理财账单xlsx 一键导出（除登录外全自动）
# 用法（pwsh 7）:
#   .\银行导出.ps1 -Month 2026-07                 # 三项全导，文件整理进 G:\2026年7月账目
#   .\银行导出.ps1 -Month 2026-07 -Only 回单      # 只导指定项（回单/对账单/理财）
#   .\银行导出.ps1 -Month 2026-07 -NoMove         # 只下载到 G:\download，不移动
# 前提: Edge 已带调试端口 9222 启动，且已人工登录招行 U-BANK
param(
    [Parameter(Mandatory = $true)][string]$Month,   # yyyy-MM
    [int]$Port = 9222,
    [string]$OutDir = "",                            # 默认 G:\YYYY年M月账目
    [string]$Account = "571914471210701",
    [string]$Only = "",                              # 回单 | 对账单 | 理财
    [switch]$NoMove
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\cdp.ps1"

$JsDir   = "$PSScriptRoot\js"
$LogDir  = "$PSScriptRoot\logs"
$DownDir = "G:\download"
$IndexUrl = "https://u.ebank.cmbchina.com/CmbBank_FB/UI/Login/Index.aspx"
$Stamp   = Get-Date -Format "yyyyMMdd_HHmmss"
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory $LogDir | Out-Null }
Start-Transcript -Path "$LogDir\bank_$Stamp.log" -Force | Out-Null

try {
    # ---------- 0. 参数 ----------
    $d = [datetime]::ParseExact($Month, "yyyy-MM", $null)
    $from = $d.ToString("yyyy-MM-01")
    $to = $d.AddMonths(1).AddDays(-1).ToString("yyyy-MM-dd")
    $fromC = $d.ToString("yyyyMMdd")
    $toC = $d.AddMonths(1).AddDays(-1).ToString("yyyyMMdd")
    $monthLabel = "{0}年{1:D2}月" -f $d.Year, $d.Month
    if (-not $OutDir) { $OutDir = "G:\{0}年{1}月账目" -f $d.Year, $d.Month }
    Write-Host "== 月份 $Month  回单区间 $from ~ $to  输出 $OutDir"

    Set-CdpPort $Port
    function Test-CdpPort([int]$p) {
        try { $null = Invoke-RestMethod "http://127.0.0.1:$p/json/list" -TimeoutSec 3; return $true }
        catch { return $false }
    }
    if (-not (Test-CdpPort $Port)) { throw "找不到浏览器调试端口 $Port，请先启动带调试端口的 Edge 并登录招行 U-BANK" }

    # ---------- 1. 找到已登录的银行标签页（会话有效优先） ----------
    $TID = $null
    $tabs = @(Get-CdpTargets "u.ebank.cmbchina.com")
    if (-not ($tabs | Where-Object { $_.type -eq 'page' })) {
        Write-Host "== 没有银行标签页，自动新开一个..."
        try { $null = Invoke-RestMethod -Method Put "http://127.0.0.1:$Port/json/new?$IndexUrl" -TimeoutSec 10 }
        catch { throw "无法自动新开银行标签页: $_" }
        Start-Sleep 8
        $tabs = @(Get-CdpTargets "u.ebank.cmbchina.com")
    }
    foreach ($t in ($tabs | Where-Object { $_.type -eq 'page' -and $_.url -like "*Login/Index.aspx*" })) {
        $chk = Invoke-CdpEval $t.id (Get-Content -Raw -Encoding UTF8 "$JsDir\bank_session_check.js") 20000
        if ($chk.value -and $chk.value.menuAnchors -gt 0) { $TID = $t.id; break }
    }
    if (-not $TID) {
        # 会话无效/标签页卡死：稍后用"新开标签页"方式恢复（见 Open-FreshBankTab）
        $TID = $null
    }

    # ---------- 2. 工具函数 ----------
    function Run-Top([string]$File, [hashtable]$Repl = @{}, [int]$TimeoutMs = 30000) {
        $js = Get-Content -Raw -Encoding UTF8 "$JsDir\$File"
        foreach ($k in $Repl.Keys) { $js = $js.Replace($k, [string]$Repl[$k]) }
        $r = Invoke-CdpEval $TID $js $TimeoutMs
        if ($r.exceptionDetails) { throw "${File} JS异常: $($r.exceptionDetails.exception.description)" }
        return $r.value
    }
    function Run-Frame([string]$Frame, [string]$File, [hashtable]$Repl = @{}, [int]$TimeoutMs = 45000) {
        $js = Get-Content -Raw -Encoding UTF8 "$JsDir\$File"
        foreach ($k in $Repl.Keys) { $js = $js.Replace($k, [string]$Repl[$k]) }
        $r = Invoke-CdpEvalFrame $TID $Frame $js $TimeoutMs
        if ($r.exceptionDetails) { throw "${File} JS异常: $($r.exceptionDetails.exception.description)" }
        return $r.value
    }
    function Wait-Frame([string]$Substr, [int]$TimeoutSec = 40) {
        for ($i = 0; $i -lt $TimeoutSec; $i++) {
            try {
                $tree = Invoke-CdpFrameTree $TID
                if (@($tree | Where-Object { $_.url -like "*$Substr*" }).Count) { return $true }
            } catch {}
            Start-Sleep 1
        }
        throw "等待 iframe ($Substr) 超时"
    }
    function Wait-NewFile([string]$Pattern, [string[]]$Before, [int]$TimeoutSec = 90) {
        for ($i = 0; $i -lt $TimeoutSec; $i++) {
            Start-Sleep 2
            $now = @(Get-ChildItem $DownDir -Filter $Pattern -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notin $Before })
            if ($now.Count) {
                $f = $now | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                $sz = $f.Length; Start-Sleep 2; $f.Refresh()
                if ($f.Length -eq $sz -and $f.Length -gt 200) { return $f.FullName }
            }
        }
        throw "等待下载文件 ($Pattern) 超时，请检查 $DownDir"
    }
    function Snapshot([string]$Pattern) {
        return @(Get-ChildItem $DownDir -Filter $Pattern -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
    }
    function Open-Menu([string]$Key) {
        $r = Run-Top "bank_open_menu.js" @{ "__KEY__" = $Key }
        if (-not $r.ok -and "$($r.reason)" -match '0007|会话|session|登录') {
            $script:TID = Open-FreshBankTab $script:TID
            Invoke-CdpActivate $script:TID
            $r = Run-Top "bank_open_menu.js" @{ "__KEY__" = $Key }
        }
        if (-not $r.ok) { throw "打开菜单失败: $Key ($($r.reason))" }
        Write-Host "   菜单已打开: $($r.text)"
    }
    function Click-Frame([string]$Frame, [string]$RectFile, [hashtable]$Repl = @{}) {
        $pos = Run-Frame $Frame $RectFile $Repl
        if (-not $pos -or ($pos.ok -eq $false)) { return $pos }
        if ($pos.needed -eq $false) { return $pos }
        $off = Run-Top "bank_iframe_offset.js"
        if (-not $off.ok) { throw "取 iframe 偏移失败: $($off.reason)" }
        Invoke-CdpClick $TID ($off.x + [int]$pos.x) ($off.y + [int]$pos.y)
        return $pos
    }
    # 标签页卡死/会话异常时的恢复：新开一个标签页打开 Index.aspx（Cookie 会话仍有效即可），
    # 成功后关闭旧的卡死标签页。实测这比重载/重导航旧标签页更可靠。
    function Open-FreshBankTab([string]$OldId) {
        Write-Host "== 新开标签页恢复银行会话..."
        if ($OldId) {
            try { $null = Invoke-CdpEval $OldId "window.open('about:blank','_blank') ? 1 : 0" 10000 } catch {}
        }
        Start-Sleep 3
        $new = $null
        foreach ($i in 1..20) {
            $tabs2 = @(Get-CdpTargets "u.ebank.cmbchina.com")
            $blank = $tabs2 | Where-Object { $_.type -eq 'page' -and $_.id -ne $OldId -and ($_.url -eq 'about:blank' -or $_.url -like '*Index.aspx*') } |
                Select-Object -Last 1
            if ($blank) { $new = $blank; break }
            Start-Sleep 1
        }
        if (-not $new) { throw "无法新开标签页，请手动在 Edge 新开标签页打开招行 U-BANK 后重试" }
        Invoke-CdpNavigate $new.id $IndexUrl
        Start-Sleep 8
        $chk = Invoke-CdpEval $new.id (Get-Content -Raw -Encoding UTF8 "$JsDir\bank_session_check.js") 20000
        if (-not $chk.value -or $chk.value.menuAnchors -le 0) {
            try { Invoke-CdpNavigate $new.id "https://u.ebank.cmbchina.com/CmbBank_FB/UI/Login/FBPOPLogin.aspx" } catch {}
            throw "银行会话已过期：已打开 FBPOPLogin 登录页，请登录后重跑"
        }
        if ($OldId) { try { $null = Invoke-RestMethod "http://127.0.0.1:$Port/json/close/$OldId" -TimeoutSec 5 } catch {} }
        Write-Host "== 已恢复，新标签页 $($new.id)"
        return $new.id
    }

    if (-not $TID) {
        $t = $tabs | Where-Object { $_.type -eq 'page' } | Select-Object -First 1
        if (-not $t) { throw "没有已打开的招行 U-BANK 标签页，且自动新开失败" }
        $chk = $null
        try { $chk = Invoke-CdpEval $t.id (Get-Content -Raw -Encoding UTF8 "$JsDir\bank_session_check.js") 20000 } catch {}
        if ($chk.value -and $chk.value.hasLoginHint) {
            throw "银行会话已过期：请在已打开的招行 U-BANK 标签页完成登录后重跑"
        }
        $TID = Open-FreshBankTab $t.id
    }
    Write-Host "== 目标标签页 $TID"
    Invoke-CdpActivate $TID

    $result = @{ receipt = $null; statement = $null; fin = $null }

    # ---------- 3. 批量回单 ----------
    if (-not $Only -or $Only -like "*回单*") {
        Write-Host ""
        Write-Host "== [回单] 批量回单打印 $from ~ $to"
        Open-Menu "accountManage.ReceiptBatchPrint"
        $null = Wait-Frame "u03.ebank"
        Start-Sleep 3
        $q = Run-Frame "u03.ebank" "bank_receipt_query.js" @{ "__FROM__" = $from; "__TO__" = $to } 60000
        if (-not $q.ok) { throw "回单查询失败: $($q.reason)" }
        Write-Host "   查询结果: $($q.totalText -replace '\s','')  from=$($q.from) to=$($q.to)"
        if ($q.from -ne $from -or $q.to -ne $to) { throw "回单日期设置未生效: $($q.from) ~ $($q.to)" }
        if (($q.totalText -replace '[^\d]', '') -eq '0') { Write-Host "   本月无回单，跳过"; }
        else {
            $so = Run-Frame "u03.ebank" "bank_receipt_save_open.js"
            if (-not $so.ok) { throw "打开保存弹窗失败: $($so.reason)" }
            Start-Sleep 1
            $sc = Run-Frame "u03.ebank" "bank_receipt_save_confirm.js" @{ } 60000
            if (-not $sc.ok) { throw "回单导出失败: $($sc.reason)" }
            $sw = Run-Frame "u03.ebank" "bank_receipt_save_wait.js" @{ } 150000
            if (-not $sw.ok) { throw "回单导出失败: $($sw.reason)" }
            Write-Host "   导出成功 ($([int]($sw.waitedMs/1000))s)，等待下载..."
            $before = Snapshot "批量回单打印*.pdf"
            $f = Wait-NewFile "批量回单打印*.pdf" $before 90
            Write-Host "   已下载: $f"
            $result.receipt = $f
        }
    }

    # ---------- 4. 交易对账单 ----------
    if (-not $Only -or $Only -like "*对账单*") {
        Write-Host ""
        Write-Host "== [对账单] 交易对账单打印 $monthLabel"
        Open-Menu "accountManage.ReactStatement"
        $null = Wait-Frame "u03.ebank"
        Start-Sleep 3
        $sm = Run-Frame "u03.ebank" "bank_stmt_setmonth.js" @{ "__MONTH__" = $Month } 60000
        if (-not $sm.ok) { throw "对账单月份设置失败: $($sm.reason)" }
        if ($sm.from -ne $Month -or $sm.to -ne $Month) { throw "对账单月份未生效(该月可能尚未出账): $($sm.from) ~ $($sm.to)" }
        $sq = Run-Frame "u03.ebank" "bank_stmt_query.js"
        if (-not $sq.ok) { throw "对账单查询失败: $($sq.reason)" }
        Write-Host "   查询结果: $($sq.totalText -replace '\s','')"
        $se = Run-Frame "u03.ebank" "bank_stmt_export.js"
        if (-not $se.ok) { throw "触发对账单导出失败: $($se.reason)" }
        $sw = Run-Frame "u03.ebank" "bank_stmt_wait.js" @{ } 150000
        if (-not $sw.ok) { throw "对账单导出失败: $($sw.reason)" }
        Write-Host "   导出成功，等待下载..."
        $before = Snapshot "对账单*.pdf"
        $f = Wait-NewFile "对账单*.pdf" $before 90
        Write-Host "   已下载: $f"
        $result.statement = $f
    }

    # ---------- 5. 理财账单 ----------
    if (-not $Only -or $Only -like "*理财*") {
        Write-Host ""
        Write-Host "== [理财] 理财对账单 $monthLabel"
        Open-Menu "zhaoYingTong.finBill"
        $null = Wait-Frame "pfw.paas"
        Start-Sleep 4
        $setup = Run-Frame "pfw.paas" "bank_pfw_setup.js" @{ "__ACCT__" = $Account } 60000
        if (-not $setup.ok) { throw "理财页初始化失败: $($setup.reason)" }
        Write-Host "   账户: $($setup.account)  SA: $($setup.saChecked)"
        Start-Sleep 1
        # 点目标月份的"生成对账单"（真实点击）
        $null = Click-Frame "pfw.paas" "bank_pfw_month_rect.js" @{ "__LABEL__" = $monthLabel }
        Write-Host "   已点击生成对账单"
        Start-Sleep 4
        # 迁移提示弹窗（可能出现，需真实点击"已阅知"）
        for ($i = 0; $i -lt 3; $i++) {
            $ack = Click-Frame "pfw.paas" "bank_pfw_ack_rect.js"
            if (-not $ack -or $ack.needed -eq $false) { break }
            Write-Host "   已点'已阅知'"
            Start-Sleep 3
        }
        # 等结果弹窗并点"导出Excel"（真实点击）；导出可能超时需要重试
        $done = $false
        for ($try = 0; $try -lt 3 -and -not $done; $try++) {
            $exp = $null
            for ($i = 0; $i -lt 30; $i++) {
                $exp = Run-Frame "pfw.paas" "bank_pfw_export_rect.js" @{ } 30000
                if ($exp -and $exp.ok) { break }
                Start-Sleep 2
            }
            if (-not $exp -or -not $exp.ok) { throw "理财结果弹窗未出现: $($exp.reason)" }
            $off = Run-Top "bank_iframe_offset.js"
            Invoke-CdpClick $TID ($off.x + [int]$exp.x) ($off.y + [int]$exp.y)
            Write-Host "   已点'导出Excel'，等待下载..."
            $before = Snapshot "R2862811*.xlsx"
            try {
                $f = Wait-NewFile "R2862811*.xlsx" $before 60
                $done = $true
            } catch {
                Write-Host "   下载未出现（银行导出可能超时），重新生成..."
                $null = Click-Frame "pfw.paas" "bank_pfw_month_rect.js" @{ "__LABEL__" = $monthLabel }
                Start-Sleep 4
                for ($i = 0; $i -lt 3; $i++) {
                    $ack = Click-Frame "pfw.paas" "bank_pfw_ack_rect.js"
                    if (-not $ack -or $ack.needed -eq $false) { break }
                    Start-Sleep 3
                }
            }
        }
        if (-not $done) { throw "理财账单导出重试3次仍失败" }
        Write-Host "   已下载: $f"
        $result.fin = $f
    }

    # ---------- 6. 整理到月度目录 ----------
    Write-Host ""
    if ($NoMove) { Write-Host "== -NoMove 指定，文件保留在 $DownDir"; $result | ConvertTo-Json | Write-Host; return }
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory $OutDir | Out-Null }
    function Clean-Name([string]$Name) {
        $n = $Name -replace ' \(\d+\)(?=\.[^.]+$)', ''     # 去掉重复下载的 (N)
        $n = $n -replace '，共\d+份(?=\.pdf$)', ''           # 对账单去掉"，共N份"（成品名不含）
        return $n
    }
    if ($result.receipt) {
        $n = Clean-Name ([System.IO.Path]::GetFileName($result.receipt))
        Copy-Item -LiteralPath $result.receipt -Destination "$OutDir\$n" -Force
        Write-Host "== 回单 -> $OutDir\$n"
    }
    if ($result.statement) {
        $n = Clean-Name ([System.IO.Path]::GetFileName($result.statement))
        Copy-Item -LiteralPath $result.statement -Destination "$OutDir\$n" -Force
        Write-Host "== 对账单 -> $OutDir\$n"
    }
    if ($result.fin) {
        $finName = "{0}月理财账单.xlsx" -f $d.Month
        Copy-Item -LiteralPath $result.fin -Destination "$OutDir\$finName" -Force
        Write-Host "== 理财 -> $OutDir\$finName"
    }
    Write-Host "== 银行导出完成"
}
catch {
    Write-Host "!! 失败: $_"
    throw
}
finally {
    Stop-Transcript | Out-Null
}
