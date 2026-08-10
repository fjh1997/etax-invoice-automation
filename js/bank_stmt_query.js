// 对账单页：点击查询并 dump 结果表格
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  return (async () => {
    const btn = Array.from(document.querySelectorAll('button'))
      .find(b => (b.innerText || '').trim() === '查询' && b.getBoundingClientRect().width > 0);
    if (!btn) return { ok: false, reason: 'query button not found' };
    btn.click();
    await sleep(3500);
    const rows = Array.from(document.querySelectorAll('.ant-table-tbody tr'))
      .filter(tr => tr.getBoundingClientRect().width > 0);
    return {
      ok: true,
      rowCount: rows.length,
      rows: rows.slice(0, 6).map(tr => ({
        text: (tr.innerText || '').replace(/\s+/g, ' ').slice(0, 150),
        actions: Array.from(tr.querySelectorAll('a, button, span'))
          .map(e => (e.innerText || '').trim())
          .filter(t => t && t.length < 12).slice(0, 8)
      })),
      totalText: (document.body.innerText.match(/共\s*\d+\s*[笔份条]/) || [''])[0]
    };
  })();
})()
