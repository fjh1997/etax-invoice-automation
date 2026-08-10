// 回单页：登记日期选"自定义"，用日历面板点选起止日期并查询（u03 frame）
// 占位符: __FROM__ __TO__ (YYYY-MM-DD)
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
  const visiblePickers = () => Array.from(document.querySelectorAll('.ant-picker input'))
    .filter(e => e.getBoundingClientRect().width > 0);
  const openPanel = () => {
    const ps = Array.from(document.querySelectorAll('.ant-picker-dropdown'))
      .filter(e => !e.classList.contains('ant-picker-dropdown-hidden') && e.getBoundingClientRect().width > 0);
    return ps.length ? ps[ps.length - 1] : null;
  };
  const headerText = p => (p.querySelector('.ant-picker-header') || {}).innerText || '';
  function targetHeader(dateStr) {
    const [y, m] = dateStr.split('-');
    return y + '年' + parseInt(m, 10) + '月';
  }

  async function pickDate(input, dateStr) {
    // 打开该输入框的面板
    for (let t = 0; t < 3 && !openPanel(); t++) {
      input.focus();
      clickEl(input);
      await sleep(400);
    }
    let p = openPanel();
    if (!p) return { ok: false, reason: 'panel did not open for ' + dateStr };
    // 翻页到目标月份
    const want = targetHeader(dateStr);
    for (let i = 0; i < 24; i++) {
      if (headerText(p).replace(/\s/g, '').includes(want)) break;
      // 面板显示的月份：解析 "2026年8月"
      const m = headerText(p).match(/(\d{4})\s*年\s*(\d{1,2})\s*月/);
      if (!m) return { ok: false, reason: 'cannot parse header: ' + headerText(p) };
      const cur = parseInt(m[1]) * 12 + parseInt(m[2]);
      const [ty, tm] = dateStr.split('-').map(Number);
      const tgt = ty * 12 + tm;
      const btn = tgt < cur ? p.querySelector('.ant-picker-header-prev-btn') : p.querySelector('.ant-picker-header-next-btn');
      if (!btn) return { ok: false, reason: 'nav button not found' };
      clickEl(btn);
      await sleep(250);
    }
    if (!headerText(p).replace(/\s/g, '').includes(want)) return { ok: false, reason: 'month not reached: ' + headerText(p) };
    // 点日期格子
    const cell = Array.from(p.querySelectorAll('td.ant-picker-cell'))
      .find(td => td.title === dateStr || (td.querySelector('.ant-picker-cell-inner') || {}).getAttribute && td.getAttribute('title') === dateStr);
    if (!cell) return { ok: false, reason: 'cell not found: ' + dateStr };
    clickEl(cell);
    await sleep(400);
    return { ok: true };
  }

  return (async () => {
    // 1) 登记日期下拉选"自定义"
    const sels = Array.from(document.querySelectorAll('.ant-select-selector'));
    const period = sels.find(el => {
      const r = el.getBoundingClientRect();
      return r.y > 85 && r.y < 120 && r.width < 200;
    });
    if (!period) return { ok: false, reason: 'period select not found' };
    const customOpt = () => Array.from(document.querySelectorAll('.ant-select-item-option'))
      .find(e => (e.innerText || '').trim() === '自定义' && e.getBoundingClientRect().width > 0);
    if (!(period.innerText || '').includes('自定义') && !customOpt()) {
      fire(period, 'mousedown', MouseEvent, { button: 0, buttons: 1 });
      period.click();
      await sleep(500);
    }
    const opt = customOpt();
    if (opt) { clickEl(opt); await sleep(500); }
    else if (!(period.innerText || '').includes('自定义')) {
      return { ok: false, reason: 'custom option not found' };
    }

    // 2) 面板点选起止日期
    let inputs = visiblePickers();
    if (inputs.length < 2) return { ok: false, reason: 'date inputs not found: ' + inputs.length };
    const r1 = await pickDate(inputs[0], '__FROM__');
    if (!r1.ok) return Object.assign({ stage: 'from' }, r1);
    document.body.click();
    await sleep(300);
    inputs = visiblePickers();
    const r2 = await pickDate(inputs[1], '__TO__');
    if (!r2.ok) return Object.assign({ stage: 'to' }, r2);
    document.body.click();
    await sleep(300);

    // 3) 查询
    const btn = Array.from(document.querySelectorAll('button'))
      .find(b => (b.innerText || '').trim() === '查询' && b.getBoundingClientRect().width > 0);
    if (!btn) return { ok: false, reason: 'query button not found' };
    btn.click();
    await sleep(2500);

    // 4) 结果统计
    inputs = visiblePickers();
    const pag = document.querySelector('.ant-pagination');
    const rows = Array.from(document.querySelectorAll('.ant-table-tbody tr'))
      .filter(tr => tr.getBoundingClientRect().width > 0 && !/暂无数据/.test(tr.innerText || ''));
    const totalText = (document.body.innerText.match(/共\s*\d+\s*笔/) || [''])[0];
    return {
      ok: true,
      from: inputs[0].value,
      to: inputs[1].value,
      periodText: (period.innerText || '').trim(),
      totalText,
      paginationText: pag ? pag.innerText.replace(/\s+/g, ' ').trim() : '',
      rowCount: rows.length,
    };
  })();
})()
