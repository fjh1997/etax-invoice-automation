// pfw：返回 __LABEL__（如 2026年07月）卡片里"生成对账单"链接的中心坐标（帧内坐标）
(() => {
  const els = Array.from(document.querySelectorAll('p[class*=submitLink]'));
  for (const el of els) {
    let card = el.parentElement;
    for (let i = 0; i < 5 && card; i++) {
      if ((card.innerText || '').includes('__LABEL__')) break;
      card = card.parentElement;
    }
    if (card && (card.innerText || '').includes('__LABEL__')) {
      const r = el.getBoundingClientRect();
      if (r.width > 0) return { ok: true, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) };
    }
  }
  return { ok: false, reason: 'submitLink for __LABEL__ not found', count: els.length };
})()
