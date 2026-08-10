(() => {
  const target = "__MENU__";
  const a = [...document.querySelectorAll('#menu a')].find(e => (e.getAttribute('title') || '').trim() === target);
  if (!a) return { ok: false, reason: 'menu anchor not found: ' + target };
  if (typeof a.onclick !== 'function') return { ok: false, reason: 'anchor has no onclick fn' };
  a.onclick();
  return { ok: true, clicked: target };
})()
