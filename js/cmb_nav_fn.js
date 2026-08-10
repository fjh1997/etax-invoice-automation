(() => {
  const out = { ok: true };
  out.hasNewCallFuncEx = typeof newCallFuncEx === 'function';
  if (out.hasNewCallFuncEx) out.src = String(newCallFuncEx).slice(0, 1500);
  // 主内容 frame 线索
  const fr = [...document.querySelectorAll('iframe, frame')].map(f => ({ id: f.id || '', name: f.name || '', src: (f.src || '').slice(0, 110) }));
  out.frames = fr;
  return out;
})()
