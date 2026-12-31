"use strict";

function empty(name, message) {
  return `<div class="empty">${icon(name)}<p>${esc(message)}</p></div>`;
}

function thumbnail(product) {
  const photo = photoSource(product.photo);
  return photo
    ? `<img class="thumb" src="${photo}" alt="" loading="lazy" />`
    : `<span class="thumb">${icon("bag")}</span>`;
}

function productRows(products, action = "") {
  if (!products.length) return empty("库存", "没有符合条件的商品。");
  return products
    .map((p) => {
      const s = stock(p.id);
      const detail = [p.code, p.color, p.size, p.category].filter(Boolean).join(" · ");
      return `<button type="button" class="item-row" data-product="${esc(p.id)}"
      data-kind="${esc(action)}" ${action === "销售" && !s.n ? "disabled" : ""}>
      ${thumbnail(p)}
      <span class="row-copy"><strong>${esc(p.name)}</strong><small>${esc(detail)}</small></span>
      <span class="row-amount">
        <b class="${s.n <= p.threshold && !p.archived ? "warn" : ""}">${s.n} 件</b>
        <small>${p.archived ? "已停用" : money(p.price)}</small>
      </span>${icon("next")}</button>`;
    })
    .join("");
}

function entryRows(entries, refund = false) {
  if (!entries.length)
    return empty("流水", refund ? "没有可退货的销售单。" : "没有符合条件的流水。");
  return entries
    .map((e) => {
      const total = e.kind === "进货" ? e.delta * e.price : net(e);
      return `<button type="button" class="item-row ${e.void ? "void" : ""}"
        data-entry="${esc(e.id)}" ${refund ? 'data-direct-refund="true"' : ""}>
      <span class="thumb operation">${icon(e.kind)}</span>
      <span class="row-copy">
        <strong>${esc(e.label)}</strong>
        <small>${e.kind} · ${esc(new Date(e.date).toLocaleString("zh-CN"))}${e.staff ? " · " + esc(e.staff) : ""}</small>
      </span>
      <span class="row-amount">
        <b>${e.kind === "盘点" ? "库存调整" : money(total)}</b>
        <small>${e.void ? "已撤销" : (e.delta > 0 ? "+" : "") + e.delta + " 件"}</small>
      </span>${icon("next")}</button>`;
    })
    .join("");
}

function homePage() {
  const now = new Date();
  const today = live().filter((e) => dayKey(new Date(e.date)) === dayKey(now));
  const t = totals(today);
  const low = book.products
    .filter((p) => !p.archived && stock(p.id).n <= p.threshold)
    .sort((a, b) => stock(a.id).n - stock(b.id).n);
  return `
    <section class="hero">
      <div class="hero-summary">
        <div>
          <p>${esc(now.toLocaleDateString("zh-CN", { month: "long", day: "numeric", weekday: "long" }))}</p>
          <span>今日净销售额</span>
          <strong class="hero-total">${money(t.net)}</strong>
        </div>
        <img src="icons/icon.png" alt="" />
      </div>
      <div class="hero-metrics">
        ${stat("净售出", t.units + " 件")}
        ${stat("今日毛利", money(t.profit))}
        ${stat("总库存", inventoryTotals().units + " 件")}
      </div>
    </section>
    <div class="grid home-actions">
      ${movementKinds
        .map((kind) =>
          button(
            kind,
            kind === "销售" ? "卖货" : kind === "退货" ? "顾客退货" : kind,
            `class="${kind === "销售" ? "gold" : kind === "进货" ? "primary" : "white"}" data-action="${kind}"`,
          ),
        )
        .join("")}
    </div>
    ${
      book.products.length
        ? ""
        : `<section class="card empty-onboard">
      <h2>先加一款商品</h2><p>按款号、颜色、尺寸区分库存。</p>
      ${button("plus", "新增商品", 'class="primary" data-action="add"')}
    </section>`
    }
    <section class="card">
      <div class="row-heading"><h2>待补货 <small>${low.length} 款</small></h2>
      ${button("next", "查看全部", 'class="quiet" data-action="low"')}</div>
      ${low.length ? productRows(low.slice(0, 4)) : empty("check", "暂时没有需要补货的商品。")}
    </section>
    <section class="card">
      <div class="row-heading"><h2>最近流水</h2>${button("流水", "全部流水", 'class="quiet" data-tab="流水"')}</div>
      ${entryRows(book.entries.slice(0, 5))}
    </section>`;
}

function searchBox(id, placeholder, value) {
  return `<label class="search-field">${icon("search")}
    <input type="search" id="${id}" aria-label="${placeholder}" placeholder="${placeholder}" value="${esc(value)}" />
  </label>`;
}

function inventoryPage() {
  const filters = inventoryAction
    ? ["全部", "有货", "待补货"]
    : ["全部", "有货", "待补货", "已停用"];
  return `
    <div class="row-heading"><h2>${inventoryAction ? inventoryAction + " · 选商品" : "库存"}</h2>
      ${button("plus", "新增商品", 'class="primary" data-action="add"')}</div>
    ${inventoryAction ? button("back", "返回全部库存", 'class="quiet" data-tab="库存"') : ""}
    ${searchBox("search", "搜索品名、款号、颜色、尺寸", searchText)}
    <div class="chips" aria-label="库存筛选">
      ${filters
        .map((f) =>
          button(
            f === "待补货" ? "进货" : f === "已停用" ? "archive" : "库存",
            f,
            `data-filter="${f}" aria-pressed="${f === inventoryFilter}"`,
          ),
        )
        .join("")}
    </div>
    <section class="card" id="products"></section>`;
}

