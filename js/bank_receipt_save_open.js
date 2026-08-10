// 点击"保存全部回单"并 dump 弹窗内容
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  return (async () => {
    const btn = Array.from(document.querySelectorAll('button, span, a'))
      .find(b => (b.innerText || '').trim() === '保存全部回单' && b.getBoundingClientRect().width > 0);
    if (!btn) return { ok: false, reason: 'save-all button not found' };
    btn.click();
    await sleep(1000);
    const wraps = Array.from(document.querySelectorAll('.ant-modal-wrap, .ant-modal'))
      .filter(e => e.getBoundingClientRect().width > 0);
    const dump = wraps.map(w => {
      const radios = Array.from(w.querySelectorAll('label, .ant-radio-wrapper, .ant-checkbox-wrapper'))
        .map(l => ({ text: (l.innerText || '').trim(), checked: !!(l.querySelector('input') || {}).checked || l.className.includes('checked') }));
      const btns = Array.from(w.querySelectorAll('button'))
        .map(b => (b.innerText || '').trim());
      return {
        title: ((w.querySelector('.ant-modal-title') || {}).innerText || '').trim(),
        bodyHead: ((w.querySelector('.ant-modal-body') || w).innerText || '').replace(/\s+/g, ' ').slice(0, 300),
        radios,
        btns
      };
    });
    return { ok: true, modals: dump };
  })();
})()
