(() => {
  const out = { ok: true, url: location.href, title: document.title, ready: document.readyState };
  out.frames = window.frames.length;
  out.iframes = [...document.querySelectorAll('iframe, frame')].map(f => (f.src || '').slice(0, 120));
  // 常见登录态线索
  out.bodyTextHead = (document.body && document.body.innerText || '').slice(0, 400);
  return out;
})()
