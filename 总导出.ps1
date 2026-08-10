# 总导出.ps1 —— 一键导出银行+税务全部材料，并打包成符合格式要求的月度账目 zip
# 用法（pwsh 7）:
#   .\总导出.ps1 -Month 2026-08                  # 全自动：银行3件 + 税务2件 + 打包zip
#   .\总导出.ps1 -Month 2026-08 -SkipBank        # 只跑税务
#   .\总导出.ps1 -Month 2026-08 -SkipTax         # 只跑银行
#   .\总导出.ps1 -Month 2026-08 -NoZip           # 只导出整理，不打包
#   .\总导出.ps1 -Month 2026-08 -BankOnly 理财   # 银行只补跑某一项
# 前提:
#   1. Edge 已带调试端口启动(9222 或 57199)
#   2. 已人工登录 招行U-BANK 和 电子税务局(dppt)
#   3. "{Y}年{M}月发生费用.xlsx"（业务数据，需手工编制）已放入输出目录
# 产出: G:\YYYY年M月账目\ 下 6 个成品文件 + YYYY年M月账目.zip（6文件直接放zip根目录）
param(
    [Parameter(Mandatory = $true)][string]$Month,   # yyyy-MM
    [int]$Port = 0,                                  # 0=自动探测 9222/57199
    [string]$OutDir = "",                            # 默认 G:\YYYY年M月账目
    [switch]$SkipBank,
    [switch]$SkipTax,
    [switch]$NoZip,
    [string]$BankOnly = "",                          # 透传给 银行导出.ps1 -Only
    [string]$ForceInclude = "",                      # 透传给 一键导出.ps1
    [switch]$QueryOnly                               # 税务只查询不提交
)
$ErrorActionPreference = 'Stop'
$ScriptRoot = $PSScriptRoot

try {
    $d = [datetime]::ParseExact($Month, "yyyy-MM", $null)
    if (-not $OutDir) { $OutDir = "G:\{0}年{1}月账目" -f $d.Year, $d.Month }
    if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory $OutDir | Out-Null }
    Write-Host "===== 总导出 $Month  ->  $OutDir ====="

    # 探测 CDP 端口（两个子脚本共用）
    if ($Port -eq 0) {
        foreach ($p in 9222, 57199) {
            try { $null = Invoke-RestMethod "http://127.0.0.1:$p/json/list" -TimeoutSec 3; $Port = $p; break }
            catch {}
        }
    }
    if ($Port -eq 0) { throw "找不到浏览器调试端口(9222/57199)，请先启动带调试端口的 Edge" }
    Write-Host "== CDP 端口 $Port"

    # ---------- 1. 银行：回单 + 对账单 + 理财账单 ----------
    if (-not $SkipBank) {
        Write-Host ""
        Write-Host "########## 银行材料导出 ##########"
        $bank = @{ Month = $Month; Port = $Port; OutDir = $OutDir }
        if ($BankOnly) { $bank.Only = $BankOnly }
        try {
            & "$ScriptRoot\银行导出.ps1" @bank
        } catch {
            throw "银行导出失败: $_"
        }
    }

    # ---------- 2. 税务：成本发票 + 开具发票 ----------
    if (-not $SkipTax) {
        Write-Host ""
        Write-Host "########## 税务发票导出 ##########"
        $tax = @{ Month = $Month; Port = $Port; OutDir = $OutDir }
        if ($ForceInclude) { $tax.ForceInclude = $ForceInclude }
        if ($QueryOnly) { $tax.QueryOnly = $true }
        try {
            & "$ScriptRoot\一键导出.ps1" @tax
        } catch {
            throw "税务导出失败: $_"
        }
    }

    if ($NoZip -or $QueryOnly) {
        Write-Host ""
        Write-Host "== 已跳过打包（-NoZip/-QueryOnly）"
        return
    }

    # ---------- 3. 打包 zip（缺文件会报错列出） ----------
    Write-Host ""
    Write-Host "########## 打包 zip ##########"
    & python "$ScriptRoot\打包zip.py" --month $Month --outdir $OutDir
    if ($LASTEXITCODE -ne 0) {
        throw "打包失败(exit $LASTEXITCODE)：请补齐缺失文件后重跑（发生费用表需手工编制；其余可用 -SkipBank/-SkipTax 只补跑缺的部分）"
    }
    Write-Host ""
    Write-Host "===== 全部完成 ====="
}
catch {
    Write-Host "!! 失败: $_"
    throw
}
