// 点击弹窗"确定"，轮询直到出现含"下载"按钮的结果行
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const visModals = () => Array.from(document.querySelectorAll('.ant-modal-wrap'))
    .filter(e => e.getBoundingClientRect().width > 0 && getComputedStyle(e).display !== 'none');
  return (async () => {
    // 点确定
    let ok = null;
    for (const w of visModals()) {
      ok = Array.from(w.querySelectorAll('button')).find(b => (b.innerText || '').trim() === '确定');
      if (ok) break;
    }
    if (!ok) return { ok: false, reason: 'confirm button not found' };
    ok.click();
    const t0 = Date.now();
    // 轮询结果：最多 90s
    for (let i = 0; i < 45; i++) {
      await sleep(2000);
      for (const w of visModals()) {
        const rows = Array.from(w.querySelectorAll('table tr, .ant-table-tbody tr'));
        for (const tr of rows) {
          const txt = (tr.innerText || '').replace(/\s+/g, ' ');
          if (!txt) continue;
          const dl = Array.from(tr.querySelectorAll('a, button, span'))
            .find(e => (e.innerText || '').trim() === '下载' && e.getBoundingClientRect().width > 0);
          if (dl) {
            return { ok: true, waitedMs: Date.now() - t0, rowText: txt.slice(0, 300), polls: i + 1 };
          }
        }
      }
    }
    // 超时：dump 当前可见弹窗状态
    const dump = visModals().map(w => (w.innerText || '').replace(/\s+/g, ' ').slice(0, 400));
    return { ok: false, reason: 'download row not appeared in 90s', waitedMs: Date.now() - t0, modals: dump };
  })();
})()
