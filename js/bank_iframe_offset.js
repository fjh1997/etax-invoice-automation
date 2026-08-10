// 顶层：mainWorkArea + 内层 ifrmMain 的绝对偏移
(() => {
  const mw = document.querySelector('#mainWorkArea');
  if (!mw) return { ok: false, reason: 'no mainWorkArea' };
  const r0 = mw.getBoundingClientRect();
  let ix = 0, iy = 0;
  try {
    const doc = mw.contentDocument;
    if (doc) {
      const inner = doc.querySelector('iframe[name=ifrmMain], iframe[src*=pfw], iframe[src*=u03]');
      if (inner) {
        const r1 = inner.getBoundingClientRect();
        ix = r1.x; iy = r1.y;
      }
    }
  } catch (e) { /* 跨域则内层偏移取 0 */ }
  return { ok: true, x: Math.round(r0.x + ix), y: Math.round(r0.y + iy) };
})()
