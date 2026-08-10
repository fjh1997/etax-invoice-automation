// 对账单页：把起止月份都设为 __MONTH__ (YYYY-MM)，不点查询
(() => {
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  function fire(el, type, Ctor, extra = {}) {
    el.dispatchEvent(new Ctor(type, Object.assign({ bubbles: true, cancelable: true, view: window }, extra)));
  }
  function clickEl(el) {
    fire(el, 'pointerdown', PointerEvent, { button: 0, buttons: 1 });
    fire(el, 'mousedown', MouseEvent, { button: 0, buttons: 1 });
    fire(el, 'pointerup', PointerEvent, { button: 0 });
    fire(el, 'mouseup', MouseEvent, { button: 0 });
    el.click();
  }
  const openPanel = () => {
    const ps = Array.from(document.querySelectorAll('.ant-picker-dropdown'))
      .filter(e => !e.classList.contains('ant-picker-dropdown-hidden') && e.getBoundingClientRect().width > 0);
    return ps.length ? ps[ps.length - 1] : null;
  };

  async function setMonth(input, ym) {
    for (let t = 0; t < 3 && !openPanel(); t++) {
      input.focus();
      clickEl(input);
      await sleep(400);
    }
    const p = openPanel();
    if (!p) return { ok: false, reason: 'panel did not open' };
    for (let i = 0; i < 36; i++) {
      const cell = Array.from(p.querySelectorAll('td.ant-picker-cell'))
        .find(td => td.getAttribute('title') === ym);
      if (cell) { clickEl(cell); await sleep(400); return { ok: true }; }
      // 判断方向：取面板里任一月份格子的 title 比较
      const any = Array.from(p.querySelectorAll('td.ant-picker-cell'))
        .map(td => td.getAttribute('title')).filter(t => /^\d{4}-\d{2}$/.test(t || ''))[0];
      if (!any) return { ok: false, reason: 'no month cells' };
      const cur = parseInt(any.slice(0, 4)) * 12 + parseInt(any.slice(5, 7));
      const tgt = parseInt(ym.slice(0, 4)) * 12 + parseInt(ym.slice(5, 7));
      const btn = tgt < cur
        ? p.querySelector('.ant-picker-header-prev-btn') || p.querySelector('.ant-picker-header-super-prev-btn')
        : p.querySelector('.ant-picker-header-next-btn') || p.querySelector('.ant-picker-header-super-next-btn');
      if (!btn) return { ok: false, reason: 'nav button not found' };
      clickEl(btn);
      await sleep(250);
    }
    return { ok: false, reason: 'month not reached' };
  }

  return (async () => {
    const inputs = Array.from(document.querySelectorAll('.ant-picker input'))
      .filter(e => e.getBoundingClientRect().width > 0);
    if (inputs.length < 2) return { ok: false, reason: 'month inputs not found: ' + inputs.length };
    const r1 = await setMonth(inputs[0], '__MONTH__');
    if (!r1.ok) return Object.assign({ stage: 'start' }, r1);
    document.body.click();
    await sleep(300);
    const r2 = await setMonth(inputs[1], '__MONTH__');
    if (!r2.ok) return Object.assign({ stage: 'end' }, r2);
    document.body.click();
    await sleep(300);
    return { ok: true, from: inputs[0].value, to: inputs[1].value };
  })();
})()
