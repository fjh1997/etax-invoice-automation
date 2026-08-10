(() => {
  const dialog = [...document.querySelectorAll(".batch-down-dialog,.t-dialog")]
    .find(e => {
      const r = e.getBoundingClientRect();
      return r.width > 0 && r.height > 0 && /文件下载类型/.test(e.innerText || "");
    });
  if (!dialog) return { ok: false, reason: "dialog not found" };

  const pdf = [...dialog.querySelectorAll("label")]
    .find(e => /PDF文件/.test(e.innerText || e.textContent || ""));
  if (pdf) pdf.setAttribute("data-qw-pdf-checkbox", "1");

  // 优先直接写弹窗组件 formData.wjgs=['pdf']（受控 checkbox 真点击可能不生效，
  // 也可能与手动设置互相反转，所以设置成功后不要再点击 label）
  let wjgsSet = false, before = null;
  try {
    const vms = [...dialog.querySelectorAll("*")].map(e => e.__vue__).filter(Boolean);
    for (const v of vms) {
      let t = v;
      while (t) {
        if (t.$data && t.$data.formData &&
            Object.prototype.hasOwnProperty.call(t.$data.formData, "wjgs")) {
          before = JSON.stringify(t.$data.formData.wjgs);
          if (t.$set) t.$set(t.$data.formData, "wjgs", ["pdf"]);
          else t.$data.formData.wjgs = ["pdf"];
          t.$forceUpdate && t.$forceUpdate();
          wjgsSet = true;
          break;
        }
        t = t.$parent;
      }
      if (wjgsSet) break;
    }
  } catch (e) {}

  return { ok: true, labelMarked: !!pdf, wjgsSet, before };
})()