function renderProducts() {
  const products = book.products.filter((p) => {
    if (Boolean(p.archived) !== (inventoryFilter === "已停用")) return false;
    if (inventoryFilter === "有货" && !stock(p.id).n) return false;
    if (inventoryFilter === "待补货" && stock(p.id).n > p.threshold) return false;
    return matches([label(p), p.supplier, p.category].join(" "), searchText);
  });
  $("#products").innerHTML =
    `<p class="helper">${products.length} 个规格 · ${products.reduce((sum, p) => sum + stock(p.id).n, 0)} 件</p>` +
    productRows(products, inventoryAction);
}

function historyPage() {
  return `
    <h2>${returnsOnly ? "顾客退货" : "流水"}</h2>
    ${
      returnsOnly
        ? `<p class="helper">选原销售单，按原单金额退货。</p>
      ${button("back", "返回全部流水", 'class="quiet" data-tab="流水"')}`
        : ""
    }
    ${searchBox("history-query", "搜索商品、经手人或备注", historyQuery)}
    <div class="filter-row">
      ${
        returnsOnly
          ? ""
          : `<label>类型<select id="history-kind">
        <option value="">全部类型</option>${movementKinds.map((k) => `<option ${k === historyKind ? "selected" : ""}>${k}</option>`).join("")}
      </select></label>`
      }
      <label>日期<input id="history-date" type="date" value="${esc(historyDate)}" /></label>
    </div>
    <section class="card" id="entries"></section>`;
}

function renderHistory() {
  const entries = book.entries.filter((e) => {
    if (returnsOnly) {
      if (e.kind !== "销售" || e.void || left(e) <= 0) return false;
    } else if (historyKind && e.kind !== historyKind) return false;
    if (historyDate && dayKey(new Date(e.date)) !== historyDate) return false;
    return matches([e.label, e.staff, e.note].join(" "), historyQuery);
  });
  $("#entries").innerHTML = entryRows(entries, returnsOnly);
}

function settingsPage() {
  return `
    <h2>账本与备份</h2>
    <section class="card">
      <h3>本机账本</h3>
      <p class="helper">记录保存在这部手机。建议每天导出备份到「文件」。</p>
      ${
        demo
          ? ""
          : `<label>经手人<input id="staff" maxlength="30" value="${esc(staffName)}" placeholder="例如：店主" /></label>
        ${button("check", "保存经手人", 'data-action="staff"')}`
      }
    </section>
    <section class="card">
      <h3>导出与恢复</h3>
      <div class="settings-actions">
        ${button("download", "导出完整备份", 'class="primary" data-action="backup"')}
        ${button("库存", "导出库存表格", 'data-action="csv"')}
        ${button("流水", "导出流水表格", 'data-action="entries-csv"')}
        ${button("restore", "从备份恢复", 'data-action="restore"')}
        <input type="file" id="restore" accept=".json,application/json" hidden />
      </div>
      <p class="helper">支持网页版备份和箱包小账原生版的 JSON 备份。</p>
    </section>
    <section class="card">
      <h3>在 iPhone 主屏幕使用</h3>
      <p>在 Safari 中点「分享」→「添加到主屏幕」。</p>
      <p class="helper" id="offline">正在检查离线缓存…</p>
    </section>`;
}

function render() {
  $("#status").textContent = demo ? "演示账本" : "本机账本";
  $("#demo").innerHTML = icon(demo ? "close" : "play") + (demo ? "退出演示" : "进入演示");
  $("#demo").disabled = false;
  $("#nav").innerHTML = tabs
    .map((tab) =>
      button(tab, tab, `data-tab="${tab}" ${page === tab ? 'aria-current="page"' : ""}`),
    )
    .join("");
  const pages = {
    店铺: homePage,
    库存: inventoryPage,
    流水: historyPage,
    报表: reportPage,
    账本: settingsPage,
  };
  const banner = demo
    ? `<div class="notice">${icon("play")}<span>演示中 · 不计入真账</span>
        ${button("reset", "重新练习", 'class="quiet" data-action="reset"')}</div>`
    : "";
  $("#main").innerHTML = banner + pages[page]();
  if (page === "库存") {
    renderProducts();
    $("#search").oninput = (event) => {
      searchText = event.target.value;
      renderProducts();
    };
  }
  if (page === "流水") {
    renderHistory();
    $("#history-query").oninput = (event) => {
      historyQuery = event.target.value;
      renderHistory();
    };
    if ($("#history-kind"))
      $("#history-kind").onchange = (event) => {
        historyKind = event.target.value;
        renderHistory();
      };
    $("#history-date").onchange = (event) => {
      historyDate = event.target.value;
      renderHistory();
    };
  }
  if (page === "报表") {
    renderReport();
    if ($("#report-date"))
      $("#report-date").onchange = (event) => {
        reportDate = event.target.value;
        selectedDay = "";
        renderReport();
      };
  }
  if (page === "账本") {
    $("#restore").onchange = restore;
    updateOfflineStatus();
  }
}
