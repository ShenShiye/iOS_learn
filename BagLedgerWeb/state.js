"use strict";

// 界面工具与当前账本状态。其他脚本按 index.html 中的 defer 顺序加载，共享这些绑定。

const $ = (s) => document.querySelector(s),
  id = () => crypto.randomUUID(),
  esc = (s) =>
    String(s ?? "").replace(
      /[&<>"']/g,
      (c) =>
        ({
          "&": "&amp;",
          "<": "&lt;",
          ">": "&gt;",
          '"': "&quot;",
          "'": "&#39;",
        })[c],
    ),
  money = (n) =>
    "¥" +
    (n / 100).toLocaleString("zh-CN", {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    }),
  blank = () => ({ products: [], entries: [] });

let db,
  real = blank(),
  book = real,
  demo = false,
  page = "店铺",
  revision = 0,
  locked = false;

const tabs = ["店铺", "库存", "流水", "报表", "账本"];
