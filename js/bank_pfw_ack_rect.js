// pfw：若存在含"已阅知"的可见弹窗，返回按钮中心坐标（帧内）
(() => {
  const wraps = Array.from(document.querySelectorAll('.pfw-modal-wrap, [role=dialog]'))
    .filter(e => getComputedStyle(e).display !== 'none' && e.getBoundingClientRect().width > 0);
  for (let i = wraps.length - 1; i >= 0; i--) {
    const btn = Array.from(wraps[i].querySelectorAll('button'))
      .find(b => (b.innerText || '').trim() === '已阅知');
    if (btn) {
      const r = btn.getBoundingClientRect();
      if (r.width > 0) return { needed: true, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) };
    }
  }
  return { needed: false };
})()
