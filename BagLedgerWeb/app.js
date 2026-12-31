"use strict";

function goTo(tab) {
  page = tab;
  inventoryAction = "";
  inventoryFilter = "全部";
  searchText = "";
  returnsOnly = false;
  historyKind = "";
  historyQuery = "";
  historyDate = "";
}

$("#demo").onclick = () => {
  if (!ready || locked) return;
  demo = !demo;
  book = demo ? practice() : real;
  goTo("店铺");
  render();
  window.scrollTo(0, 0);
};

async function toggleArchive(productId) {
  const product = book.products.find((p) => p.id === productId);
  if (stock(product.id).n !== 0) throw Error("库存清零后才能停用。");
  if (
    !product.archived &&
    !confirm("停用后商品不会出现在日常库存里，流水会保留。确认停用？")
  )
    return;
  locked = true;
  try {
    const next = structuredClone(book);
    next.products.find((p) => p.id === productId).archived = !product.archived;
    await save(next);
    $("#dialog").close();
    notify(product.archived ? "商品已恢复" : "商品已停用");
  } finally {
    locked = false;
  }
}

async function undo(entryId) {
  const original = book.entries.find((e) => e.id === entryId);
  if (live().find((e) => e.product === original.product)?.id !== entryId)
    throw Error("只能撤销该规格最后一笔有效流水。");
  const product = book.products.find((p) => p.id === original.product);
  if (product.archived && stock(product.id).n - original.delta !== 0)
    throw Error("请先恢复该商品，再撤销这笔流水。");
  if (!confirm("撤销这笔流水并恢复库存与账目？")) return;
  locked = true;
  try {
    const next = structuredClone(book);
    const entry = next.entries.find((e) => e.id === entryId);
    entry.void = true;
    entry.voidBy = demo ? "练习" : staffName;
    entry.voidDate = new Date().toISOString();
    if (entry.kind === "进货") {
      const purchase = next.entries.find(
        (e) => e.product === product.id && !e.void && e.kind === "进货",
      );
      if (purchase && product.buy === entry.price)
        next.products.find((p) => p.id === product.id).buy = purchase.price;
    }
    await save(next);
    $("#dialog").close();
    notify("已撤销，流水仍可查阅");
  } finally {
    locked = false;
  }
}

function refund(entryId) {
  const entry = book.entries.find((e) => e.id === entryId);
  if (entry.kind !== "销售" || entry.void || left(entry) <= 0)
    throw Error("此单没有可退数量。");
  move(
    book.products.find((p) => p.id === entry.product),
    "退货",
    entry,
  );
}

function runAction(action) {
  if (action === "add") return editProduct();
  if (action === "restore") return $("#restore").click();
  if (action === "csv" || action === "entries-csv")
    return exportCsv(action === "entries-csv");
  if (action === "backup") {
    return download(
      (demo ? "演示-" : "") + "箱包小账-" + dayKey(new Date()) + ".json",
      JSON.stringify({ format: "bag-ledger-web-1", book }),
      "application/json",
    );
  }
  if (action === "staff") {
    const name = $("#staff").value.trim();
    localStorage.setItem("bag-ledger-staff", name);
    staffName = name;
    notify("经手人已保存");
    return;
  }
  if (action === "reset" && demo) {
    if (confirm("清空练习记录并恢复示例商品？")) {
      book = practice();
      goTo("店铺");
      render();
    }
    return;
  }
  if (action === "退货") {
    goTo("流水");
    returnsOnly = true;
  } else if (action === "low" || movementKinds.includes(action)) {
    goTo("库存");
    if (action === "low") inventoryFilter = "待补货";
    else inventoryAction = action;
  } else return;
  render();
  window.scrollTo(0, 0);
}

document.addEventListener("click", async (event) => {
  const button = event.target.closest("button");
  if (!button || !ready || locked || button.disabled) return;
  const data = button.dataset;
  const product = (key) => book.products.find((p) => p.id === key);
  try {
    if (data.tab) {
      goTo(data.tab);
      render();
      window.scrollTo(0, 0);
    } else if (data.filter) {
      inventoryFilter = data.filter;
      document.querySelectorAll("[data-filter]").forEach((option) => {
        option.setAttribute("aria-pressed", String(option === button));
      });
      renderProducts();
    } else if (data.period) {
      reportPeriod = data.period;
      selectedDay = "";
      render();
      $("[data-period='" + reportPeriod + "']").focus();
    } else if (data.chartDay) {
      selectedDay = data.chartDay;
      renderReport();
      document
        .querySelector(
          `[data-chart-day="${selectedDay}"][data-chart-key="${data.chartKey}"]`,
        )
        ?.focus({ preventScroll: true });
    } else if (data.action) {
      runAction(data.action);
    } else if (data.edit || data.copy) {
      editProduct(product(data.edit || data.copy), Boolean(data.copy));
    } else if (data.archive) {
      await toggleArchive(data.archive);
    } else if (data.product) {
      const item = product(data.product);
      if (data.kind) move(item, data.kind);
      else itemDetail(item);
    } else if (data.refund || data.directRefund) {
      refund(data.refund || data.entry);
    } else if (data.entry) {
      receipt(book.entries.find((e) => e.id === data.entry));
    } else if (data.void) {
      await undo(data.void);
    }
  } catch (e) {
    alert(e.message);
  }
});

$("#dialog").addEventListener("cancel", (event) => {
  if (locked) event.preventDefault();
});

let offlineMessage = "正在检查离线缓存…";

function updateOfflineStatus(message = offlineMessage) {
  offlineMessage = message;
  if ($("#offline")) $("#offline").textContent = message;
}

function registerOffline() {
  if (!("serviceWorker" in navigator)) {
    updateOfflineStatus("此浏览器环境不支持离线安装。");
    return;
  }
  navigator.serviceWorker
    .register("sw.js")
    .then(async (registration) => {
      await navigator.serviceWorker.ready;
      updateOfflineStatus("离线资源已准备好。");
      const announce = () => {
        if (registration.waiting && navigator.serviceWorker.controller)
          updateOfflineStatus("已有新版。退出应用并关闭旧页面，再重新打开即可更新。");
      };
      announce();
      registration.addEventListener("updatefound", () => {
        registration.installing?.addEventListener("statechange", announce);
      });
    })
    .catch(() => updateOfflineStatus("离线缓存未完成。请联网重新打开。"));
}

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
    try {
      staffName = localStorage.getItem("bag-ledger-staff") ?? "";
    } catch {
      staffName = "";
    }
    ready = true;
    render();
    navigator.storage?.persist?.().catch(() => {});
  } catch (e) {
    $("#main").innerHTML =
      '<div class="notice">读取账本失败，已停止记账。请勿清除网站数据。</div>';
    console.error(e);
  } finally {
    $("#main").setAttribute("aria-busy", "false");
    registerOffline();
  }
})();
