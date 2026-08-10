(() => {
  function find(root, pred, out = [], seen = new Set()) {
    if (!root || seen.has(root)) return out;
    seen.add(root);
    if (pred(root)) out.push(root);
    (root.$children || []).forEach(c => find(c, pred, out, seen));
    return out;
  }

  const roots = [...document.querySelectorAll("*")].map(e => e.__vue__).filter(Boolean);
  if (!roots.length) return { ok: false, reason: "no_vue (未登录或页面未加载)" };
  let top = roots[0];
  while (top && top.$parent) top = top.$parent;

  const panel = find(top, vm =>
    vm.$options &&
    (vm.$options.name === "search-control-panel" ||
      vm.$options._componentTag === "search-control-panel")
  )[0];
  const inv = find(top, vm =>
    vm.$options &&
    (vm.$options.name === "invoiceQuery" ||
      vm.$options._componentTag === "invoiceQuery")
  )[0];
  if (!panel || !inv) return { ok: false, reason: "component not found" };

  const fd = panel.formData;
  const set = (k, v) => panel.$set ? panel.$set(fd, k, v) : (fd[k] = v);

  set("gjbq", "__TYPE__"); // "1"=开具发票 "2"=取得发票
  set("kprqq", "__DATE_FROM__");
  set("kprqz", "__DATE_TO__");
  set("tfrqq", "__DATE_FROM__");
  set("tfrqz", "__DATE_TO__");
  set("fplyDm", fd.fplyDm || "0");
  set("fplxDm", []);
  if (!Array.isArray(fd.fpztDm) || !fd.fpztDm.length) {
    set("fpztDm", ["01", "02", "03", "04"]);
  }

  panel.$forceUpdate && panel.$forceUpdate();

  const btn = [...document.querySelectorAll("button")]
    .find(b => (b.innerText || "").trim() === "查询");
  if (btn) btn.click();

  return { ok: true, clicked: !!btn, gjbq: fd.gjbq, kprqq: fd.kprqq, kprqz: fd.kprqz };
})()
