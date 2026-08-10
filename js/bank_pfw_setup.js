// pfw 理财对账页：切换到代销(SA)维度并选择账户（占位符 __ACCT__）
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  function fire(el, type, Ctor, extra = {}) {
    el.dispatchEvent(new Ctor(type, Object.assign({ bubbles: true, cancelable: true, view: window }, extra)));
  }
  return (async () => {
    // 1) SA 维度单选（公司名称（代销））
    const radios = Array.from(document.querySelectorAll('input[type=radio]'));
    const sa = radios.find(r => {
      const lab = r.closest('label') || r.parentElement;
      return lab && /代销/.test(lab.innerText || '');
    });
    if (sa && !sa.checked) {
      const lab = sa.closest('label') || sa.parentElement;
      fire(lab, 'mousedown', MouseEvent, { button: 0, buttons: 1 });
      lab.click();
      sa.click();
      await sleep(1200);
    }
    // 2) 账户下拉
    const selText = () => (Array.from(document.querySelectorAll('.pfw-select-selector'))
      .filter(e => e.getBoundingClientRect().width > 0)
      .map(e => (e.innerText || ''))[0] || '');
    if (!selText().includes('__ACCT__')) {
      const sels = Array.from(document.querySelectorAll('.pfw-select-selector'))
        .filter(e => e.getBoundingClientRect().width > 0);
      if (!sels.length) return { ok: false, reason: 'account select not found' };
      fire(sels[0], 'mousedown', MouseEvent, { button: 0, buttons: 1 });
      sels[0].click();
      await sleep(800);
      const opts = Array.from(document.querySelectorAll('.pfw-select-item-option, .pfw-select-item'))
        .filter(e => e.getBoundingClientRect().width > 0);
      const tgt = opts.find(e => (e.innerText || '').includes('__ACCT__'));
      if (!tgt) return { ok: false, reason: 'account option not found', opts: opts.map(e => (e.innerText || '').slice(0, 60)) };
      fire(tgt, 'mousedown', MouseEvent, { button: 0, buttons: 1 });
      tgt.click();
      await sleep(1200);
    }
    return { ok: true, account: selText().replace(/\s+/g, ' ').slice(0, 40), saChecked: !!(sa && sa.checked) };
  })();
})()
