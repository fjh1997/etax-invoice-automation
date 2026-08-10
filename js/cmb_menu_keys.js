(() => {
  const items = [];
  for (const a of document.querySelectorAll('#menu a[onclick]')) {
    const t = (a.getAttribute('title') || a.innerText || '').trim();
    const oc = a.getAttribute('onclick') || '';
    const m = oc.match(/key=([^&']+)/);
    if (t && m) items.push({ name: t, key: decodeURIComponent(m[1]) });
  }
  return { ok: true, count: items.length, items };
})()
