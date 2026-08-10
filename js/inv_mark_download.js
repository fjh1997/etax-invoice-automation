(() => {
  const btn = [...document.querySelectorAll("button")]
    .find(b =>
      (b.innerText || "").trim() === "下载" &&
      b.getBoundingClientRect().width > 0 &&
      b.getBoundingClientRect().height > 0
    );
  if (!btn) return { ok: false, reason: "download button not found" };
  btn.setAttribute("data-qw-download-top", "1");
  return { ok: true };
})()
