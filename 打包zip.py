# -*- coding: utf-8 -*-
"""打包zip.py —— 把月度账目目录下的 6 个成品文件打包成 zip（文件直接放 zip 根目录，无外层文件夹）

用法:
  python 打包zip.py --month 2026-08                     # 打包 G:\\2026年8月账目 -> 2026年8月账目.zip
  python 打包zip.py --month 2026-08 --outdir D:\\xx     # 指定目录
  python 打包zip.py --month 2026-08 --zipout xx.zip     # 指定 zip 输出路径
  python 打包zip.py --month 2026-08 --check             # 只检查文件是否齐全，不打包

6 个文件（参照成品包）:
  1. {Y}年{M}月发生费用.xlsx        业务数据，需手工编制后放入目录
  2. {M}月理财账单.xlsx             银行导出.ps1 理财流程产出
  3. 成本发票.pdf                   一键导出.ps1(税务) 产出
  4. 开具发票.pdf                   一键导出.ps1(税务) 产出
  5. 对账单*.pdf                    银行导出.ps1 对账单流程产出（须恰好 1 个）
  6. 批量回单*.pdf                  银行导出.ps1 回单流程产出（须恰好 1 个）
"""
import argparse
import glob
import os
import sys
import zipfile


def main():
    ap = argparse.ArgumentParser(description="打包月度账目 zip")
    ap.add_argument("--month", required=True, help="yyyy-MM")
    ap.add_argument("--outdir", default="", help="月度账目目录，默认 G:\\YYYY年M月账目")
    ap.add_argument("--zipout", default="", help="zip 输出路径，默认 outdir\\YYYY年M月账目.zip")
    ap.add_argument("--check", action="store_true", help="只检查文件是否齐全，不打包")
    args = ap.parse_args()

    y, m = args.month.split("-")
    y, m = int(y), int(m)
    outdir = args.outdir or os.path.join("G:\\", f"{y}年{m}月账目")
    zipout = args.zipout or os.path.join(outdir, f"{y}年{m}月账目.zip")

    if not os.path.isdir(outdir):
        print(f"!! 目录不存在: {outdir}", file=sys.stderr)
        return 2

    # 定位规则：exact=固定文件名；glob1=通配且必须恰好 1 个
    specs = [
        (f"{y}年{m}月发生费用.xlsx", "exact"),
        (f"{m}月理财账单.xlsx", "exact"),
        ("成本发票.pdf", "exact"),
        ("开具发票.pdf", "exact"),
        ("对账单*.pdf", "glob1"),
        ("批量回单*.pdf", "glob1"),
    ]
    files, missing = [], []
    for name, kind in specs:
        if kind == "exact":
            p = os.path.join(outdir, name)
            if os.path.isfile(p):
                files.append(p)
            else:
                missing.append(name)
        else:
            hits = sorted(h for h in glob.glob(os.path.join(outdir, name)) if os.path.isfile(h))
            if len(hits) == 1:
                files.append(hits[0])
            elif len(hits) == 0:
                missing.append(name)
            else:
                print(f"!! {name} 匹配到多个文件，请清理多余副本:", file=sys.stderr)
                for h in hits:
                    print("   " + h, file=sys.stderr)
                return 3

    if missing:
        print("!! 缺少以下文件，无法打包:", file=sys.stderr)
        for n in missing:
            print("   " + n, file=sys.stderr)
        return 4

    print("将打包以下 6 个文件（zip 根目录，无外层文件夹）:")
    for f in files:
        print("  " + os.path.basename(f))
    if args.check:
        print("== --check 模式，未打包")
        return 0

    # zipfile 对非 ASCII 文件名自动打 UTF-8 标志位，与成品包一致
    with zipfile.ZipFile(zipout, "w", zipfile.ZIP_DEFLATED) as z:
        for f in files:
            z.write(f, arcname=os.path.basename(f))
    print(f"== 完成: {zipout} ({os.path.getsize(zipout) // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
