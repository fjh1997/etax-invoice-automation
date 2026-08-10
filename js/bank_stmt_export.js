// 对账单结果行：点击"导出PDF"
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  return (async () => {
    const rows = Array.from(document.querySelectorAll('.ant-table-tbody tr'))
      .filter(tr => tr.getBoundingClientRect().width > 0);
    for (const tr of rows) {
      const el = Array.from(tr.querySelectorAll('a, button, span'))
        .find(e => (e.innerText || '').trim() === '导出PDF' && e.getBoundingClientRect().width > 0);
      if (el) {
        el.click();
        await sleep(1500);
        // 是否弹出确认框
        const modals = Array.from(document.querySelectorAll('.ant-modal-wrap, .ant-message, .ant-notification'))
          .filter(e => e.getBoundingClientRect().width > 0);
        return {
          ok: true, clicked: true,
          rowText: (tr.innerText || '').replace(/\s+/g, ' ').slice(0, 120),
          modals: modals.map(m => (m.innerText || '').replace(/\s+/g, ' ').slice(0, 200))
        };
      }
    }
    return { ok: false, reason: 'exportPDF action not found' };
  })();
})()
