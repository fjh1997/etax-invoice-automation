(() => {
  const lis = [...document.querySelectorAll('li')].filter(e => (e.innerText || '').trim() === '批量回单打印');
  if (!lis.length) return { ok: false, reason: 'not found' };
  const li = lis[0];
  // 向上找容器，输出层级与关键属性
  const chain = [];
  let cur = li;
  for (let i = 0; i < 6 && cur; i++) {
    chain.push({
      tag: cur.tagName,
      id: cur.id || '',
      cls: (typeof cur.className === 'string' ? cur.className : '').slice(0, 80),
      style: (cur.getAttribute && cur.getAttribute('style') || '').slice(0, 80),
      onclick: (cur.getAttribute && cur.getAttribute('onclick') || '').slice(0, 120)
    });
    cur = cur.parentElement;
  }
  return { ok: true, chain, liOuter: li.outerHTML.slice(0, 500) };
})()
