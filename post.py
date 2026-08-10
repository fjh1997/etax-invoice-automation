# -*- coding: utf-8 -*-
"""
post.py —— 发票 zip 本地后处理
- 解压 发票批量下载 zip，按文件名内开票日期排序
- 烘焙 annotation 红章为图片（合并后印章不丢）
- 取得发票 -> 成本发票.pdf（A4 竖向双拼，上下各一张）
- 开具发票 -> 开具发票.pdf（原始横版页面直接合并）
- 校验期望发票号全部出现在成品文本中
用法:
  python post.py --outdir G:\2026年8月账目 --workdir <临时目录> \
    [--issued-zip X.zip --expect-issued 26..,26..] \
    [--received-zip Y.zip --expect-received 26..,26..]
"""
import argparse
import json
import re
import sys
import zipfile
from pathlib import Path

import fitz  # PyMuPDF

FPHM_RE = re.compile(r"26\d{18}")
DATE_RE = re.compile(r"_(\d{8})\.pdf$")


def extract_zip(zip_path: str, dest: Path):
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path) as zf:
        names = [n for n in zf.namelist() if n.lower().endswith(".pdf")]
        for n in names:
            data = zf.read(n)
            out = dest / Path(n).name
            out.write_bytes(data)
    return sorted(dest.glob("*.pdf"), key=lambda p: sort_key(p))


def sort_key(p: Path):
    m = DATE_RE.search(p.name)
    if m:
        return m.group(1)
    # 兜底：从文本里抽开票日期
    try:
        doc = fitz.open(p)
        text = "".join(pg.get_text() for pg in doc)
        doc.close()
        m2 = re.search(r"开票日期[：:]\s*(\d{4})\s*年\s*(\d{1,2})\s*月\s*(\d{1,2})", text)
        if m2:
            return "%s%02d%02d" % (m2.group(1), int(m2.group(2)), int(m2.group(3)))
    except Exception:
        pass
    return p.name


def bake(doc):
    """把 annotation（红章）烘焙成页面图片"""
    for page in doc:
        annots = list(page.annots() or [])
        if not annots:
            continue
        stamps = []
        for a in annots:
            pix = a.get_pixmap(matrix=fitz.Matrix(300 / 72, 300 / 72), alpha=True)
            if pix.width >= 5 and pix.height >= 5:
                stamps.append((a.rect, pix))
        for a in annots:
            page.delete_annot(a)
        for rect, pix in stamps:
            page.insert_image(rect, pixmap=pix, overlay=True)


def build_received(pdf_files, out_path: Path):
    """取得发票 -> A4 竖向双拼"""
    merged = fitz.open()
    for p in pdf_files:
        doc = fitz.open(p)
        merged.insert_pdf(doc)
        doc.close()
    bake(merged)

    A4_W, A4_H = fitz.paper_size("a4")
    half = A4_H / 2
    out = fitz.open()
    i = 0
    while i < len(merged):
        page = out.new_page(width=A4_W, height=A4_H)
        page.show_pdf_page(fitz.Rect(0, 0, A4_W, half), merged, i)
        i += 1
        if i < len(merged):
            page.show_pdf_page(fitz.Rect(0, half, A4_W, A4_H), merged, i)
            i += 1
    out.save(str(out_path), deflate=True, garbage=4)
    n = len(out)
    out.close()
    merged.close()
    return n


def build_issued(pdf_files, out_path: Path):
    """开具发票 -> 原始页面直接合并"""
    merged = fitz.open()
    for p in pdf_files:
        doc = fitz.open(p)
        merged.insert_pdf(doc)
        doc.close()
    bake(merged)
    merged.save(str(out_path), deflate=True, garbage=4)
    n = len(merged)
    merged.close()
    return n


def verify(pdf_path: Path, expect):
    doc = fitz.open(pdf_path)
    text = "".join(pg.get_text() for pg in doc)
    doc.close()
    found = set(FPHM_RE.findall(text))
    missing = [e for e in expect if e not in found]
    return missing


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--issued-zip", default="")
    ap.add_argument("--received-zip", default="")
    ap.add_argument("--expect-issued", default="")
    ap.add_argument("--expect-received", default="")
    ap.add_argument("--outdir", required=True)
    ap.add_argument("--workdir", required=True)
    a = ap.parse_args()

    outdir = Path(a.outdir)
    work = Path(a.workdir)
    outdir.mkdir(parents=True, exist_ok=True)
    work.mkdir(parents=True, exist_ok=True)
    report = {"issued": None, "received": None}
    fail = False

    if a.received_zip:
        expect = [x.strip() for x in a.expect_received.split(",") if x.strip()]
        files = extract_zip(a.received_zip, work / "received")
        print("取得发票 PDF %d 个: %s" % (len(files), ", ".join(p.name for p in files)))
        out = outdir / "成本发票.pdf"
        pages = build_received(files, out)
        missing = verify(out, expect)
        report["received"] = {"count": len(files), "pages": pages, "missing": missing}
        print("成本发票.pdf -> %d 页, 缺号: %s" % (pages, missing or "无"))
        if missing:
            fail = True

    if a.issued_zip:
        expect = [x.strip() for x in a.expect_issued.split(",") if x.strip()]
        files = extract_zip(a.issued_zip, work / "issued")
        print("开具发票 PDF %d 个: %s" % (len(files), ", ".join(p.name for p in files)))
        out = outdir / "开具发票.pdf"
        pages = build_issued(files, out)
        missing = verify(out, expect)
        report["issued"] = {"count": len(files), "pages": pages, "missing": missing}
        print("开具发票.pdf -> %d 页, 缺号: %s" % (pages, missing or "无"))
        if missing:
            fail = True

    print(json.dumps(report, ensure_ascii=False))
    sys.exit(1 if fail else 0)


if __name__ == "__main__":
    main()
