"use strict";

// 库存、成本、退货与备份校验。所有金额均以整数分存储。

function live() {
  return book.entries.filter((e) => !e.void);
}

function stock(pid) {
  return live()
    .filter((e) => e.product === pid)
    .reduce((s, e) => ({ n: s.n + e.delta, v: s.v + e.value }), { n: 0, v: 0 });
}

function cost(s, n) {
  return s.n ? Math.round((s.v * n) / s.n) : 0;
}

function left(e) {
  return (
    -e.delta -
    live()
      .filter((r) => r.original === e.id)
      .reduce((s, r) => s + r.delta, 0)
  );
}

function net(e) {
  return ["销售", "退货"].includes(e.kind) ? -e.delta * e.price : 0;
}

function profit(e) {
  return ["销售", "退货"].includes(e.kind) ? net(e) + e.value : 0;
}

function label(p) {
  return [p.name, p.code, p.color, p.size].filter(Boolean).join(" · ");
}

function number(s, decimal = false) {
  if (!String(s).match(decimal ? /^\d{1,6}(\.\d{0,2})?$/ : /^\d{1,5}$/))
    throw Error("数量请填 0 至 99999 的整数，金额最多两位小数。");
  return decimal ? Math.round(Number(s) * 100) : Number(s);
}

function entry(p, kind, delta, price, value, note, original) {
  return {
    id: id(),
    product: p.id,
    label: label(p),
    kind,
    delta,
    price,
    value,
    note,
    date: new Date().toISOString(),
    original: original || null,
    void: false,
  };
}

function validate(b) {
  if (
    !b ||
    !Array.isArray(b.products) ||
    !Array.isArray(b.entries) ||
    b.products.length > 10000 ||
    b.entries.length > 100000
  )
    throw Error("备份格式不正确或过大。");
  const ids = new Set(),
    keys = new Set();
  for (const p of b.products) {
    if (
      typeof p.id !== "string" ||
      ids.has(p.id) ||
      !["name", "code", "color", "size"].every((k) => typeof p[k] === "string") ||
      !p.name.trim() ||
      !p.code.trim() ||
      !["price", "buy", "threshold"].every(
        (k) => Number.isSafeInteger(p[k]) && p[k] >= 0,
      ) ||
      p.price > 99999999 ||
      p.buy > 99999999 ||
      p.threshold > 99999
    )
      throw Error("商品资料无效。");
    const key = JSON.stringify(
      [p.code, p.color, p.size].map((s) => s.trim().toLowerCase()),
    );
    if (keys.has(key)) throw Error("备份含重复规格。");
    keys.add(key);
    ids.add(p.id);
  }
  let sums = {},
    seen = new Set(),
    sales = {},
    returns = {};
  for (const e of [...b.entries].reverse()) {
    if (
      !ids.has(e.product) ||
      typeof e.id !== "string" ||
      seen.has(e.id) ||
      !["进货", "销售", "退货", "盘点"].includes(e.kind) ||
      !["delta", "price", "value"].every((k) => Number.isSafeInteger(e[k])) ||
      !e.delta ||
      Math.abs(e.delta) > 99999 ||
      e.price < 0 ||
      e.price > 99999999 ||
      typeof e.void !== "boolean" ||
      !Number.isFinite(Date.parse(e.date)) ||
      typeof e.label !== "string" ||
      typeof e.note !== "string"
    )
      throw Error("流水数据无效。");
    seen.add(e.id);
    if (e.void) continue;
    let s = sums[e.product] ?? { n: 0, v: 0 };
    if (e.kind === "进货" && (e.delta < 0 || e.value !== e.delta * e.price))
      throw Error("进货金额不一致。");
    if (e.kind === "销售") {
      if (e.delta >= 0 || -e.delta > s.n || e.value !== -cost(s, -e.delta))
        throw Error("销售成本不一致。");
      sales[e.id] = e;
      returns[e.id] = { n: 0, v: 0 };
    }
    if (e.kind === "退货") {
      let sale = sales[e.original],
        r = returns[e.original];
      if (
        !sale ||
        sale.product !== e.product ||
        sale.price !== e.price ||
        e.delta <= 0 ||
        e.delta > -sale.delta - r.n ||
        e.value !== cost({ n: -sale.delta - r.n, v: -sale.value - r.v }, e.delta)
      )
        throw Error("退货关联无效。");
      r.n += e.delta;
      r.v += e.value;
    }
    if (e.kind === "盘点" && (e.delta < 0 ? e.value !== -cost(s, -e.delta) : e.value < 0))
      throw Error("盘点金额不一致。");
    s = { n: s.n + e.delta, v: s.v + e.value };
    if (
      s.n < 0 ||
      s.n > 99999 ||
      s.v < 0 ||
      !Number.isSafeInteger(s.v) ||
      (s.n === 0 && s.v !== 0)
    )
      throw Error("库存不一致。");
    sums[e.product] = s;
  }
  return b;
}

function practice() {
  const b = blank();
  [
    ["云朵旅行箱", "L208", "奶油白", "20寸", 29900, 17500, 8],
    ["轻旅双肩包", "B106", "松石绿", "大号", 13900, 7600, 2],
    ["复古手提包", "H302", "焦糖棕", "中号", 19900, 11000, 4],
  ].forEach(([name, code, color, size, price, buy, n]) => {
    let p = { id: id(), name, code, color, size, price, buy, threshold: 2 };
    b.products.push(p);
    b.entries.unshift(entry(p, "进货", n, buy, n * buy, "演示进货"));
  });
  const p = b.products[0];
  b.entries.unshift(entry(p, "销售", -2, p.price, -2 * p.buy, "演示销售"));
  return b;
}
