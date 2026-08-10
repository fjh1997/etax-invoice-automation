# etax-invoice-automation

电子税务局（全国统一规范电子税务局 · dppt）发票材料一键导出：除登录外全自动。
每月从「全量发票查询」批量下载开具/取得发票 PDF，并本地合成账目所需的
《开具发票.pdf》与《成本发票.pdf》（A4 双拼、红章烘焙、发票号校验）。

## 原理

Edge 以 `--remote-debugging-port` 启动并人工登录后，脚本通过 CDP（Chrome DevTools
Protocol）直接驱动页面内的 Vue 组件完成查询、勾选、提交批量下载任务，再轮询
「批量导入导出进度查询」页下载 zip，最后用 PyMuPDF 本地合成成品并校验发票号。

不依赖 UI 点击模拟：下载任务直接调用 `batch-down-modal` 组件提交，稳定可靠。

## 快速开始

1. 安装依赖：PowerShell 7（`pwsh`）与 Python 3（`pip install pymupdf`）。
2. 带调试端口启动 Edge 并登录电子税务局，打开「全量发票查询」页：

   ```
   msedge.exe --remote-debugging-port=9222 --user-data-dir="%USERPROFILE%\edge_dbg"
   ```

3. 初始化台账（每行一个已交付发票号，用于去重）：`已交付发票号.txt`。
4. 运行：

   ```powershell
   pwsh -NoProfile -ExecutionPolicy Bypass -File 一键导出.ps1 -Month 2026-08
   ```

成品输出到 `G:\YYYY年M月账目\`。

## 文档

完整流程、参数说明、关键坑与排查顺序见 [流程.md](./流程.md)。

## 文件说明

| 文件 | 作用 |
|---|---|
| `一键导出.ps1` | 编排：查询/去重/提交/轮询/下载/合成/写台账 |
| `cdp.ps1` | CDP 驱动（eval / 点击 / reload / navigate / 激活前台） |
| `post.py` | 本地合成：解压、排序、烘焙红章、A4 双拼、校验发票号 |
| `js/*.js` | 各步 CDP 注入脚本 |
| `flush_sockets.ps1` | 备用：浏览器 socket 池假死时 flush |

## 注意

- 仅供自己公司办税使用；页面结构/混淆可能随税务局系统升级而变化。
- 台账与 `logs/` 含业务数据，已在 `.gitignore` 中排除，不入库。
