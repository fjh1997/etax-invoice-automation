(() => {
  const okBtn = [...document.querySelectorAll("button")]
    .find(b =>
      (b.innerText || "").trim() === "确认" &&
      b.getBoundingClientRect().width > 0 &&
      b.getBoundingClientRect().height > 0
    );
  if (!okBtn) return { ok: false, reason: "confirm not found" };
  if (okBtn.disabled) return { ok: false, reason: "confirm disabled" };
  okBtn.setAttribute("data-qw-confirm-download", "1");
  return { ok: true };
})()
