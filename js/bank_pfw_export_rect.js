// pfw：含"持仓数据"的结果弹窗中"导出Excel"按钮中心坐标（先滚入视野）
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  return (async () => {
    const wraps = Array.from(document.querySelectorAll('.pfw-modal-wrap'))
      .filter(e => getComputedStyle(e).display !== 'none' && e.getBoundingClientRect().width > 0);
    let btn = null;
    for (let i = wraps.length - 1; i >= 0; i--) {
      if (!/持仓数据/.test(wraps[i].innerText || '')) continue;
      btn = Array.from(wraps[i].querySelectorAll('button'))
        .find(b => (b.innerText || '').trim() === '导出Excel');
      if (btn) break;
    }
    if (!btn) {
      // 可能还在生成中：报告当前弹窗状态
      const txts = wraps.map(w => (w.innerText || '').replace(/\s+/g, ' ').slice(0, 120));
      return { ok: false, reason: 'export button not found', dialogs: txts };
    }
    btn.scrollIntoView({ block: 'center' });
    await sleep(400);
    const r = btn.getBoundingClientRect();
    if (r.width <= 0 || r.y + r.height / 2 > window.innerHeight) return { ok: false, reason: 'button out of viewport', y: r.y, vh: window.innerHeight };
    return { ok: true, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) };
  })();
})()
