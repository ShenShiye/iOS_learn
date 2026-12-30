"use strict";

// 按钮事件分发与应用启动。数据读取失败时停止记账。

$("#demo").onclick = () => {
  if (locked) return;
  demo = !demo;
  book = demo ? practice() : real;
  page = "店铺";
  render();
};

document.addEventListener("click", async (event) => {
  const el = event.target.closest("button");
  if (!el) return;
  try {
    if (el.dataset.tab) {
      page = el.dataset.tab;
      render();
    }
    if (el.dataset.product) {
      const p = book.products.find((p) => p.id === el.dataset.product);
      if (el.dataset.kind) move(p, el.dataset.kind);
      else {
        modal(
          label(p),
          ["销售", "进货", "盘点"]
            .map(
              (k) =>
                `<button type="button" data-product="${p.id}" data-kind="${k}">${k}</button>`,
            )
            .join(" "),
          async () => {},
        );
      }
    }
    if (el.dataset.entry) {
      const e = book.entries.find((e) => e.id === el.dataset.entry),
        p = book.products.find((p) => p.id === e.product);
      if (e.void) {
        alert("此记录已撤销。");
        return;
      }
      modal(
        "流水详情",
        `<p>${esc(e.label)}</p><p>${esc(e.kind)} ${Math.abs(e.delta)} 件 · 单价 ${money(e.price)}</p>${e.kind === "销售" && left(e) > 0 ? `<button type="button" data-refund="${e.id}">退货（可退 ${left(e)} 件）</button>` : ""}${live().find((r) => r.product === e.product)?.id === e.id ? `<button type="button" data-void="${e.id}">撤销这笔账</button>` : ""}`,
        async () => {},
      );
    }
    if (el.dataset.refund) {
      const e = book.entries.find((e) => e.id === el.dataset.refund);
      move(
        book.products.find((p) => p.id === e.product),
        "退货",
        e,
      );
    }
    if (el.dataset.void && confirm("撤销最后一笔有效流水并恢复库存？")) {
      const next = structuredClone(book),
        e = next.entries.find((e) => e.id === el.dataset.void);
      if (live().find((r) => r.product === e.product)?.id !== e.id)
        throw Error("只能撤销该规格最后一笔。");
      e.void = true;
      await save(next);
      $("#dialog").close();
    }
    const a = el.dataset.action;
    if (a === "add") add();
    if (a === "reset" && confirm("重置练习记录？")) {
      book = practice();
      render();
    }
    if (["销售", "进货", "盘点"].includes(a)) {
      page = "库存";
      render();
      $("#main").insertAdjacentHTML(
        "afterbegin",
        `<div class="notice">选择商品办理${a}</div>`,
      );
      $("#products").innerHTML = productRows(book.products, a);
      $("#search").oninput = (e) =>
        ($("#products").innerHTML = productRows(
          book.products.filter((p) => label(p).includes(e.target.value)),
          a,
        ));
    }
    if (a === "退货") {
      page = "流水";
      render();
      $("#main").innerHTML =
        "<h2>选择原销售单退货</h2>" +
        entryRows(live().filter((e) => e.kind === "销售" && left(e) > 0));
    }
    if (a === "backup")
      download(
        (demo ? "演示-" : "") +
          "箱包小账-" +
          new Date().toISOString().slice(0, 10) +
          ".json",
        JSON.stringify({ format: "bag-ledger-web-1", book }),
        "application/json",
      );
    if (a === "csv") {
      const cell = (v) =>
        '"' +
        String(v)
          .replace(/^[=+@-]/, "'$&")
          .replaceAll('"', '""') +
        '"';
      download(
        "库存.csv",
        "\ufeff" +
          [
            ["品名", "款号", "颜色", "尺寸", "库存", "售价"],
            ...book.products.map((p) => [
              p.name,
              p.code,
              p.color,
              p.size,
              stock(p.id).n,
              p.price / 100,
            ]),
          ]
            .map((r) => r.map(cell).join(","))
            .join("\r\n"),
        "text/csv",
      );
    }
  } catch (e) {
    alert(e.message);
  }
});

(async () => {
  try {
    const r = indexedDB.open("BagLedgerWeb", 1);
    r.onupgradeneeded = () => r.result.createObjectStore("data");
    db = await request(r);
    const data = await request(db.transaction("data").objectStore("data").get("ledger"));
    if (data) {
      real = validate(data.book);
      revision = data.revision;
      book = real;
    }
    render();
    navigator.storage?.persist?.();
    if ("serviceWorker" in navigator)
      navigator.serviceWorker.register("sw.js").catch(() => {});
  } catch (e) {
    $("#main").innerHTML =
      '<div class="notice">读取账本失败，已停止记账。请勿清除网站数据。</div>';
    console.error(e);
  }
})();
