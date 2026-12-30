"use strict";

// 页面与列表渲染。用户填写的文本插入 HTML 前必须通过 esc 转义。

function summary(es) {
  return `<div class="hero"><small>净销售额</small><strong>${money(es.reduce((s, e) => s + net(e), 0))}</strong><div>毛利 ${money(es.reduce((s, e) => s + profit(e), 0))} · 净售出 ${es.filter((e) => ["销售", "退货"].includes(e.kind)).reduce((s, e) => s - e.delta, 0)} 件</div></div>`;
}

function productRows(ps, action) {
  return (
    ps
      .map((p) => {
        const s = stock(p.id);
        return `<div class="row"><div><strong>${esc(p.name)}</strong><small>${esc([p.code, p.color, p.size].join(" · "))}</small><small>${money(p.price)} · 库存成本 ${money(s.v)}</small></div><button data-product="${p.id}" data-kind="${action || ""}"><b class="${s.n <= p.threshold ? "warn" : ""}">${s.n} 件</b> ›</button></div>`;
      })
      .join("") || '<p class="empty">还没有商品，先新增一款吧。</p>'
  );
}

function entryRows(es) {
  return (
    es
      .map(
        (e) =>
          `<div class="row ${e.void ? "void" : ""}"><div><strong>${esc(e.kind)} · ${esc(e.label)}</strong><small>${esc(new Date(e.date).toLocaleString("zh-CN"))} · ${e.delta > 0 ? "+" : ""}${e.delta} 件</small><small>${esc(e.note)} ${e.void ? " · 已撤销" : ""}</small></div><button data-entry="${e.id}">${money(e.kind === "进货" ? -e.delta * e.price : net(e))} ›</button></div>`,
      )
      .join("") || '<p class="empty">暂无记录</p>'
  );
}

function render() {
  $("#status").textContent = demo ? "演示中 · 不计入真账" : "本机账本 · 单人使用";
  $("#demo").textContent = demo ? "退出演示" : "进入演示";
  $("#nav").innerHTML = tabs
    .map(
      (t) =>
        `<button class="${page === t ? "active" : ""}" data-tab="${t}">${t}</button>`,
    )
    .join("");
  let html = demo
    ? '<div class="notice">练习记录退出后清空。<button data-action="reset">重新练习</button></div>'
    : "";
  if (page === "店铺") {
    const today = live().filter(
      (e) => new Date(e.date).toDateString() === new Date().toDateString(),
    );
    html +=
      summary(today) +
      '<div class="grid">' +
      ["销售", "进货", "退货", "盘点"]
        .map(
          (k) =>
            `<button class="${k === "销售" ? "gold" : "primary"}" data-action="${k}">${k === "销售" ? "卖货" : k}</button>`,
        )
        .join("") +
      '</div><section class="card"><h2>待补货</h2>' +
      productRows(book.products.filter((p) => stock(p.id).n <= p.threshold)) +
      '</section><section class="card"><h2>最近流水</h2>' +
      entryRows(book.entries.slice(0, 5)) +
      "</section>";
  }
  if (page === "库存")
    html +=
      '<div class="grid"><input id="search" placeholder="搜索款号、颜色、尺寸"><button class="primary" data-action="add">＋ 新增商品</button></div><div class="card" id="products">' +
      productRows(book.products) +
      "</div>";
  if (page === "流水")
    html += '<h2>全部流水</h2><div class="card">' + entryRows(book.entries) + "</div>";
  if (page === "报表") {
    html +=
      '<h2>经营报表</h2><select id="period"><option value="7">近 7 天</option><option value="1">今天</option><option value="30">近 30 天</option><option value="0">全部</option></select><div id="report"></div>';
  }
  if (page === "账本")
    html +=
      '<h2>账本与备份</h2><div class="card"><p>这份账只保存在当前手机和浏览器中，两部手机不会自动同步。请固定使用主屏幕上的应用入口。</p><button class="primary" data-action="backup">导出完整备份</button> <button data-action="csv">导出库存表格</button><p>建议每天收工后保存一份备份到「文件」或其他设备。清理网站数据、换手机可能丢失本机账本。</p><label>从备份恢复<input type="file" id="restore" accept=".json,application/json"></label></div><div class="card"><h2>装到手机桌面</h2><p>用 Safari 打开网址 → 分享 → 添加到主屏幕。首次联网打开并完成缓存后，可以离线记账。</p><p id="offline">正在检查离线缓存…</p></div>';
  $("#main").innerHTML = html;
  if (page === "库存")
    $("#search").oninput = (e) => {
      $("#products").innerHTML = productRows(
        book.products.filter((p) =>
          label(p).toLowerCase().includes(e.target.value.toLowerCase()),
        ),
      );
    };
  if (page === "报表") {
    $("#period").onchange = report;
    report();
  }
  if (page === "账本") {
    $("#restore").onchange = restore;
    if ("serviceWorker" in navigator)
      navigator.serviceWorker.ready.then(
        () => $("#offline") && ($("#offline").textContent = "离线资源已准备好。"),
      );
  }
}

function report() {
  let n = Number($("#period").value),
    start = new Date();
  start.setHours(0, 0, 0, 0);
  start.setDate(start.getDate() - n + 1);
  const es = live().filter((e) => !n || new Date(e.date) >= start);
  $("#report").innerHTML =
    summary(es) +
    `<div class="card">总库存 ${book.products.reduce((n, p) => n + stock(p.id).n, 0)} 件<p>库存成本 ${money(book.products.reduce((n, p) => n + stock(p.id).v, 0))}</p><small>毛利按移动加权平均成本计算，未扣房租、人工等费用。退货按退货日冲减。</small></div>`;
}
