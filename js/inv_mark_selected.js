(() => {
  const el = [...document.querySelectorAll(".t-popup div, .t-popup li, [role=menuitem]")]
    .find(e => (e.innerText || e.textContent || "").replace(/\s+/g, " ").trim() === "下载选中");
  if (!el) return { ok: false, reason: "menu not visible" };
  el.setAttribute("data-qw-download-selected", "1");
  return { ok: true };
})()
