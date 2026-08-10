# monthly-accounting-automation

月度账目材料一键导出：除登录外全自动。一条命令导出全部材料并打包成符合格式要求的月度账目 zip。

覆盖两个来源：

- **招行 U-BANK**：批量回单 PDF、交易对账单 PDF、理财账单 xlsx
- **电子税务局（dppt）**：开具发票、取得(成本)发票 PDF（A4 双拼、红章烘焙、发票号校验）

## 原理

Edge 以 `--remote-debugging-port` 启动并人工登录后，脚本通过 CDP（Chrome DevTools
Protocol）驱动页面：税务侧直接调用 Vue 组件提交批量下载任务；银行侧在
`#mainWorkArea` iframe（含跨域嵌套的理财页）里用真实点击完成查询与导出。
下载落盘 `G:\download` 后自动整理、合成、打包。

## 快速开始

1. 安装依赖：PowerShell 7（`pwsh`）与 Python 3（`pip install pymupdf`）。
2. 带调试端口启动 Edge，并登录招行 U-BANK 与电子税务局：

   ```
   msedge.exe --remote-debugging-port=9222 --user-data-dir="%USERPROFILE%\edge_dbg"
   ```

3. 初始化税务台账（每行一个已交付发票号）：`已交付发票号.txt`。
4. 把本月手工编制的 `YYYY年M月发生费用.xlsx` 放进 `G:\YYYY年M月账目\`。
5. 运行：

   ```powershell
   pwsh -NoProfile -ExecutionPolicy Bypass -File 总导出.ps1 -Month 2026-08
   ```

产出 6 个成品文件 + `YYYY年M月账目.zip`（6 文件直接放 zip 根目录、UTF-8 文件名、无外层文件夹）。

## 文档

完整流程、参数、格式要求、关键坑与排查顺序见 [流程.md](./流程.md)。

## 文件说明

| 文件 | 作用 |
|---|---|
| `总导出.ps1` | 总编排：银行 + 税务 + 打包 zip |
| `银行导出.ps1` | 招行：批量回单 / 交易对账单 / 理财账单 |
| `一键导出.ps1` | 税务：查询/去重/提交/轮询/下载/合成/写台账 |
| `cdp.ps1` | CDP 驱动（eval / 点击 / reload / navigate / 激活前台） |
| `post.py` | 发票合成：解压、排序、烘焙红章、A4 双拼、校验发票号 |
| `打包zip.py` | 校验 6 文件齐全并打包（UTF-8、无外层文件夹） |
| `js/*.js` | 各步 CDP 注入脚本 |
| `flush_sockets.ps1` | 备用：浏览器 socket 池假死时 flush |

## 注意

- 仅供自己公司办税使用；银行/税务局页面结构可能随系统升级而变化。
- 台账与 `logs/` 含业务数据，已在 `.gitignore` 中排除，不入库。
