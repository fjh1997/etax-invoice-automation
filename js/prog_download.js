(() => {
  function walk(root, out = [], seen = new Set()) {
    if (!root || seen.has(root)) return out;
    seen.add(root);
    out.push(root);
    (root.$children || []).forEach(c => walk(c, out, seen));
    return out;
  }

  const roots = [...document.querySelectorAll("*")].map(e => e.__vue__).filter(Boolean);
  if (!roots.length) return { ok: false, reason: "no_vue" };

  const all = [];
  for (const r of roots) {
    let top = r;
    while (top && top.$parent) top = top.$parent;
    walk(top, all);
  }

  const parent = [...new Set(all)].find(vm =>
    vm.$data &&
    Object.prototype.hasOwnProperty.call(vm.$data, "tableData") &&
    Object.prototype.hasOwnProperty.call(vm.$data, "pagination") &&
    vm.$options &&
    vm.$options.methods &&
    vm.$options.methods.downloadFailed
  );

  if (!parent || !parent.tableData || !parent.tableData.length) {
    return { ok: false, reason: "download_component_or_row_not_found" };
  }

  const wantLsh = "__LSH__";
  let row = null;
  if (wantLsh && wantLsh.indexOf("__") !== 0) {
    row = parent.tableData.find(r => String(r.lsh) === wantLsh);
  }
  if (!row) {
    row = parent.tableData.find(r =>
      Number(r.qddrmxzsl) > 0 &&
      Number(r.ywclcgsl) === Number(r.qddrmxzsl) &&
      Number(r.ywclsbsl) === 0
    ) || parent.tableData[0];
  }

  parent.downloadFailed(row);
  return {
    ok: true,
    row: {
      lsh: row.lsh,
      clztDm: row.clztDm,
      qddrmxzsl: row.qddrmxzsl,
      ywclcgsl: row.ywclcgsl,
      ywclsbsl: row.ywclsbsl
    }
  };
})()
