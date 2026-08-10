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
  if (!inv) return { ok: false, reason: "invoiceQuery not found" };

  const keep = new Set(__KEEP__);
  const rows = (inv.tableData || []).filter(r => keep.has(r.fphm));
  if (!rows.length) return { ok: false, reason: "no matching rows in tableData" };

  inv.selectedRowData = rows;
  inv.selectedRowKeys = rows.map(r => r.fphm);
  inv.selectedRowDataMap = new Map(rows.map(r => [r.fphm, r]));
  inv.$forceUpdate && inv.$forceUpdate();

  return {
    ok: true,
    selectedLen: (inv.selectedRowData || []).length,
    rows: rows.map(r => ({ fphm: r.fphm, xsfmc: r.xsfmc, gmfmc: r.gmfmc, kprq: r.kprq, jshj: r.jshj }))
  };
})()
