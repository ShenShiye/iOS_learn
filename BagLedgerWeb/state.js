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

const glyphs = {
  店铺: "⌂",
  库存: "▤",
  流水: "≡",
  报表: "▥",
  账本: "▧",
  销售: "🛍",
  进货: "📦",
  退货: "↶",
  盘点: "☷",
  plus: "+",
  minus: "−",
  next: "›",
  back: "‹",
  edit: "✎",
  duplicate: "▣",
  close: "×",
  check: "✓",
  photo: "📷",
  bag: "🧳",
  archive: "⇣",
  restore: "⇧",
  download: "↓",
  play: "▶",
  reset: "↻",
  search: "⌕",
  calendar: "◫",
  help: "ⓘ",
  more: "⋯",
};

function icon(name) {
  return `<span class="icon" aria-hidden="true">${glyphs[name]}</span>`;
}

function button(name, title, attributes = "") {
  return `<button type="button" ${attributes}>${icon(name)}<span>${esc(title)}</span></button>`;
}

const categories = ["拉杆箱", "双肩包", "手提包", "斜挎包", "旅行袋", "其他"];
const movementKinds = ["销售", "进货", "退货", "盘点"];

let inventoryAction = "";
let inventoryFilter = "全部";
let searchText = "";
let returnsOnly = false;
let historyQuery = "";
let historyKind = "";
let historyDate = "";
let reportPeriod = "week";
let reportDate = "";
let selectedDay = "";
let ready = false;

function matches(text, query) {
  const haystack = text.toLocaleLowerCase();
  return query
    .trim()
    .toLocaleLowerCase()
    .split(/\s+/)
    .every((word) => haystack.includes(word));
}

function dayKey(date) {
  const pad = (n) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}
let staffName = "";
