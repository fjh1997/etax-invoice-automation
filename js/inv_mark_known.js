(() => {
  const btn = [...document.querySelectorAll("button")]
    .find(b => /我知道了/.test(b.innerText || "") && b.getBoundingClientRect().width > 0);
  if (!btn) return { ok: false, reason: "not found (可能未提交成功)" };
  btn.setAttribute("data-qw-ok-success", "1");
  return { ok: true };
})()
