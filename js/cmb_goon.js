(() => {
  const out = { ok: true };
  out.hasGoOn = typeof goOnNewCallFuncEx === 'function';
  if (out.hasGoOn) out.src = String(goOnNewCallFuncEx).slice(0, 3000);
  return out;
})()
