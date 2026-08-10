(() => {
  function find(root, pred, out = [], seen = new Set()) {
    if (!root || seen.has(root)) return out;
    seen.add(root);
    if (pred(root)) out.push(root);
    (root.$children || []).forEach(c => find(c, pred, out, seen));
    return out;
  }

  const roots = [...document.querySelectorAll("*")].map(e => e.__vue__).filter(Boolean);
  if (!roots.length) return { ok: false, reason: "no_vue" };
  let top = roots[0];
  while (top && top.$parent) top = top.$parent;

  const inv = find(top, vm =>
    vm.$options &&
    (vm.$options.name === "invoiceQuery" ||
      vm.$options._componentTag === "invoiceQuery")
  )[0];

  if (inv && inv.toPlDrDcJdCx) {
    inv.toPlDrDcJdCx();
    return { ok: true, called: "toPlDrDcJdCx" };
  }
  return { ok: false, reason: "toPlDrDcJdCx missing" };
})()
