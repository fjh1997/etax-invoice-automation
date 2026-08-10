(() => {
  function walk(root, out = [], seen = new Set()) {
    if (!root || seen.has(root)) return out;
    seen.add(root);
    out.push(root);
    (root.$children || []).forEach(c => walk(c, out, seen));
    return out;
  }

  const roots = [...document.querySelectorAll("*")].map(e => e.__vue__).filter(Boolean);
  if (!roots.length) return { ok: false, reason: "no_vue (未登录或页面未加载)" };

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
    vm.$options.methods.queryList
  );

  const panel = parent && parent.$refs && parent.$refs.queryControl;
  if (!parent || !panel) return { ok: false, reason: "parent_or_panel_not_found" };

  panel.formData.dcrwssgnDm = ["0202"]; // 发票批量下载
  panel.formData.dcrwztDm = ["00", "01", "02", "03"];
  panel.formData.tjrqq = "__DATE_FROM__";
  panel.formData.tjrqz = "__DATE_TO__";
  panel.$forceUpdate && panel.$forceUpdate();

  return Promise.resolve(parent.queryList(true)).then(() => ({
    ok: true,
    rows: (parent.tableData || []).map(r => ({
      lsh: r.lsh,
      lrrq: r.lrrq,
      clztDm: r.clztDm,
      qddrmxzsl: r.qddrmxzsl,
      ywclcgsl: r.ywclcgsl,
      ywclsbsl: r.ywclsbsl,
      wjm: r.wjm
    }))
  }));
})()
