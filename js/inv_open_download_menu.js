(() => {
  const btn = [...document.querySelectorAll("button")]
    .find(b =>
      (b.innerText || "").trim() === "下载" &&
      b.getBoundingClientRect().width > 0 &&
      b.getBoundingClientRect().height > 0
    );
  if (!btn) return { ok: false, reason: "download button not found" };
  btn.setAttribute("data-qw-download-top", "1");

  // 优先沿 Vue $parent 找 TPopup 调 handleOpen（比真实点击可靠）
  let el = btn, vm = null, d = 0;
  while (el && d < 40) {
    if (el.__vue__) { vm = el.__vue__; break; }
    el = el.parentElement; d++;
  }
  let opened = false;
  if (vm) {
    let t = vm;
    while (t) {
      const nm = (t.$options && (t.$options.name || t.$options._componentTag)) || "";
      if (/popup/i.test(nm) && typeof t.handleOpen === "function") {
        try {
          t.handleOpen({ trigger: "click", e: new MouseEvent("click") });
          opened = true;
        } catch (e) {}
        break;
      }
      t = t.$parent;
    }
  }
  if (!opened) btn.click();
  return { ok: true, opened };
})()
