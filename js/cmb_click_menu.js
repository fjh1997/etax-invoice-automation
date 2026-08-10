(() => {
  const target = "__MENU__";
  const lis = [...document.querySelectorAll('li, a, span')];
  const el = lis.find(e => (e.innerText || '').trim() === target);
  if (!el) return { ok: false, reason: 'menu item not found: ' + target };
  el.scrollIntoView({ block: 'center' });
  const r = el.getBoundingClientRect();
  el.click();
  return { ok: true, clicked: target, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2) };
})()
