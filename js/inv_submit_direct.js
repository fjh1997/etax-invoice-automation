// 直接调用 batch-down-modal 提交下载任务（绕过下拉菜单）
// 前提：invoiceQuery.selectedRowData 已有勾选行
(async () => {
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
  const nameOf = vm => (vm.$options && (vm.$options.name || vm.$options._componentTag)) || "(anon)";
  const inv = find(top, vm => nameOf(vm) === "invoiceQuery")[0];
  const modal = find(top, vm => nameOf(vm) === "batch-down-modal")[0];
  if (!inv) return { ok: false, reason: "invoiceQuery not found" };
  if (!modal) return { ok: false, reason: "batch-down-modal not found" };
  const rows = inv.selectedRowData || [];
  if (!rows.length) return { ok: false, reason: "no rows selected" };

  // 与真实 UI 一致：映射成 {Fphm, Kprq, Xsfmc, Gmfmc} 再传给弹窗
  const list = rows.map(r => ({ Fphm: r.fphm, Kprq: r.kprq, Xsfmc: r.xsfmc, Gmfmc: r.gmfmc }));
  modal.setDialogInfo({ visible: true, fpxxList: list });
  if (modal.$set) modal.$set(modal.formData, "wjgs", ["pdf"]);
  else modal.formData.wjgs = ["pdf"];
  await modal.$nextTick();

  try { await modal.onConfirm(); } catch (e) {
    return { ok: false, reason: "onConfirm threw: " + (e && e.message || e) };
  }
  await modal.$nextTick();
  await new Promise(r => setTimeout(r, 500));

  const vis = !!(modal.modalInfo && modal.modalInfo.visible);
  return {
    ok: !vis, // 成功后弹窗会关闭
    dialogClosed: !vis,
    fphm: rows.map(r => r.fphm),
    count: rows.length
  };
})()
