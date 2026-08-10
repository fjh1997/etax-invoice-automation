// 打开指定菜单（按 onclick 里的菜单 key 匹配），返回点击结果与 mainWorkArea 新地址
(() => {
  const key = "__KEY__";
  const a = Array.from(document.querySelectorAll('#menu a[onclick]'))
    .find(e => (e.getAttribute('onclick') || '').includes(key));
  if (!a) return { ok: false, reason: 'menu anchor not found: ' + key };
  a.onclick();
  const f = document.querySelector('#mainWorkArea');
  return { ok: true, key, text: (a.textContent || '').trim(), src: f ? f.src : null };
})()
