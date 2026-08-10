// 对账单：等待任务列表最新任务行"导出成功"，点该行"下载"
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const taskRows = () => {
    const wraps = Array.from(document.querySelectorAll('.ant-modal-wrap'))
      .filter(e => e.getBoundingClientRect().width > 0 && getComputedStyle(e).display !== 'none');
    const rows = [];
    for (const w of wraps) {
      for (const tr of w.querySelectorAll('tr')) {
        if (tr.querySelector('th')) continue;
        const txt = (tr.innerText || '').replace(/\s+/g, ' ').trim();
        if (!txt || txt.length < 8) continue;
        if (!/导出|正在/.test(txt)) continue;
        rows.push({ tr, txt });
      }
    }
    return rows;
  };
  return (async () => {
    const t0 = Date.now();
    for (let i = 0; i < 60; i++) {
      const rows = taskRows();
      if (rows.length) {
        const r = rows[0];
        if (/导出成功/.test(r.txt)) {
          const dl = Array.from(r.tr.querySelectorAll('a, button, span'))
            .find(e => (e.innerText || '').trim() === '下载' && e.getBoundingClientRect().width > 0);
          if (dl) { dl.click(); return { ok: true, waitedMs: Date.now() - t0, rowText: r.txt.slice(0, 200) }; }
          return { ok: false, reason: 'download link missing', rowText: r.txt.slice(0, 200) };
        }
        if (/导出失败/.test(r.txt)) return { ok: false, reason: 'export failed', rowText: r.txt.slice(0, 200) };
      }
      await sleep(2000);
    }
    return { ok: false, reason: 'timeout 120s', waitedMs: Date.now() - t0 };
  })();
})()
