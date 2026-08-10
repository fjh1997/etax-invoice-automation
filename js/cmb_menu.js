(() => {
  const kw = /对账单|回单|交易明细|历史交易|电子账单|账户查询|账务/;
  const items = [];
  const seen = new Set();
  function scan(doc, prefix) {
    let all;
    try { all = doc.querySelectorAll('a, button, input[type=button], [onclick], [menuid], menuitem, li, span'); }
    catch (e) { return; }
    for (const el of all) {
      const t = (el.innerText || el.value || '').trim().replace(/\s+/g, ' ');
      if (!t || t.length > 30 || !kw.test(t)) continue;
      const key = prefix + '|' + t;
      if (seen.has(key)) continue; seen.add(key);
      items.push({
        frame: prefix,
        tag: el.tagName,
        text: t,
        href: (el.getAttribute && el.getAttribute('href') || '').slice(0, 100),
        onclick: (el.getAttribute && el.getAttribute('onclick') || '').slice(0, 140),
        menuid: el.getAttribute && el.getAttribute('menuid') || ''
      });
      if (items.length > 120) return;
    }
  }
  scan(document, 'top');
  for (let i = 0; i < window.frames.length; i++) {
    try { scan(window.frames[i].document, 'frame' + i); } catch (e) {}
  }
  return { ok: true, items };
})()
